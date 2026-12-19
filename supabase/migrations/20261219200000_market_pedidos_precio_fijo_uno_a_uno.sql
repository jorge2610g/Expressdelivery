-- Pedidos de restaurante a precio fijo, de un repartidor a la vez (2026-12-19).
-- Antes: el pedido (delivery_requests con marketplace_order_id) se mostraba a todos
-- los repartidores de la zona y el primero que tocaba se lo llevaba; quedaba en la
-- bandeja hasta que alguien lo tomaba.
-- Ahora, con el interruptor por alcance `marketplace_fixed_dispatch_enabled`
-- (Prueba encendido, Producción apagado): se ofrece al repartidor libre más
-- cercano durante `app_settings.fixed_dispatch_seconds` (30 s). Si rechaza o no
-- contesta, pasa al siguiente. Solo lo ve el repartidor al que le toca. Si en
-- una vuelta nadie acepta, espera 30 s y empieza otra vuelta desde el más
-- cercano. El pedido nunca se cancela solo.
-- Con el interruptor apagado todo sigue como antes (dispatch_style queda null).

-- 1. Interruptor por alcance (copia de 20261217120000 + clave nueva).
create or replace function public.feature_switch_scoped_keys_v1()
returns text[]
language sql
immutable
as $function$
  select array[
    'coupon_sequential_dispatch_enabled','coupons_window_enforced',
    'driver_floating_offer_enabled','driver_zone_policy_enabled',
    'passenger_available_coupons_enabled',
    'simulated_drivers_move_enabled','auto_trip_messages_enabled',
    'driver_phone_test_enabled','extra_moto_trips_enabled',
    'motocar_coming_soon_enabled','auto_coming_soon_enabled','driver_in_app_navigation_enabled',
    'whatsapp_verification_enabled','whatsapp_verification_critical_enabled',
    'driver_vector_map_test_enabled','luxand_face_pilot_enabled',
    'doc_review_shadow_enabled','doc_review_enforce_enabled',
    'auto_approval_shadow_enabled','auto_approval_real_enabled',
    'passenger_identity_verification_enabled','rain_surcharge_enabled',
    'rain_simulation_iquique_enabled','didit_id_reader_enabled','zego_calls_enabled',
    'call_normal_enabled','call_whatsapp_enabled','mixed_wallet_payment_enabled',
    'gift_coupons_bulk_enabled','wallet_balance_check_enabled','wallet_fixed_price_enabled',
    'scheduled_fixed_price_enabled','driver_withdrawals_enabled',
    'driver_tutorials_required_enabled',
    'marketplace_merchant_payments_enabled',
    'marketplace_courier_live_map_enabled',
    'marketplace_fixed_dispatch_enabled'
  ]::text[];
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('marketplace_fixed_dispatch_enabled','preview',true)
on conflict do nothing;

-- 2. Columnas del reparto uno a uno en la entrega.
alter table public.delivery_requests
  add column if not exists dispatch_style text,
  add column if not exists dispatch_round integer not null default 1,
  add column if not exists dispatch_exhausted_at timestamptz;

do $$
begin
  if not exists (select 1 from pg_constraint
                  where conname = 'delivery_requests_dispatch_style_check') then
    alter table public.delivery_requests
      add constraint delivery_requests_dispatch_style_check
      check (dispatch_style is null or dispatch_style = 'sequential');
  end if;
end $$;

-- 3. Turnos: un repartidor por vez, con su plazo.
create table if not exists public.delivery_dispatch_attempts (
  id uuid primary key default gen_random_uuid(),
  delivery_request_id uuid not null references public.delivery_requests(id) on delete cascade,
  driver_id uuid not null,
  round integer not null default 1,
  rank integer not null default 1,
  distance_km numeric,
  status text not null default 'pending'
    check (status in ('pending','accepted','declined','expired','cancelled')),
  offered_at timestamptz not null default now(),
  expires_at timestamptz not null,
  responded_at timestamptz,
  unique (delivery_request_id, driver_id, round)
);
create index if not exists delivery_dispatch_attempts_pending_driver_idx
  on public.delivery_dispatch_attempts(driver_id) where status = 'pending';
create index if not exists delivery_dispatch_attempts_delivery_idx
  on public.delivery_dispatch_attempts(delivery_request_id, status);
alter table public.delivery_dispatch_attempts enable row level security;
revoke all on public.delivery_dispatch_attempts from public, anon, authenticated;

-- 4. ¿Este pedido va por precio fijo uno a uno? (zona del pedido + entorno)
create or replace function public.delivery_fixed_dispatch_mark_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_zone uuid; v_channel text;
begin
  if new.marketplace_order_id is null or new.dispatch_style is not null then
    return new;
  end if;
  select o.zone_id, o.channel into v_zone, v_channel
    from public.marketplace_orders o where o.id = new.marketplace_order_id;
  if public.feature_switch_enabled_v1('marketplace_fixed_dispatch_enabled',
       new.customer_id, v_zone, coalesce(new.channel, v_channel)) then
    new.dispatch_style := 'sequential';
  end if;
  return new;
end $$;

drop trigger if exists zzz_market_fixed_dispatch_mark on public.delivery_requests;
create trigger zzz_market_fixed_dispatch_mark
  before insert on public.delivery_requests
  for each row execute function public.delivery_fixed_dispatch_mark_v1();

-- 5. Repartidores que pueden recibir el turno (mismas reglas que la bandeja de
-- available_deliveries_for_driver_v2, sin depender de auth.uid()).
create or replace function public.delivery_fixed_dispatch_candidates_v1(
  p_delivery public.delivery_requests, p_max_km numeric)
returns table(driver_id uuid, distance_km numeric)
language plpgsql
stable
security definer
set search_path to 'public'
as $$
begin
  return query
  select dp.id,
         public.geo_distance_km(
           p_delivery.pickup_latitude::numeric, p_delivery.pickup_longitude::numeric,
           dp.latitude::numeric, dp.longitude::numeric)
  from public.driver_profiles dp
  join public.users u on u.id = dp.id
  join public.service_zones z on z.id = dp.zone_id and z.active = true
  join public.service_countries c
    on c.country_code = upper(coalesce(z.country_code, '')) and c.active = true
  where dp.approval_status = 'approved'
    and dp.online_status = 'online'
    and u.account_status = 'active'
    and u.active_mode = 'driver'
    and dp.id <> p_delivery.customer_id
    and dp.latitude is not null
    and dp.longitude is not null
    and dp.location_updated_at is not null
    and dp.location_updated_at > now() - interval '3 minutes'
    and public.service_zone_id_for_point(dp.latitude::numeric, dp.longitude::numeric) = dp.zone_id
    and public.admin_user_runtime_environment(dp.id) = p_delivery.channel
    and exists (
      select 1 from public.driver_work_permissions g
      where g.driver_id = dp.id and g.zone_id = dp.zone_id
        and g.channel = p_delivery.channel and g.service_key = 'market'
        and g.status = 'approved')
    and exists (
      select 1 from public.zone_service_catalog zc
      join public.service_catalog cat on cat.service_key = 'delivery'
      where zc.zone_id = dp.zone_id and zc.service_key = 'delivery'
        and cat.enabled and cat.driver_visible
        and zc.enabled and zc.driver_visible)
    and public.same_operational_scope(p_delivery.customer_id, dp.id)
    and public.delivery_request_matches_driver_zone(
      p_delivery.pickup_latitude, p_delivery.pickup_longitude,
      p_delivery.marketplace_order_id, p_delivery.customer_id, dp.id)
    and (p_delivery.channel = 'preview' or public.geo_distance_km(
           p_delivery.pickup_latitude::numeric, p_delivery.pickup_longitude::numeric,
           dp.latitude::numeric, dp.longitude::numeric) <= p_max_km)
  order by 2 asc, dp.updated_at desc nulls last;
end $$;
revoke all on function public.delivery_fixed_dispatch_candidates_v1(public.delivery_requests, numeric)
  from public, anon, authenticated;

-- 6. Siguiente turno.
create or replace function public.delivery_fixed_dispatch_advance_v1(p_delivery_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_d public.delivery_requests%rowtype;
  v_seconds integer; v_max numeric; v_next record; v_rank integer; v_attempt uuid;
begin
  select * into v_d from public.delivery_requests where id = p_delivery_id for update;
  if not found or v_d.dispatch_style is distinct from 'sequential'
     or v_d.status <> 'searching' or v_d.courier_id is not null then
    update public.delivery_dispatch_attempts set status = 'cancelled', responded_at = now()
     where delivery_request_id = p_delivery_id and status = 'pending';
    return jsonb_build_object('state','closed');
  end if;

  update public.delivery_dispatch_attempts set status = 'expired', responded_at = now()
   where delivery_request_id = v_d.id and status = 'pending' and expires_at <= now();
  if exists (select 1 from public.delivery_dispatch_attempts
              where delivery_request_id = v_d.id and status = 'pending') then
    return jsonb_build_object('state','waiting');
  end if;

  -- Vuelta terminada sin aceptación: 30 s de pausa y otra vuelta desde el más cercano.
  if v_d.dispatch_exhausted_at is not null then
    if v_d.dispatch_exhausted_at > now() - interval '30 seconds' then
      return jsonb_build_object('state','exhausted');
    end if;
    update public.delivery_requests
       set dispatch_round = dispatch_round + 1, dispatch_exhausted_at = null
     where id = v_d.id
     returning * into v_d;
  end if;

  select greatest(coalesce(fixed_dispatch_seconds, 30), 5), coalesce(max_driver_request_radius_km, 15)
    into v_seconds, v_max from public.app_settings where id = true;
  v_seconds := coalesce(v_seconds, 30);
  v_max := coalesce(v_max, 15);

  select c.driver_id, c.distance_km into v_next
    from public.delivery_fixed_dispatch_candidates_v1(v_d, v_max) c
   where not exists (
           select 1 from public.delivery_dispatch_attempts a
            where a.delivery_request_id = v_d.id and a.driver_id = c.driver_id
              and a.round = v_d.dispatch_round)
     and not public.driver_has_active_trip(c.driver_id)
     and not exists (
           select 1 from public.delivery_requests x
            where x.courier_id = c.driver_id and x.status not in ('delivered','cancelled'))
     and not exists (
           select 1 from public.ride_dispatch_attempts r
            where r.driver_id = c.driver_id and r.status = 'pending' and r.expires_at > now())
     and not exists (
           select 1 from public.delivery_dispatch_attempts a2
            where a2.driver_id = c.driver_id and a2.status = 'pending' and a2.expires_at > now())
   order by c.distance_km asc
   limit 1;

  if v_next.driver_id is null then
    if exists (select 1 from public.delivery_dispatch_attempts a
                where a.delivery_request_id = v_d.id and a.round = v_d.dispatch_round) then
      update public.delivery_requests set dispatch_exhausted_at = now() where id = v_d.id;
      return jsonb_build_object('state','exhausted');
    end if;
    return jsonb_build_object('state','searching');
  end if;

  select coalesce(max(rank), 0) + 1 into v_rank
    from public.delivery_dispatch_attempts where delivery_request_id = v_d.id;
  insert into public.delivery_dispatch_attempts(
    delivery_request_id, driver_id, round, rank, distance_km, expires_at)
  values (v_d.id, v_next.driver_id, v_d.dispatch_round, v_rank, v_next.distance_km,
          now() + make_interval(secs => v_seconds))
  returning id into v_attempt;

  -- Aviso en vivo a las pantallas de conductor (Realtime de delivery_requests).
  update public.delivery_requests set updated_at = now() where id = v_d.id;

  perform set_config('app.runtime_channel', v_d.channel, true);
  insert into public.notifications(user_id, title, body, type, metadata)
  values (v_next.driver_id,
    'Nuevo pedido de restaurante',
    'Pedido con precio fijo de ' || public.express_push_currency_label(v_d.currency)
      || public.courier_money_text(v_d.proposed_fare)
      || '. Tienes ' || v_seconds || ' segundos para aceptar.',
    'delivery_request',
    jsonb_build_object('delivery_request_id', v_d.id, 'service', 'market',
                       'dispatch_style', 'sequential'));

  return jsonb_build_object('state','offered','attempt_id',v_attempt,
                            'driver_id',v_next.driver_id,'seconds',v_seconds);
end $$;
revoke all on function public.delivery_fixed_dispatch_advance_v1(uuid) from public, anon, authenticated;

-- 7. Primer turno al crear el pedido (si falla, el reloj lo toma en 5 s).
create or replace function public.delivery_fixed_dispatch_start_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if new.dispatch_style = 'sequential' then
    begin
      perform public.delivery_fixed_dispatch_advance_v1(new.id);
    exception when others then
      raise warning 'reparto uno a uno de %: %', new.id, sqlerrm;
    end;
  end if;
  return new;
end $$;

drop trigger if exists zzz_market_fixed_dispatch_start on public.delivery_requests;
create trigger zzz_market_fixed_dispatch_start
  after insert on public.delivery_requests
  for each row execute function public.delivery_fixed_dispatch_start_v1();

-- 8. Reloj: vence turnos y pasa al siguiente.
create or replace function public.delivery_fixed_dispatch_tick_all_v1()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_id uuid; v_count integer := 0;
begin
  update public.delivery_dispatch_attempts a set status = 'cancelled', responded_at = now()
   where a.status = 'pending'
     and exists (select 1 from public.delivery_requests d
                  where d.id = a.delivery_request_id
                    and (d.status <> 'searching' or d.courier_id is not null));
  for v_id in
    select d.id from public.delivery_requests d
     where d.dispatch_style = 'sequential' and d.status = 'searching' and d.courier_id is null
       and not exists (select 1 from public.delivery_dispatch_attempts a
                        where a.delivery_request_id = d.id and a.status = 'pending'
                          and a.expires_at > now())
     order by d.created_at limit 50
  loop
    begin
      perform public.delivery_fixed_dispatch_advance_v1(v_id);
      v_count := v_count + 1;
    exception when others then
      raise warning 'reparto uno a uno de %: %', v_id, sqlerrm;
    end;
  end loop;
  return v_count;
end $$;
revoke all on function public.delivery_fixed_dispatch_tick_all_v1() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from cron.job where jobname = 'delivery-fixed-dispatch-tick') then
    perform cron.unschedule('delivery-fixed-dispatch-tick');
  end if;
  perform cron.schedule('delivery-fixed-dispatch-tick', '5 seconds',
                        'select public.delivery_fixed_dispatch_tick_all_v1()');
end $$;

-- 9. El repartidor rechaza: pasa al siguiente en el acto.
create or replace function public.driver_decline_delivery_fixed_dispatch_v1(
  p_delivery_id uuid, p_channel text default 'production')
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  update public.delivery_dispatch_attempts a set status = 'declined', responded_at = now()
   where a.delivery_request_id = p_delivery_id and a.driver_id = v_uid and a.status = 'pending'
     and exists (select 1 from public.delivery_requests d where d.id = a.delivery_request_id
                  and d.channel = public.normalize_runtime_channel(p_channel));
  return public.delivery_fixed_dispatch_advance_v1(p_delivery_id);
end $$;
revoke all on function public.driver_decline_delivery_fixed_dispatch_v1(uuid, text) from public, anon;
grant execute on function public.driver_decline_delivery_fixed_dispatch_v1(uuid, text) to authenticated;

-- 10. Turnos vigentes del repartidor (la app toma el plazo de aquí).
create or replace function public.my_delivery_fixed_attempts_v1(p_channel text default 'production')
returns table(delivery_request_id uuid, expires_at timestamptz)
language sql
stable
security definer
set search_path to 'public'
as $$
  select a.delivery_request_id, a.expires_at
    from public.delivery_dispatch_attempts a
    join public.delivery_requests d on d.id = a.delivery_request_id
   where a.driver_id = auth.uid() and a.status = 'pending' and a.expires_at > now()
     and d.channel = public.normalize_runtime_channel(p_channel);
$$;
revoke all on function public.my_delivery_fixed_attempts_v1(text) from public, anon;
grant execute on function public.my_delivery_fixed_attempts_v1(text) to authenticated;

-- 11. Bandeja: un pedido uno a uno solo lo ve el repartidor al que le toca.
create or replace function public.available_deliveries_for_driver_v2(p_channel text default 'production'::text)
 returns setof delivery_requests
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare
  v_uid uuid:=auth.uid();
  v_channel text:=public.normalize_runtime_channel(p_channel);
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;

  if not exists(
    select 1
    from public.driver_profiles dp
    join public.service_zones z
      on z.id=dp.zone_id
     and z.active=true
    join public.service_countries c
      on c.country_code=upper(coalesce(z.country_code,''))
     and c.active=true
    where dp.id=v_uid
      and dp.approval_status='approved'
      and dp.online_status='online'
      and dp.latitude is not null
      and dp.longitude is not null
      and public.service_zone_id_for_point(
        dp.latitude::numeric,dp.longitude::numeric
      )=dp.zone_id
  ) then
    return;
  end if;

  return query
  select d.*
  from public.delivery_requests d
  where d.channel=v_channel
    and d.status='searching'
    and d.courier_id is null
    and (d.dispatch_style is distinct from 'sequential' or exists(
      select 1 from public.delivery_dispatch_attempts a
      where a.delivery_request_id=d.id and a.driver_id=v_uid
        and a.status='pending' and a.expires_at>now()))
    and public.driver_work_permission_allowed(v_uid,
      case when d.marketplace_order_id is null then 'parcel' else 'market' end,v_channel)
    and public.driver_delivery_zone_enabled(v_uid,v_channel)
    and public.same_operational_scope(d.customer_id,v_uid)
    and public.delivery_request_matches_driver_zone(
      d.pickup_latitude,d.pickup_longitude,
      d.marketplace_order_id,d.customer_id,v_uid
    )
  order by d.dispatch_priority desc,d.created_at asc
  limit 50;
end;
$function$;

create or replace function public.available_deliveries_for_driver()
 returns setof delivery_requests
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare
  v_uid uuid:=auth.uid();
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;

  if not exists(
    select 1
    from public.driver_profiles dp
    where dp.id=v_uid
      and dp.approval_status='approved'
      and dp.online_status='online'
  ) then
    return;
  end if;

  if exists(
    select 1 from public.trips t
    where t.driver_id=v_uid
      and t.status not in ('completed','cancelled')
  ) or exists(
    select 1 from public.delivery_requests d
    where d.courier_id=v_uid
      and d.status not in ('delivered','cancelled')
  ) then
    return;
  end if;

  return query
  select d.*
  from public.delivery_requests d
  where d.status='searching'
    and d.courier_id is null
    and (d.dispatch_style is distinct from 'sequential' or exists(
      select 1 from public.delivery_dispatch_attempts a
      where a.delivery_request_id=d.id and a.driver_id=v_uid
        and a.status='pending' and a.expires_at>now()))
    and public.driver_work_permission_allowed(v_uid,
      case when d.marketplace_order_id is null then 'parcel' else 'market' end,
      public.admin_user_runtime_environment(v_uid))
    and public.driver_delivery_zone_enabled(v_uid,public.admin_user_runtime_environment(v_uid))
    and public.same_operational_scope(d.customer_id,v_uid)
    and public.delivery_request_matches_driver_zone(
      d.pickup_latitude,d.pickup_longitude,
      d.marketplace_order_id,d.customer_id,v_uid
    )
  order by
    d.dispatch_priority desc,
    d.created_at asc
  limit 50;
end;
$function$;

-- 12. Aceptar: en un pedido uno a uno solo puede aceptar el repartidor con turno vigente.
create or replace function public.claim_delivery(p_delivery_id uuid)
 returns void
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_uid uuid:=auth.uid();
  v_customer uuid;
  v_marketplace_order_id uuid;
  v_pickup_lat numeric;
  v_pickup_lng numeric;
  v_priority boolean:=false;
  v_dispatch_style text;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;

  if not exists(
    select 1
    from public.driver_profiles dp
    where dp.id=v_uid
      and dp.approval_status='approved'
      and dp.online_status='online'
  ) then
    raise exception 'Conductor no aprobado o fuera de línea';
  end if;

  if exists(
    select 1
    from public.trips t
    where t.driver_id=v_uid
      and t.status not in ('completed','cancelled')
  ) or exists(
    select 1
    from public.delivery_requests d
    where d.courier_id=v_uid
      and d.status not in ('delivered','cancelled')
  ) then
    raise exception 'Ya tienes un servicio activo';
  end if;

  select
    customer_id,marketplace_order_id,
    pickup_latitude,pickup_longitude,
    marketplace_priority,dispatch_style
  into
    v_customer,v_marketplace_order_id,
    v_pickup_lat,v_pickup_lng,v_priority,v_dispatch_style
  from public.delivery_requests
  where id=p_delivery_id
    and courier_id is null
    and status='searching'
  for update;

  if v_customer is null
     or not public.same_operational_scope(v_customer,v_uid)
     or not public.delivery_request_matches_driver_zone(
       v_pickup_lat,v_pickup_lng,
       v_marketplace_order_id,v_customer,v_uid
     ) then
    raise exception 'Delivery no disponible en tu zona';
  end if;

  if v_dispatch_style='sequential' then
    update public.delivery_dispatch_attempts
    set status='accepted',responded_at=now()
    where delivery_request_id=p_delivery_id
      and driver_id=v_uid
      and status='pending'
      and expires_at>now();
    if not found then
      raise exception 'Se acabó el tiempo para aceptar este pedido';
    end if;
  end if;

  update public.delivery_requests
  set courier_id=v_uid,status='accepted',updated_at=now()
  where id=p_delivery_id
    and customer_id=v_customer
    and courier_id is null
    and status='searching';

  if not found then
    raise exception 'Delivery no disponible';
  end if;

  insert into public.delivery_status_history(
    delivery_id,status,changed_by
  )
  values(p_delivery_id,'accepted',v_uid);

  update public.driver_profiles
  set online_status='busy',updated_at=now()
  where id=v_uid;

  if v_marketplace_order_id is not null then
    update public.marketplace_orders
    set
      assigned_driver_id=v_uid,
      status='driver_assigned',
      updated_at=now()
    where id=v_marketplace_order_id;
  end if;

  insert into public.notifications(user_id,title,body,type)
  values(
    v_customer,
    'Repartidor asignado',
    case
      when v_priority
        then 'Tu Envío Plus ya tiene repartidor.'
      else 'Tu pedido ya tiene repartidor.'
    end,
    'delivery_assigned'
  );
end;
$function$;
