-- Varios mototaxis a la vez, con pago por QR de Veripago desde el segundo viaje.
-- Todo con interruptor del panel (apagado por defecto). Con el interruptor apagado
-- no cambia nada de lo que ya funciona.
--
-- Regla: el pasajero que ya tiene un viaje activo puede pedir otro solo en Moto Express
-- o Moto Plus, a precio fijo, sin cupón, hasta el máximo del panel (3), y con el pago
-- ya abonado en su billetera (por QR). El viaje extra se paga con la billetera: el saldo
-- queda reservado al pedirlo y se cobra al terminar. Si se cancela, la reserva se suelta
-- y el dinero sigue en su billetera para otro viaje.

alter table public.app_settings
  add column if not exists extra_moto_trips_enabled boolean not null default false,
  add column if not exists extra_moto_trips_max integer not null default 3;
do $$ begin
  alter table public.app_settings
    add constraint app_settings_extra_moto_trips_max_check check (extra_moto_trips_max between 2 and 5);
exception when duplicate_object then null; end $$;

alter table public.ride_requests
  add column if not exists extra_trip boolean not null default false;

alter table public.wallet_gateway_checkouts drop constraint if exists wallet_gateway_checkouts_purpose_check;
alter table public.wallet_gateway_checkouts add constraint wallet_gateway_checkouts_purpose_check
  check (purpose = any (array['wallet_topup','cancellation_debt','extra_trip_prepay']));

create table if not exists public.extra_trip_holds (
  ride_request_id uuid primary key,
  user_id uuid not null,
  channel text not null,
  amount numeric(12,2) not null check (amount > 0),
  state text not null default 'held' check (state in ('held','released')),
  release_reason text,
  origin text not null default 'qr_wallet_prepay',
  created_at timestamptz not null default now(),
  released_at timestamptz
);
create index if not exists extra_trip_holds_user_idx on public.extra_trip_holds(user_id, state);
alter table public.extra_trip_holds enable row level security;
revoke all on public.extra_trip_holds from public, anon, authenticated;

-- Viajes activos del pasajero (sin envíos): buscando conductor o con viaje en curso.
create or replace function public.extra_trip_active_count_v1(p_user uuid, p_channel text)
returns integer
language sql
stable
security definer
set search_path to 'public'
as $$
  select count(*)::integer
  from public.ride_requests r
  where r.passenger_id = p_user
    and r.channel = p_channel
    and coalesce(r.service_mode,'taxi') <> 'parcel'
    and (
      (r.status = 'searching' and (r.expires_at is null or r.expires_at > now()))
      or (r.status = 'driver_selected' and exists (
            select 1 from public.trips t
             where t.ride_request_id = r.id and t.status not in ('completed','cancelled')))
    )
$$;
revoke all on function public.extra_trip_active_count_v1(uuid, text) from public, anon, authenticated;

create or replace function public.extra_trip_available_balance_v1(p_user uuid, p_country text, p_channel text)
returns numeric
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce((select w.balance from public.wallet_country_accounts w
                    where w.user_id = p_user and w.country_code = p_country and w.channel = p_channel), 0)
       - coalesce((select sum(h.amount) from public.extra_trip_holds h
                    where h.user_id = p_user and h.channel = p_channel and h.state = 'held'), 0)
$$;
revoke all on function public.extra_trip_available_balance_v1(uuid, text, text) from public, anon, authenticated;

-- Estado para la app: ¿hay que pagar por QR para pedir otro viaje?
create or replace function public.passenger_extra_trip_status_v1(p_amount numeric default null)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_channel text;
  v_country text;
  v_enabled boolean;
  v_max integer;
  v_active integer;
  v_available numeric := 0;
begin
  if v_uid is null then raise exception 'Inicia sesión'; end if;
  select coalesce(s.extra_moto_trips_enabled,false), coalesce(s.extra_moto_trips_max,3)
    into v_enabled, v_max from public.app_settings s where s.id = true;
  v_channel := coalesce((select b.environment from public.account_runtime_bindings b where b.user_id = v_uid), 'production');
  v_active := public.extra_trip_active_count_v1(v_uid, v_channel);
  select z.country_code into v_country
    from public.users u join public.service_zones z on z.id = u.last_zone_id where u.id = v_uid;
  if v_country is not null then
    v_available := public.extra_trip_available_balance_v1(v_uid, v_country, v_channel);
  end if;
  return jsonb_build_object(
    'enabled', coalesce(v_enabled,false),
    'max', v_max,
    'active_count', v_active,
    'needs_prepay', coalesce(v_enabled,false) and v_active >= 1,
    'can_request_more', coalesce(v_enabled,false) and v_active < v_max,
    'available_balance', greatest(v_available, 0),
    'shortfall', case when p_amount is null then null else greatest(p_amount - greatest(v_available,0), 0) end);
end;
$$;
revoke all on function public.passenger_extra_trip_status_v1(numeric) from public, anon;
grant execute on function public.passenger_extra_trip_status_v1(numeric) to authenticated;

-- Candado del servidor: se ejecuta al final de los disparadores BEFORE INSERT para ver el precio final.
create or replace function public.guard_extra_moto_trip()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_enabled boolean;
  v_max integer;
  v_active integer;
  v_country text;
  v_available numeric;
  v_short numeric;
begin
  select coalesce(s.extra_moto_trips_enabled,false), coalesce(s.extra_moto_trips_max,3)
    into v_enabled, v_max from public.app_settings s where s.id = true;
  if not coalesce(v_enabled,false) then return new; end if;
  if coalesce(new.service_mode,'taxi') = 'parcel' then return new; end if;

  v_active := public.extra_trip_active_count_v1(new.passenger_id, new.channel);
  if v_active = 0 then return new; end if;

  if new.category not in ('motorcycle','motorcycle_comfort') then
    raise exception 'Mientras tienes otro viaje activo solo puedes pedir Moto Express o Moto Plus.';
  end if;
  if v_active >= v_max then
    raise exception 'Ya tienes % viajes activos. El máximo es %.', v_active, v_max;
  end if;
  if coalesce(new.pricing_mode,'') <> 'fixed' then
    raise exception 'Los viajes adicionales se piden a precio fijo.';
  end if;
  if new.benefit_coupon_code is not null or new.benefit_user_coupon_id is not null
     or coalesce(new.benefit_discount_amount,0) > 0 then
    raise exception 'Los cupones no se aplican a los viajes adicionales.';
  end if;

  new.extra_trip := true;

  -- Las cuentas de Prueba no mueven dinero real: se deja pasar sin reserva.
  if new.channel <> 'production' then return new; end if;

  select z.country_code into v_country from public.service_zones z where z.id = new.zone_id;
  if v_country is null then raise exception 'No se pudo determinar tu país.'; end if;
  v_available := greatest(public.extra_trip_available_balance_v1(new.passenger_id, v_country, new.channel), 0);
  if v_available < coalesce(new.proposed_fare,0) then
    v_short := round(coalesce(new.proposed_fare,0) - v_available, 2);
    raise exception 'Para pedir otro viaje debes pagar con QR. Te faltan % en tu billetera. [[EXTRA_PREPAY:%]]', v_short, v_short;
  end if;
  new.payment_method := 'wallet';
  return new;
end;
$$;
revoke all on function public.guard_extra_moto_trip() from public, anon, authenticated;
drop trigger if exists zzzz_guard_extra_moto_trip on public.ride_requests;
create trigger zzzz_guard_extra_moto_trip before insert on public.ride_requests
  for each row execute function public.guard_extra_moto_trip();

-- La reserva se crea después del insert (si el insert falla, no queda nada reservado).
create or replace function public.hold_extra_moto_trip()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if new.extra_trip and new.channel = 'production' and new.payment_method = 'wallet' then
    insert into public.extra_trip_holds(ride_request_id, user_id, channel, amount)
    values (new.id, new.passenger_id, new.channel, new.proposed_fare)
    on conflict (ride_request_id) do nothing;
  end if;
  return new;
end;
$$;
revoke all on function public.hold_extra_moto_trip() from public, anon, authenticated;
drop trigger if exists extra_moto_trip_hold on public.ride_requests;
create trigger extra_moto_trip_hold after insert on public.ride_requests
  for each row execute function public.hold_extra_moto_trip();

-- Si se cancela el pedido, la reserva se suelta: el dinero sigue en la billetera.
create or replace function public.release_extra_moto_trip_hold()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if new.extra_trip and new.status = 'cancelled' and old.status is distinct from 'cancelled' then
    update public.extra_trip_holds
       set state = 'released', release_reason = 'cancelled', released_at = now()
     where ride_request_id = new.id and state = 'held';
  end if;
  return new;
end;
$$;
revoke all on function public.release_extra_moto_trip_hold() from public, anon, authenticated;
drop trigger if exists extra_moto_trip_release on public.ride_requests;
create trigger extra_moto_trip_release after update of status on public.ride_requests
  for each row execute function public.release_extra_moto_trip_hold();

-- Al terminar el viaje se suelta la reserva; el cobro de la billetera lo hace el flujo normal.
create or replace function public.release_extra_moto_trip_hold_on_complete()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if new.status = 'completed' and old.status is distinct from 'completed' then
    update public.extra_trip_holds
       set state = 'released', release_reason = 'completed', released_at = now()
     where ride_request_id = new.ride_request_id and state = 'held';
  end if;
  return new;
end;
$$;
revoke all on function public.release_extra_moto_trip_hold_on_complete() from public, anon, authenticated;
drop trigger if exists extra_moto_trip_release_complete on public.trips;
create trigger extra_moto_trip_release_complete after update of status on public.trips
  for each row execute function public.release_extra_moto_trip_hold_on_complete();

-- La pasarela confirma el QR: se abona a la billetera (solo el servicio de pagos lo ejecuta).
create or replace function public.service_finalize_verified_extra_trip_prepay(
  p_checkout_id uuid, p_provider_order_id text, p_verified_amount numeric, p_verified_currency text)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_item public.wallet_gateway_checkouts%rowtype;
begin
  if coalesce(auth.role(),'') <> 'service_role' then raise exception 'Solo disponible para el servicio de pagos'; end if;
  select * into v_item from public.wallet_gateway_checkouts where id = p_checkout_id for update;
  if not found then raise exception 'Operación no encontrada'; end if;
  if v_item.purpose <> 'extra_trip_prepay' then raise exception 'Operación de otro tipo'; end if;
  if v_item.status = 'paid' then return jsonb_build_object('paid', true, 'already_processed', true); end if;
  if v_item.status <> 'pending' then raise exception 'Pago no pendiente'; end if;
  if v_item.provider_order_id is null or v_item.provider_order_id <> p_provider_order_id
     or v_item.amount <> round(p_verified_amount, 2)
     or v_item.currency_code <> upper(trim(p_verified_currency)) then
    raise exception 'No coinciden referencia, monto o moneda verificados';
  end if;
  if v_item.channel <> 'production' or public.is_active_audit_user(v_item.user_id)
     or not public.is_production_runtime_user(v_item.user_id) then
    raise exception 'Las cuentas Preview no pueden recibir dinero real';
  end if;
  update public.wallet_gateway_checkouts set status = 'paid', paid_at = now() where id = v_item.id;
  perform set_config('app.runtime_channel', 'production', true);
  insert into public.wallet_transactions(user_id, amount, type, status, reference, country_code, channel)
  values (v_item.user_id, v_item.amount, 'topup', 'completed',
          'Pago QR para viaje adicional:' || v_item.id::text, v_item.country_code, 'production');
  perform public.mirror_legacy_wallet_delta(v_item.user_id, v_item.currency_code, v_item.amount);
  insert into public.notifications(user_id, title, body, type, metadata, channel)
  values (v_item.user_id, 'Pago confirmado',
          'Recibimos tu pago por QR. Ya puedes pedir tu viaje adicional.',
          'wallet_topup',
          jsonb_build_object('checkout_id', v_item.id, 'country_code', v_item.country_code, 'channel', 'production'),
          'production');
  return jsonb_build_object('paid', true, 'already_processed', false, 'checkout_id', v_item.id);
end $function$;
revoke all on function public.service_finalize_verified_extra_trip_prepay(uuid, text, numeric, text) from public, anon, authenticated;
grant execute on function public.service_finalize_verified_extra_trip_prepay(uuid, text, numeric, text) to service_role;

-- Panel: interruptor, máximo e historial (cómo se originó cada viaje adicional).
create or replace function public.admin_extra_moto_trips_v1(p_channel text, p_limit integer default 50)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_context jsonb;
begin
  if auth.uid() is null or not public.is_admin()
     or p_channel not in ('preview','production')
     or not public.admin_environment_allowed(p_channel) then
    raise exception 'No autorizado';
  end if;
  v_context := public.admin_access_context();
  if coalesce(v_context->>'role','') not in ('super_admin','zone_monitor') then
    raise exception 'Requiere rol administrativo central';
  end if;
  return jsonb_build_object(
    'enabled', coalesce((select extra_moto_trips_enabled from public.app_settings where id = true), false),
    'max', coalesce((select extra_moto_trips_max from public.app_settings where id = true), 3),
    'summary', jsonb_build_object(
      'total', (select count(*) from public.ride_requests where extra_trip and channel = p_channel),
      'cancelled', (select count(*) from public.ride_requests where extra_trip and channel = p_channel and status = 'cancelled'),
      'held', (select count(*) from public.extra_trip_holds where channel = p_channel and state = 'held')),
    'rows', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
        select r.id, r.created_at, r.status, r.category, r.proposed_fare as fare,
               coalesce(nullif(trim(u.full_name),''), 'Pasajero') as name, u.phone,
               h.state as hold_state, h.release_reason,
               'Pedido como viaje adicional con pago QR' as origin
        from public.ride_requests r
        join public.users u on u.id = r.passenger_id
        left join public.extra_trip_holds h on h.ride_request_id = r.id
        where r.extra_trip and r.channel = p_channel
        order by r.created_at desc
        limit greatest(1, least(coalesce(p_limit,50), 200))) x), '[]'::jsonb));
end;
$$;
revoke all on function public.admin_extra_moto_trips_v1(text, integer) from public, anon;
grant execute on function public.admin_extra_moto_trips_v1(text, integer) to authenticated;

create or replace function public.admin_extra_moto_trips_set_v1(p_enabled boolean, p_max integer default null)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_prev boolean;
begin
  if auth.uid() is null or not public.is_admin()
     or coalesce(public.admin_access_context()->>'role','') <> 'super_admin' then
    raise exception 'Solo el administrador central puede cambiar este interruptor';
  end if;
  if p_max is not null and (p_max < 2 or p_max > 5) then
    raise exception 'El máximo de viajes a la vez debe estar entre 2 y 5';
  end if;
  select extra_moto_trips_enabled into v_prev from public.app_settings where id = true;
  update public.app_settings
     set extra_moto_trips_enabled = coalesce(p_enabled, false),
         extra_moto_trips_max = coalesce(p_max, extra_moto_trips_max)
   where id = true;
  insert into public.app_feature_switch_log(switch_key, enabled, previous, changed_by)
  values ('extra_moto_trips_enabled', coalesce(p_enabled,false), v_prev, auth.uid());
  return jsonb_build_object('enabled', coalesce(p_enabled,false),
    'max', (select extra_moto_trips_max from public.app_settings where id = true));
end;
$$;
revoke all on function public.admin_extra_moto_trips_set_v1(boolean, integer) from public, anon;
grant execute on function public.admin_extra_moto_trips_set_v1(boolean, integer) to authenticated;
