-- Viajes programados = precio fijo, aceptados por el conductor sin que el pasajero haga nada
-- (orden del propietario, 2026-12-11).
--
-- Problema: un viaje programado ofertado sale a los conductores unos minutos antes de la hora, pero cada
-- «aceptar» era una oferta que el pasajero tenía que elegir (duran ~60 s). Como el pasajero ya había
-- programado y no estaba mirando, nadie la elegía y el viaje se cancelaba. Con precio fijo el conductor
-- acepta y el viaje queda asignado.
--
-- Interruptor por alcance (entorno + país + zona): scheduled_fixed_price_enabled.
-- Nace ENCENDIDO solo en Prueba; en Producción apagado (sin regla = apagado) hasta orden del propietario.
--
-- Qué hace:
--  1. Al crear un viaje programado (no envío, no viaje adicional, sin cupón) lo convierte en precio fijo
--     con la tarifa del servidor y despacho secuencial (uno por uno), igual que billetera/cupón.
--  2. Un viaje fijo programado NO se despacha al crearlo ni lo toma el ciclo de 5 s hasta que llega su hora
--     de publicación (scheduled_publish_before_minutes antes). Al llegar, publish_due_scheduled_rides abre la
--     ventana de 180 s y lanza el despacho al conductor más cercano.
--  3. Si el pago es billetera y el saldo no alcanza, aplica el mismo pago mixto que los viajes inmediatos.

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
    'passenger_identity_verification_enabled','rain_surcharge_enabled','rain_simulation_iquique_enabled',
    'didit_id_reader_enabled','zego_calls_enabled',
    'call_normal_enabled','call_whatsapp_enabled',
    'mixed_wallet_payment_enabled','gift_coupons_bulk_enabled',
    'wallet_balance_check_enabled','wallet_fixed_price_enabled',
    'scheduled_fixed_price_enabled'
  ]
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('scheduled_fixed_price_enabled', 'preview', true)
on conflict do nothing;

-- 1. Precio fijo al crear el viaje programado.
create or replace function public.apply_scheduled_fixed_price()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_quote jsonb;
  v_increment numeric;
  v_fare numeric;
  v_country text;
  v_available numeric;
begin
  if new.scheduled_for is null
     or new.service_mode = 'parcel'
     or coalesce(new.extra_trip, false)
     or new.benefit_coupon_code is not null
     or new.zone_id is null
     or (new.pricing_mode = 'fixed' and new.dispatch_style = 'sequential') then
    return new;
  end if;
  if not public.feature_switch_enabled_v1('scheduled_fixed_price_enabled', new.passenger_id, new.zone_id, new.channel) then
    return new;
  end if;
  if new.special_fare_zone_id is null then
    if new.pickup_latitude is null or new.pickup_longitude is null
       or coalesce(new.route_distance_km, 0) <= 0 then
      raise exception 'Faltan los datos de la ruta para calcular el precio fijo';
    end if;
    v_quote := public.dynamic_pricing_quote_internal(
      new.category, new.route_distance_km, coalesce(new.route_duration_minutes, 0),
      new.pickup_latitude, new.pickup_longitude, new.channel);
    v_increment := public.fare_rounding_increment(
      coalesce(v_quote->>'currency', new.currency), new.channel);
    v_fare := public.fare_round_value(
      coalesce((v_quote->>'minimum_allowed_fare')::numeric,
               (v_quote->>'amount')::numeric), v_increment);
    if v_fare is null or v_fare <= 0 then
      raise exception 'No se pudo calcular el precio fijo';
    end if;
    new.proposed_fare := v_fare;
    new.base_fare := v_fare;
    new.currency := coalesce(v_quote->>'currency', new.currency);
    new.fare_rounding_increment := v_increment;
    new.demand_multiplier := coalesce((v_quote->>'demand_multiplier')::numeric, 1);
    new.demand_level := coalesce(v_quote->>'demand_level', 'normal');
  end if;
  new.pricing_mode := 'fixed';
  new.dispatch_style := 'sequential';

  if coalesce(new.payment_method, '') = 'wallet' then
    select z.country_code into v_country from public.service_zones z where z.id = new.zone_id;
    if v_country is not null
       and public.feature_switch_enabled_v1('mixed_wallet_payment_enabled', new.passenger_id, new.zone_id, new.channel) then
      v_available := greatest(public.wallet_free_balance_v1(new.passenger_id, v_country, new.channel), 0);
      if v_available > 0 and v_available < coalesce(new.proposed_fare, 0) then
        new.payment_method := 'cash';
        new.wallet_apply_requested := true;
      end if;
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists zy_scheduled_fixed_price on public.ride_requests;
create trigger zy_scheduled_fixed_price
  before insert on public.ride_requests
  for each row execute function public.apply_scheduled_fixed_price();

-- 2a. Al crear: un fijo programado todavía sin publicar no se despacha.
create or replace function public.start_fixed_dispatch()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if new.dispatch_style = 'sequential' then
    if new.scheduled_for is not null and new.scheduled_published_at is null then
      return new;
    end if;
    update public.ride_requests
       set dispatch_window_ends_at = now() + interval '180 seconds',
           expires_at = greatest(expires_at, now() + interval '4 minutes')
     where id = new.id;
    perform public.fixed_dispatch_advance_v1(new.id);
  end if;
  return new;
end;
$function$;

-- 2b. Ciclo de 5 s: no toma los fijos programados que aún no llegan a su hora de publicación.
create or replace function public.fixed_dispatch_tick_all_v1()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_id uuid; v_count integer := 0;
begin
  update public.ride_requests set status = 'cancelled', cancellation_reason = 'Tiempo de búsqueda vencido', updated_at = now()
   where dispatch_style = 'sequential' and status in ('searching','offers_received')
     and dispatch_exhausted_at is not null and dispatch_exhausted_at <= now() - interval '30 seconds';
  update public.ride_dispatch_attempts a set status = 'cancelled', responded_at = now()
   where a.status = 'pending' and exists (select 1 from public.ride_requests r where r.id = a.ride_request_id and r.status not in ('searching','offers_received'));
  for v_id in
    select r.id from public.ride_requests r
    where r.dispatch_style = 'sequential' and r.status in ('searching','offers_received') and r.expires_at > now()
      and r.dispatch_exhausted_at is null
      and (r.scheduled_for is null or r.scheduled_published_at is not null)
      and not exists (select 1 from public.ride_dispatch_attempts a where a.ride_request_id = r.id and a.status = 'pending' and a.expires_at > now())
    order by r.created_at limit 50
  loop
    perform public.fixed_dispatch_advance_v1(v_id);
    v_count := v_count + 1;
  end loop;
  return v_count;
end; $function$;

-- 2c. Cada minuto: al llegar la hora de publicación, el fijo programado arranca su despacho.
create or replace function public.publish_due_scheduled_rides()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  r public.ride_requests%rowtype; v_id uuid; v_lead integer; v_max numeric; v_count integer := 0;
begin
  select least(greatest(coalesce(scheduled_publish_before_minutes, 10), 5), 1440),
         coalesce(max_driver_request_radius_km, 15)
    into v_lead, v_max from public.app_settings where id = true;
  for v_id in
    select id from public.ride_requests
     where status = 'searching' and scheduled_for is not null
       and scheduled_published_at is null and expires_at > now()
       and scheduled_for <= now() + make_interval(mins => v_lead)
     order by scheduled_for
     limit 200
  loop
    update public.ride_requests set scheduled_published_at = now() where id = v_id;
    select * into r from public.ride_requests where id = v_id;
    if r.dispatch_style = 'sequential' then
      update public.ride_requests
         set dispatch_window_ends_at = now() + interval '180 seconds',
             dispatch_exhausted_at = null,
             expires_at = greatest(expires_at, now() + interval '4 minutes')
       where id = v_id;
      perform public.fixed_dispatch_advance_v1(v_id);
      v_count := v_count + 1;
      continue;
    end if;
    if r.zone_id is null or r.pickup_latitude is null or r.pickup_longitude is null then
      continue;
    end if;
    perform public.notify_ride_candidates(r, 0,
      least(greatest(coalesce(r.dispatch_ring_km, v_max), 1), 100));
    v_count := v_count + 1;
  end loop;
  return v_count;
end $function$;

-- La app consulta si el viaje programado va con precio fijo en la zona del pasajero.
create or replace function public.scheduled_fixed_price_enabled_v1(p_zone uuid default null)
returns boolean
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_zone uuid;
begin
  if v_uid is null then return false; end if;
  if p_zone is not null and exists (select 1 from public.service_zones z where z.id = p_zone and z.active) then
    v_zone := p_zone;
  else
    v_zone := public.feature_switch_zone_v1(v_uid);
  end if;
  if v_zone is null then return false; end if;
  return public.feature_switch_enabled_v1('scheduled_fixed_price_enabled', v_uid, v_zone,
                                          public.feature_switch_env_v1(v_uid));
end;
$$;
revoke all on function public.scheduled_fixed_price_enabled_v1(uuid) from public, anon;
grant execute on function public.scheduled_fixed_price_enabled_v1(uuid) to authenticated;
