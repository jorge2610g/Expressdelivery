-- Mapa en vivo del repartidor para el local («Ver en el mapa» en Mis solicitudes).
-- Interruptor por alcance (entorno + país + zona): Producción apagado, Prueba encendido.
-- Sin interruptor encendido no se entrega ninguna ubicación.

-- 1. Clave nueva en la lista de interruptores por alcance (copia de 20261216120000 + clave nueva).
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
    'marketplace_courier_live_map_enabled'
  ]::text[];
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('marketplace_courier_live_map_enabled','preview',true)
on conflict do nothing;

-- 2. ¿Está encendido el mapa en vivo para este local? (zona del local + entorno de la cuenta)
create or replace function public.marketplace_courier_live_enabled_v1(
  p_merchant_id uuid, p_channel text)
returns boolean
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_zone uuid;
begin
  perform public.marketplace_portal_role(p_merchant_id, p_channel);
  select m.zone_id into v_zone from public.marketplace_merchants m where m.id = p_merchant_id;
  return public.feature_switch_enabled_v1(
    'marketplace_courier_live_map_enabled', auth.uid(), v_zone, lower(p_channel));
end $$;
revoke all on function public.marketplace_courier_live_enabled_v1(uuid, text) from public, anon;
grant execute on function public.marketplace_courier_live_enabled_v1(uuid, text) to authenticated;

-- 3. Posición del repartidor mientras el viaje está en curso. Termina con el viaje.
create or replace function public.marketplace_courier_live_v1(
  p_merchant_id uuid, p_ride_request_id uuid, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_trip public.trips%rowtype;
  v_ride public.ride_requests%rowtype;
  v_m public.marketplace_merchants%rowtype;
  v_drv public.driver_profiles%rowtype;
  v_u public.users%rowtype;
begin
  if not public.marketplace_courier_live_enabled_v1(p_merchant_id, p_channel) then
    return jsonb_build_object('feature_enabled', false, 'active', false);
  end if;
  if not exists (select 1 from public.marketplace_courier_requests cr
                  where cr.merchant_id = p_merchant_id and cr.ride_request_id = p_ride_request_id) then
    raise exception 'No autorizado';
  end if;
  select * into v_trip from public.trips t
   where t.ride_request_id = p_ride_request_id order by t.created_at desc limit 1;
  if not found or v_trip.status in ('completed', 'cancelled') or v_trip.driver_id is null then
    return jsonb_build_object('feature_enabled', true, 'active', false,
                              'trip_status', v_trip.status);
  end if;
  select * into v_ride from public.ride_requests where id = p_ride_request_id;
  select * into v_m from public.marketplace_merchants where id = p_merchant_id;
  select * into v_drv from public.driver_profiles where id = v_trip.driver_id;
  select * into v_u from public.users where id = v_trip.driver_id;
  return jsonb_build_object(
    'feature_enabled', true, 'active', true,
    'trip_id', v_trip.id, 'trip_status', v_trip.status,
    'can_chat', (v_trip.passenger_id = auth.uid()),
    'driver_name', nullif(trim(v_u.full_name), ''),
    'driver_latitude', v_drv.latitude, 'driver_longitude', v_drv.longitude,
    'driver_heading', v_drv.heading_degrees, 'driver_updated_at', v_drv.location_updated_at,
    'store_latitude', coalesce(v_m.latitude, v_ride.pickup_latitude),
    'store_longitude', coalesce(v_m.longitude, v_ride.pickup_longitude),
    'destination_latitude', v_ride.destination_latitude,
    'destination_longitude', v_ride.destination_longitude);
end $$;
revoke all on function public.marketplace_courier_live_v1(uuid, uuid, text) from public, anon;
grant execute on function public.marketplace_courier_live_v1(uuid, uuid, text) to authenticated;
