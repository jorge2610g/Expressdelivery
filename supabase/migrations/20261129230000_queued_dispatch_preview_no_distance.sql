-- Viaje en espera: en cuentas de Prueba (canal preview) no se exige cercanía
-- al destino ni a la recogida, para poder probar el flujo. Producción conserva
-- los límites de app_settings (queued_dispatch_end_km / queued_dispatch_pickup_km).
create or replace function public.queued_dispatch_candidates_v1(p_ride public.ride_requests)
returns table(driver_id uuid, distance_km numeric)
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_end numeric; v_pickup numeric; v_preview boolean := p_ride.channel = 'preview';
begin
  if p_ride.service_mode = 'parcel'
     or p_ride.pickup_latitude is null or p_ride.pickup_longitude is null
     or not public.queued_dispatch_enabled_v1(p_ride.channel) then
    return;
  end if;
  select coalesce(queued_dispatch_end_km, 1), coalesce(queued_dispatch_pickup_km, 2)
    into v_end, v_pickup from public.app_settings where id = true;
  return query
  select dp.id,
         (public.geo_distance_km(dp.latitude, dp.longitude, r1.destination_latitude, r1.destination_longitude)
          + public.geo_distance_km(r1.destination_latitude, r1.destination_longitude,
                                   p_ride.pickup_latitude, p_ride.pickup_longitude))::numeric
  from public.driver_profiles dp
  join public.users u on u.id = dp.id
  join public.trips t on t.driver_id = dp.id and t.status = 'in_progress'
  join public.ride_requests r1 on r1.id = t.ride_request_id
  where dp.approval_status = 'approved'
    and dp.online_status = 'busy'
    and u.account_status = 'active'
    and u.active_mode = 'driver'
    and dp.id <> p_ride.passenger_id
    and dp.zone_id = p_ride.zone_id
    and r1.service_mode <> 'parcel'
    and r1.destination_latitude is not null and r1.destination_longitude is not null
    and dp.latitude is not null and dp.longitude is not null
    and dp.location_updated_at is not null
    and dp.location_updated_at > now() - interval '3 minutes'
    and public.same_operational_scope(dp.id, p_ride.passenger_id)
    and public.driver_subscription_allows_dispatch(dp.id)
    and (v_preview or public.geo_distance_km(dp.latitude, dp.longitude, r1.destination_latitude, r1.destination_longitude) <= v_end)
    and (v_preview or public.geo_distance_km(r1.destination_latitude, r1.destination_longitude,
                               p_ride.pickup_latitude, p_ride.pickup_longitude) <= v_pickup)
    and not exists (
      select 1 from public.ride_requests q
      where q.queued_driver_id = dp.id and q.status in ('searching','offers_received'));
end;
$$;
revoke all on function public.queued_dispatch_candidates_v1(public.ride_requests) from public, anon, authenticated;
