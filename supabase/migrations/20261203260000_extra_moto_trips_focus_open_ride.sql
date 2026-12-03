-- «Varios mototaxis»: si el viaje en foco todavía está buscando conductor, la
-- pantalla principal muestra esa búsqueda en vez del viaje en curso.
do $$
declare
  v_def text;
  v_new text;
begin
  select pg_get_functiondef('public.passenger_home_state_v2(text, uuid)'::regprocedure) into v_def;

  v_new := replace(v_def,
    E'  v_open_ride public.ride_requests%rowtype;\n',
    E'  v_open_ride public.ride_requests%rowtype;\n  v_focus_ride public.ride_requests%rowtype;\n');
  if v_new = v_def then raise exception 'declaracion no encontrada'; end if;
  v_def := v_new;

  v_new := replace(v_def,
    E'  select * into v_active_delivery\n',
    E'  -- «Varios mototaxis»: si el viaje en foco todavia esta buscando conductor,\n  -- la pantalla principal muestra esa busqueda en vez del viaje en curso.\n  if p_focus_ride_request_id is not null then\n    select * into v_focus_ride\n    from public.ride_requests\n    where id=p_focus_ride_request_id\n      and passenger_id=v_uid\n      and channel=v_channel\n      and status in (''searching'',''offers_received'')\n      and expires_at>now()-interval ''30 seconds'';\n    if v_focus_ride.id is not null then\n      v_open_ride:=v_focus_ride;\n      v_active_trip:=null;\n    end if;\n  end if;\n\n  select * into v_active_delivery\n');
  if v_new = v_def then raise exception 'punto de insercion no encontrado'; end if;
  execute v_new;
end $$;

revoke all on function public.passenger_home_state_v2(text, uuid) from public, anon;
grant execute on function public.passenger_home_state_v2(text, uuid) to authenticated;
