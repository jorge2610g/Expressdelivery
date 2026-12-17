-- Mapa en vivo: agrega calificación y tipo de vehículo del repartidor (para la ficha del mapa).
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
    'driver_rating', v_drv.rating,
    'vehicle_type', (select dv.vehicle_type from public.driver_vehicles dv
                      where dv.driver_id = v_trip.driver_id and dv.is_active
                      order by dv.created_at desc limit 1),
    'driver_latitude', v_drv.latitude, 'driver_longitude', v_drv.longitude,
    'driver_heading', v_drv.heading_degrees, 'driver_updated_at', v_drv.location_updated_at,
    'store_latitude', coalesce(v_m.latitude, v_ride.pickup_latitude),
    'store_longitude', coalesce(v_m.longitude, v_ride.pickup_longitude),
    'destination_latitude', v_ride.destination_latitude,
    'destination_longitude', v_ride.destination_longitude);
end $$;
revoke all on function public.marketplace_courier_live_v1(uuid, uuid, text) from public, anon;
grant execute on function public.marketplace_courier_live_v1(uuid, uuid, text) to authenticated;
