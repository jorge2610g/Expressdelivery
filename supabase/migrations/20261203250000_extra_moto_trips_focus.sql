-- «Varios mototaxis»: la pantalla principal del viaje puede mostrar el viaje
-- que el pasajero eligió (en foco), sea el original o un taxista extra.
-- Nuevas funciones con 2 parámetros; las de 1 parámetro quedan igual salvo que
-- la consulta en vivo ahora prefiere el viaje original sobre los extra.

do $$
declare
  v_def text;
  v_new text;
begin
  -- Estado de inicio con viaje en foco.
  select pg_get_functiondef('public.passenger_home_state_v2(text)'::regprocedure) into v_def;
  v_new := replace(v_def,
    'passenger_home_state_v2(p_channel text DEFAULT ''production''::text)',
    'passenger_home_state_v2(p_channel text, p_focus_ride_request_id uuid)');
  if v_new = v_def then raise exception 'firma inicio no encontrada'; end if;
  v_def := v_new;
  v_new := replace(v_def,
    E'order by coalesce((select r2.extra_trip from public.ride_requests r2 where r2.id=ride_request_id),false) asc,',
    E'order by (ride_request_id is not distinct from p_focus_ride_request_id) desc,\n    coalesce((select r2.extra_trip from public.ride_requests r2 where r2.id=ride_request_id),false) asc,');
  if v_new = v_def then raise exception 'orden inicio no encontrado'; end if;
  execute v_new;

  -- Consulta en vivo con viaje en foco.
  select pg_get_functiondef('public.passenger_active_trip_live_state_v2(text)'::regprocedure) into v_def;
  v_new := replace(v_def,
    'passenger_active_trip_live_state_v2(p_channel text DEFAULT ''production''::text)',
    'passenger_active_trip_live_state_v2(p_channel text, p_focus_ride_request_id uuid)');
  if v_new = v_def then raise exception 'firma vivo no encontrada'; end if;
  v_def := v_new;
  v_new := replace(v_def,
    E'order by t.created_at desc\n  limit 1;',
    E'order by (t.ride_request_id is not distinct from p_focus_ride_request_id) desc,\n    coalesce(r.extra_trip,false) asc, t.created_at desc\n  limit 1;');
  if v_new = v_def then raise exception 'orden vivo no encontrado'; end if;
  execute v_new;

  -- La versión de 1 parámetro también prefiere el viaje original.
  select pg_get_functiondef('public.passenger_active_trip_live_state_v2(text)'::regprocedure) into v_def;
  v_new := replace(v_def,
    E'order by t.created_at desc\n  limit 1;',
    E'order by coalesce(r.extra_trip,false) asc, t.created_at desc\n  limit 1;');
  if v_new = v_def then raise exception 'orden vivo 1p no encontrado'; end if;
  execute v_new;
end $$;

revoke all on function public.passenger_home_state_v2(text, uuid) from public, anon;
grant execute on function public.passenger_home_state_v2(text, uuid) to authenticated;
revoke all on function public.passenger_active_trip_live_state_v2(text, uuid) from public, anon;
grant execute on function public.passenger_active_trip_live_state_v2(text, uuid) to authenticated;
