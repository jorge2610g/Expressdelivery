-- La pantalla de ofertas del pasajero lee `passenger_live_offer_state_v2`, que no
-- traía la distancia del conductor: sin ella no salía el aviso «Este conductor está
-- lejos» ni los km de la tarjeta. Mismo dato que ya da `passenger_pending_ride_offers`.
do $do$
declare
  a text := $a$'driver_profiles',jsonb_build_object($a$;
  p oid;
  f text;
  n integer := 0;
begin
  for p in select oid from pg_proc
            where pronamespace = 'public'::regnamespace and proname = 'passenger_live_offer_state_v2' loop
    f := pg_get_functiondef(p);
    n := n + 1;
    if position('driver_distance_km' in f) > 0 then continue; end if;
    if length(f) - length(replace(f, a, '')) <> length(a) then
      raise exception 'passenger_live_offer_state_v2 cambió';
    end if;
    execute replace(f, a, $n$'driver_distance_km',round(public.geo_distance_km(
            v_ride.pickup_latitude::numeric,v_ride.pickup_longitude::numeric,
            dp.latitude::numeric,dp.longitude::numeric)::numeric,1),
          $n$ || a);
  end loop;
  if n <> 2 then raise exception 'Se esperaban 2 versiones de passenger_live_offer_state_v2, hay %', n; end if;
end $do$;
