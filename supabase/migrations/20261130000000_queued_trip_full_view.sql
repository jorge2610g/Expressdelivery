-- Viaje en espera: la oferta al conductor trae los mismos datos que una
-- solicitud normal (mapa, direcciones, pasajero) y el pasajero recibe los
-- datos del conductor y su posición para verlo como un viaje normal.

create or replace function public.driver_queued_offer_v1()
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid(); v_offer jsonb; v_queued jsonb;
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  select jsonb_build_object(
           'id', r.id, 'ride_request_id', r.id, 'passenger_id', r.passenger_id,
           'category', r.category, 'service_mode', r.service_mode, 'channel', r.channel, 'zone_id', r.zone_id,
           'proposed_fare', r.proposed_fare, 'currency', r.currency, 'payment_method', r.payment_method,
           'pricing_mode', r.pricing_mode, 'dispatch_style', 'sequential',
           'pickup_address', r.pickup_address, 'pickup_latitude', r.pickup_latitude, 'pickup_longitude', r.pickup_longitude,
           'destination_address', r.destination_address, 'destination_latitude', r.destination_latitude,
           'destination_longitude', r.destination_longitude,
           'route_distance_km', r.route_distance_km, 'route_duration_minutes', r.route_duration_minutes,
           'expires_at', r.expires_at, 'created_at', r.created_at,
           'fixed_attempt_expires_at', a.expires_at,
           'pickup_km_from_destination', round(a.distance_km::numeric, 2),
           'passenger_first_name', nullif(split_part(btrim(coalesce(pu.full_name, '')), ' ', 1), ''),
           'passenger_avatar_url', nullif(btrim(coalesce(pu.avatar_url, '')), ''),
           'passenger_rating', pr.rating, 'passenger_rating_count', coalesce(pr.rating_count, 0),
           'seconds_left', greatest(0, ceil(extract(epoch from (a.expires_at - now())))))
    into v_offer
  from public.ride_dispatch_attempts a
  join public.ride_requests r on r.id = a.ride_request_id
  left join public.users pu on pu.id = r.passenger_id
  left join lateral (
    select round(avg(x.score)::numeric, 2) as rating, count(*)::int as rating_count
    from public.ratings x where x.to_user_id = r.passenger_id and x.rated_role = 'passenger'
  ) pr on true
  where a.driver_id = v_uid and a.status = 'pending' and a.queued = true and a.expires_at > now()
    and r.status in ('searching','offers_received') and r.queued_driver_id is null
  order by a.offered_at desc limit 1;
  select jsonb_build_object(
           'ride_request_id', r.id, 'proposed_fare', r.proposed_fare, 'currency', r.currency,
           'pickup_address', r.pickup_address,
           'passenger_first_name', nullif(split_part(btrim(coalesce(pu.full_name, '')), ' ', 1), ''),
           'queued_trip_id', r.queued_trip_id)
    into v_queued
  from public.ride_requests r
  left join public.users pu on pu.id = r.passenger_id
  where r.queued_driver_id = v_uid and r.status in ('searching','offers_received')
  order by r.queued_at desc limit 1;
  return jsonb_build_object('offer', v_offer, 'queued', v_queued, 'server_now', now());
end; $$;
revoke execute on function public.driver_queued_offer_v1() from anon, public;
grant execute on function public.driver_queued_offer_v1() to authenticated;

-- Estado del pasajero: bloque «queued» con todo lo necesario para mostrarlo
-- como un viaje normal (conductor, vehículo, posición, recogida y destino).
do $migration$
declare
  v_sql text; v_start int; v_endmark text := '''server_now'', now());'; v_end int; v_new text;
begin
  select pg_get_functiondef('public.passenger_fixed_dispatch_state_v1(uuid)'::regprocedure) into v_sql;
  v_start := strpos(v_sql, '''queued'', case when v_ride.queued_driver_id');
  v_end := strpos(v_sql, v_endmark);
  if v_start = 0 or v_end = 0 or v_end < v_start then
    raise exception 'passenger_fixed_dispatch_state_v1 changed: review before applying';
  end if;
  v_new :=
    '''queued'', case when v_ride.queued_driver_id is null then null else (' || chr(10) ||
    '      select jsonb_build_object(''driver_id'', qd.id, ''full_name'', qu.full_name, ''avatar_url'', qu.avatar_url,' || chr(10) ||
    '        ''rating'', qd.rating, ''completed_trips'', qd.completed_trips, ''vehicle_summary'', qd.vehicle_summary,' || chr(10) ||
    '        ''vehicle_color'', qv.color, ''vehicle_brand'', qv.brand, ''vehicle_model'', qv.model,' || chr(10) ||
    '        ''vehicle_plate'', qv.plate, ''vehicle_type'', qv.vehicle_type,' || chr(10) ||
    '        ''latitude'', qd.latitude, ''longitude'', qd.longitude, ''heading_degrees'', qd.heading_degrees,' || chr(10) ||
    '        ''pickup_latitude'', v_ride.pickup_latitude, ''pickup_longitude'', v_ride.pickup_longitude,' || chr(10) ||
    '        ''pickup_address'', v_ride.pickup_address, ''destination_address'', v_ride.destination_address,' || chr(10) ||
    '        ''destination_latitude'', v_ride.destination_latitude, ''destination_longitude'', v_ride.destination_longitude,' || chr(10) ||
    '        ''payment_method'', v_ride.payment_method, ''category'', v_ride.category,' || chr(10) ||
    '        ''queued_at'', v_ride.queued_at,' || chr(10) ||
    '        ''eta_minutes'', case when qd.latitude is null or r1.destination_latitude is null or v_ride.pickup_latitude is null then null else' || chr(10) ||
    '          greatest(1, ceil((public.geo_distance_km(qd.latitude, qd.longitude, r1.destination_latitude, r1.destination_longitude)' || chr(10) ||
    '            + public.geo_distance_km(r1.destination_latitude, r1.destination_longitude, v_ride.pickup_latitude, v_ride.pickup_longitude)) * 3)) end)' || chr(10) ||
    '      from public.driver_profiles qd' || chr(10) ||
    '      join public.users qu on qu.id = qd.id' || chr(10) ||
    '      left join lateral (select v.color, v.brand, v.model, v.plate, v.vehicle_type from public.driver_vehicles v' || chr(10) ||
    '                         where v.driver_id = qd.id and v.is_active order by v.created_at desc limit 1) qv on true' || chr(10) ||
    '      left join public.trips qt on qt.id = v_ride.queued_trip_id' || chr(10) ||
    '      left join public.ride_requests r1 on r1.id = qt.ride_request_id' || chr(10) ||
    '      where qd.id = v_ride.queued_driver_id) end,' || chr(10) ||
    '    ';
  execute left(v_sql, v_start - 1) || v_new || substr(v_sql, v_end);
end
$migration$;
