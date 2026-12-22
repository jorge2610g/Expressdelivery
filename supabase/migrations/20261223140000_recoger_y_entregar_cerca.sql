-- Recoger y entregar solo cerca del punto (pedido del propietario, 2026-12-22).
-- Restaurante, supermercado y envíos: el repartidor debe estar cerca del local o
-- remitente para «Llegué» y recoger, y cerca del cliente para entregar. No toca
-- los viajes de pasajeros. Se enciende por entorno, país y zona desde el panel y
-- nace apagado en todas partes.

alter table public.app_settings
  add column if not exists service_arrival_radius_m integer not null default 200;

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
    'marketplace_fixed_dispatch_enabled',
    'marketplace_pickup_release_enabled',
    'passenger_service_bar_enabled',
    'marketplace_veripagos_real_test_enabled',
    'socure_docv_enabled',
    'service_arrival_radius_enabled'
  ]::text[];
$function$;

-- Null = puede seguir. Si no, el motivo para el repartidor.
create or replace function public.service_arrival_block_v1(
  p_driver uuid, p_env text, p_zone uuid, p_lat numeric, p_lng numeric, p_place text)
returns text
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_radius integer;
  v_lat numeric; v_lng numeric; v_at timestamptz;
  v_km numeric;
begin
  if p_lat is null or p_lng is null
     or not public.feature_switch_enabled_v1('service_arrival_radius_enabled', p_driver, p_zone, p_env) then
    return null;
  end if;
  select coalesce(max(s.service_arrival_radius_m), 200) into v_radius from public.app_settings s;
  select dp.latitude, dp.longitude, dp.location_updated_at into v_lat, v_lng, v_at
    from public.driver_profiles dp where dp.id = p_driver;
  if v_lat is null or v_lng is null then
    return 'No tenemos tu ubicación. Activa el GPS e inténtalo de nuevo.';
  end if;
  v_km := public.geo_distance_km(v_lat, v_lng, p_lat, p_lng);
  if v_km * 1000 <= v_radius then return null; end if;
  -- Lejos y con una posición vieja: puede ser el GPS y no el repartidor.
  if v_at is null or v_at < now() - interval '3 minutes' then
    return 'Tu ubicación no está actualizada. Activa el GPS, espera unos segundos e inténtalo de nuevo.';
  end if;
  return 'Estás a ' || replace(to_char(greatest(v_km, 0.1), 'FM999990.0'), '.', ',')
    || ' km ' || p_place || '. Acércate a menos de ' || v_radius || ' m para continuar.';
end;
$function$;

revoke all on function public.service_arrival_block_v1(uuid,text,uuid,numeric,numeric,text)
  from public, anon, authenticated;

-- La app pregunta antes de «Llegué al local» y «Llegué con el cliente», que no
-- cambian el estado en el servidor.
create or replace function public.driver_delivery_arrival_v1(p_delivery_id uuid, p_step text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_d public.delivery_requests%rowtype;
  v_zone uuid;
  v_block text;
begin
  if p_step not in ('pickup','dropoff') then raise exception 'Paso no válido'; end if;
  select * into v_d from public.delivery_requests where id = p_delivery_id and courier_id = auth.uid();
  if not found then raise exception 'No autorizado'; end if;
  select o.zone_id into v_zone from public.marketplace_orders o where o.id = v_d.marketplace_order_id;
  v_block := case p_step
    when 'pickup' then public.service_arrival_block_v1(
      v_d.courier_id, v_d.channel, v_zone, v_d.pickup_latitude, v_d.pickup_longitude, 'del local')
    else public.service_arrival_block_v1(
      v_d.courier_id, v_d.channel, v_zone, v_d.dropoff_latitude, v_d.dropoff_longitude, 'del cliente') end;
  return jsonb_build_object('ok', v_block is null, 'message', v_block);
end;
$function$;

revoke all on function public.driver_delivery_arrival_v1(uuid,text) from public, anon;
grant execute on function public.driver_delivery_arrival_v1(uuid,text) to authenticated;

-- El servidor lo exige al recoger y al entregar. Solo al propio repartidor: el
-- panel y los procesos automáticos no se bloquean.
create or replace function public.delivery_arrival_guard_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_zone uuid;
  v_block text;
begin
  if new.status is not distinct from old.status or new.courier_id is null
     or auth.uid() is distinct from new.courier_id
     or new.status not in ('picked_up','delivered') then
    return new;
  end if;
  select o.zone_id into v_zone from public.marketplace_orders o where o.id = new.marketplace_order_id;
  v_block := case new.status
    when 'picked_up' then public.service_arrival_block_v1(
      new.courier_id, new.channel, v_zone, new.pickup_latitude, new.pickup_longitude, 'del local')
    else public.service_arrival_block_v1(
      new.courier_id, new.channel, v_zone, new.dropoff_latitude, new.dropoff_longitude, 'del cliente') end;
  if v_block is not null then raise exception '%', v_block; end if;
  return new;
end;
$function$;

drop trigger if exists service_arrival_guard on public.delivery_requests;
create trigger service_arrival_guard
  before update of status on public.delivery_requests
  for each row execute function public.delivery_arrival_guard_v1();

create or replace function public.parcel_arrival_guard_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_r record;
  v_block text;
begin
  if new.status is not distinct from old.status
     or auth.uid() is distinct from new.driver_id
     or new.status not in ('driver_waiting','in_progress','completed') then
    return new;
  end if;
  select r.service_mode, r.zone_id, r.pickup_latitude, r.pickup_longitude,
         r.destination_latitude, r.destination_longitude
    into v_r from public.ride_requests r where r.id = new.ride_request_id;
  -- Solo envíos: un viaje de pasajero puede terminar antes del destino.
  if v_r.service_mode is distinct from 'parcel' then return new; end if;
  v_block := case when new.status = 'completed'
    then public.service_arrival_block_v1(
      new.driver_id, new.channel, v_r.zone_id, v_r.destination_latitude, v_r.destination_longitude, 'del destinatario')
    else public.service_arrival_block_v1(
      new.driver_id, new.channel, v_r.zone_id, v_r.pickup_latitude, v_r.pickup_longitude, 'del punto de recogida') end;
  if v_block is not null then raise exception '%', v_block; end if;
  return new;
end;
$function$;

drop trigger if exists service_arrival_guard on public.trips;
create trigger service_arrival_guard
  before update of status on public.trips
  for each row execute function public.parcel_arrival_guard_v1();
