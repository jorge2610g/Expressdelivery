-- Los avisos de viaje ya no dependen de que el GPS esté al día (orden del propietario,
-- 2026-12-21): el conductor en línea recibe el aviso aunque su teléfono haya dejado de
-- mandar ubicación. El rango se mide con su última ubicación conocida. Solo deja de
-- recibir si está fuera de línea, fuera del rango o, en precio fijo, si no es su turno.
--
--  1. Taxi, envíos y restaurante: se quita el límite de 3 minutos.
--  2. Ofertado: el bloqueo de 15 segundos ya no se salta un pedido distinto; solo
--     evita repetir el aviso del mismo pedido.
--  3. Precio fijo (uno a uno): quien lleva más de 30 minutos sin señal pasa al final
--     de la fila, para que el pasajero no gaste los turnos de 30 s en teléfonos apagados.
--
-- No cambia el mapa del pasajero (nearby_online_driver_markers) ni el encadenado de
-- viajes (queued_dispatch_candidates_v1), que sí necesitan la posición actual.
-- Se parchea la definición vigente y se aborta si no tiene la forma esperada.
do $mig$
declare
  v_def text;
  v_fresh constant text := E'    and dp.location_updated_at is not null\n    and dp.location_updated_at > now() - interval ''3 minutes''\n';
  v_fn regprocedure;
begin
  foreach v_fn in array array[
    'public.ride_dispatch_candidates(public.ride_requests,numeric,numeric)'::regprocedure,
    'public.delivery_fixed_dispatch_candidates_v1(public.delivery_requests,numeric)'::regprocedure
  ] loop
    v_def := pg_get_functiondef(v_fn);
    if position(v_fresh in v_def) = 0 then
      raise exception '% no tiene la forma esperada', v_fn;
    end if;
    execute replace(v_def, v_fresh, '');
  end loop;

  v_def := pg_get_functiondef('public.notify_ride_candidates(public.ride_requests,numeric,numeric)'::regprocedure);
  if position('where public.driver_request_push_locks.locked_until <= now()' in v_def) = 0 then
    raise exception 'notify_ride_candidates no tiene la forma esperada';
  end if;
  execute replace(v_def,
    'where public.driver_request_push_locks.locked_until <= now()',
    E'where public.driver_request_push_locks.locked_until <= now()\n       or public.driver_request_push_locks.ride_request_id is distinct from excluded.ride_request_id');

  v_def := pg_get_functiondef('public.fixed_dispatch_advance_v1(uuid)'::regprocedure);
  if position('select * from free union all select * from soon' in v_def) = 0
     or position('near as (select min(distance_km) as d0 from cands)' in v_def) = 0
     or position('order by case when cfg.on_' in v_def) = 0 then
    raise exception 'fixed_dispatch_advance_v1 no tiene la forma esperada';
  end if;
  v_def := replace(v_def, 'select * from free union all select * from soon',
    E'select x.*, coalesce(dp.location_updated_at < now() - interval ''30 minutes'', true) as sin_senal\n'
    || E'      from (select * from free union all select * from soon) x\n'
    || '      join public.driver_profiles dp on dp.id = x.driver_id');
  v_def := replace(v_def, 'near as (select min(distance_km) as d0 from cands)',
    'near as (select min(distance_km) as d0 from cands where not sin_senal)');
  v_def := replace(v_def, 'order by case when cfg.on_', 'order by c.sin_senal, case when cfg.on_');
  execute v_def;

  v_def := pg_get_functiondef('public.delivery_fixed_dispatch_advance_v1(uuid)'::regprocedure);
  if position(E'order by c.distance_km asc\n   limit 1' in v_def) = 0 then
    raise exception 'delivery_fixed_dispatch_advance_v1 no tiene la forma esperada';
  end if;
  execute replace(v_def, E'order by c.distance_km asc\n   limit 1',
    E'order by (select coalesce(dp.location_updated_at < now() - interval ''30 minutes'', true)\n'
    || E'               from public.driver_profiles dp where dp.id = c.driver_id),\n'
    || E'            c.distance_km asc\n   limit 1');
end
$mig$;
