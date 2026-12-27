-- Funciones del panel con las formas de pedir (20270106000000). Todo inventado.
\set pasajero '''00000000-0000-0000-0000-0000000000b1'''
\set conductor '''00000000-0000-0000-0000-0000000000c1'''
\set admin '''00000000-0000-0000-0000-0000000000ad'''
update public.trips set status = 'cancelled';
update public.ride_requests set status = 'cancelled' where status in ('searching', 'offers_received');
select set_config('test.activos', '0', false), set_config('test.lluvia', '0', false);

-- Pide en la forma indicada, deja al conductor libre y, si se pide, le asigna el viaje como en la app.
create function t.buscando(p_modo text) returns uuid language plpgsql as $$
declare v uuid;
begin
  update public.driver_profiles set online_status = 'online' where id = '00000000-0000-0000-0000-0000000000c1';
  update public.trips set status = 'completed' where status not in ('completed', 'cancelled');
  if p_modo = 'agreed' then
    v := t.sin_destino();
  else
    v := t.pedir(nullif(p_modo, 'normal'), case when p_modo = 'normal' then 3000 end);
  end if;
  return v;
end $$;
create function t.asignado(p_modo text) returns uuid language plpgsql as $$
declare v uuid := t.buscando(p_modo); v_offer uuid;
begin
  if p_modo = 'agreed' then
    perform set_config('test.uid', '00000000-0000-0000-0000-0000000000c1', false);
    perform public.driver_accept_agreed_ride_v1(v, 'preview');
  else
    insert into public.driver_offers(ride_request_id, driver_id, proposed_fare)
      values (v, '00000000-0000-0000-0000-0000000000c1', 3200) returning id into v_offer;
    perform set_config('test.uid', '00000000-0000-0000-0000-0000000000b1', false);
    perform public.select_ride_offer(v_offer);
  end if;
  perform set_config('test.uid', '00000000-0000-0000-0000-0000000000ad', false);
  delete from public.notifications;
  return v;
end $$;
create function t.viaje(p uuid) returns public.trips language sql as $$ select * from public.trips where ride_request_id = p $$;
create function t.sol(p uuid) returns public.ride_requests language sql as $$ select * from public.ride_requests where id = p $$;
create function t.aviso(p_titulo text) returns text language sql as $$ select body from public.notifications where title = p_titulo $$;
create function t.fila(p uuid) returns jsonb language sql as $$
  select row_data from public.admin_service_rows_v1('preview', '00000000-0000-0000-0000-0000000000a1', now(), now(), p) $$;
create function t.accion(p uuid, p_action text, p_driver uuid default null, p_fare numeric default null) returns jsonb
language sql as $$ select public.admin_service_action_v1(p_channel => 'preview', p_id => p, p_action => p_action,
  p_driver_id => p_driver, p_reason => 'motivo de prueba', p_fare => p_fare) $$;

-- «Liberar» desde el detalle del viaje: la copia vuelve a buscar.
create table t.r(modo text, id uuid, nuevo uuid);
do $$
declare m text; v uuid; j jsonb;
begin
  foreach m in array array['normal', 'driver_offer', 'agreed'] loop
    v := t.asignado(m);
    j := public.admin_trip_action_v1((t.viaje(v)).id, 'release', 'preview', null, 'motivo de prueba');
    insert into t.r values (m, v, (j->>'new_ride_request_id')::uuid);
  end loop;
end $$;
select t.ok(s.status = 'searching' and s.proposed_fare = 3000, 'liberar normal conserva el precio')
  from t.r, t.sol(t.r.nuevo) s where modo = 'normal';
select t.ok(s.status = 'searching' and s.proposed_fare is null and s.pricing_mode = 'driver_offer'
  and (t.sol(t.r.id)).proposed_fare = 3200, 'liberar tarifa del conductor: busca sin precio')
  from t.r, t.sol(t.r.nuevo) s where modo = 'driver_offer';
select t.ok(s.status = 'searching' and s.proposed_fare is null and s.destination_address is null
  and s.destination_latitude is null and s.pricing_mode = 'agreed', 'liberar sin destino')
  from t.r, t.sol(t.r.nuevo) s where modo = 'agreed';

-- «Liberar» desde «Pedidos y viajes»: la misma solicitud vuelve a buscar y cambia el aviso.
do $$
declare m text; v uuid;
begin
  delete from t.r;
  foreach m in array array['normal', 'driver_offer', 'agreed'] loop
    v := t.asignado(m);
    perform t.accion(v, 'release');
    perform t.ok((t.sol(v)).status = 'searching' and (t.sol(v)).proposed_fare is not distinct from
      case m when 'normal' then 3000 end, 'liberar en la lista: ' || m);
    perform t.ok(t.aviso('Buscando otro conductor') = case m
      when 'normal' then 'Tu viaje sigue activo y conserva su precio.'
      when 'driver_offer' then 'Tu viaje sigue activo. El próximo conductor enviará su precio.'
      else 'Tu viaje sigue activo.' end, 'aviso de liberar: ' || m);
    update public.ride_requests set status = 'cancelled' where id = v;
  end loop;
end $$;

-- Iniciar y completar.
do $$
declare m text; v uuid; v_trip uuid;
begin
  foreach m in array array['normal', 'driver_offer', 'agreed'] loop
    v := t.asignado(m); v_trip := (t.viaje(v)).id;
    perform t.accion(v, 'start');
    perform t.ok(t.aviso('Viaje iniciado') = case when m = 'agreed' then 'Un administrador inició el viaje.'
      else 'Un administrador inició el viaje. Continúa hacia el destino.' end, 'iniciar: ' || m);
    perform t.accion(v, 'complete');
    perform t.ok((t.viaje(v)).status = 'completed', 'completar: ' || m);
    if m = 'agreed' then
      perform t.ok(not exists (select 1 from public.payment_transactions where trip_id = v_trip)
        and (t.viaje(v)).payment_status = 'pending' and (t.viaje(v)).final_fare is null, 'sin destino: sin pago');
      perform t.ok(t.aviso('Viaje finalizado') = 'Ya puedes calificar al conductor.'
        and t.aviso('Viaje completado') = 'El viaje quedó registrado correctamente.'
        and t.aviso('Llegaste a destino') is null, 'sin destino: avisos sin ganancias');
    else
      perform t.ok((select amount = 3200 and status = 'paid' from public.payment_transactions where trip_id = v_trip),
        'con precio: paga ' || m);
      perform t.ok(t.aviso('Llegaste a destino') = 'Tu viaje finalizó. Ya puedes calificar al conductor.'
        and t.aviso('Viaje completado') = 'El viaje quedó registrado en tus ganancias.', 'avisos como antes: ' || m);
    end if;
  end loop;
end $$;

-- Asignar a mano.
select set_config('test.uid', :admin, false);
create table t.m as select 'normal' modo, t.buscando('normal') id;
insert into t.m select 'driver_offer', t.buscando('driver_offer');
insert into t.m select 'agreed', t.buscando('agreed');
update public.driver_profiles set online_status = 'online';
select t.ok(t.fila(id)->>'pricing_mode' = case modo when 'normal' then 'offer' else modo end
  and (t.fila(id)->'destination' = 'null'::jsonb) = (modo = 'agreed'), 'la lista manda la forma de pedir: ' || modo) from t.m;
select t.ok((public.admin_service_can_v1(t.fila(id), '00000000-0000-0000-0000-0000000000a1') ? 'assign') = (modo <> 'agreed'),
  'ofrecer asignar: ' || modo) from t.m;
select t.falla(format('select t.accion(%L, ''assign'', %L)', id, :conductor), 'ya no está disponible', 'sin destino no se asigna')
  from t.m where modo = 'agreed';
select t.falla(format('select t.accion(%L, ''assign'', %L, 4000)', id, :conductor), 'solo se escribe', 'tarifa en un viaje normal')
  from t.m where modo = 'normal';
select t.falla(format('select t.accion(%L, ''cancel'', null, 4000)', id), 'solo se escribe', 'tarifa en otra acción')
  from t.m where modo = 'driver_offer';
select t.falla(format('select t.accion(%L, ''assign'', %L)', id, :conductor), 'todavía no tiene precio', 'sin tarifa no se asigna')
  from t.m where modo = 'driver_offer';
select t.falla(format('select t.accion(%L, ''assign'', %L, 0)', id, :conductor), 'mayor que cero', 'tarifa cero')
  from t.m where modo = 'driver_offer';
select t.accion(id, 'assign', :conductor, 4000)->>'ok' from t.m where modo = 'driver_offer';
select t.ok((t.sol(id)).proposed_fare = 4000 and (t.viaje(id)).final_fare = 4000, 'asignado con la tarifa')
  from t.m where modo = 'driver_offer';
select t.ok(exists (select 1 from public.registro_admin where accion = 'service_assign' and (detalle->>'fare')::numeric = 4000
  and detalle->>'text' like 'Asignó a mano a %'), 'queda en el historial');
select t.ok(exists (select 1 from public.registro_admin where accion = 'manual_assign'), 'historial de siempre');
-- La llamada de hoy, sin tarifa y por posición.
update public.trips set status = 'completed' where status not in ('completed', 'cancelled');
update public.driver_profiles set online_status = 'online';
select public.admin_service_action_v1('preview', id, 'assign', :conductor, null, false, null)->>'ok' from t.m where modo = 'normal';
select t.ok((t.viaje(id)).final_fare = 3000, 'asignar normal como antes') from t.m where modo = 'normal';
select t.ok(count(*) = 1
  and bool_and(has_function_privilege('authenticated', oid, 'execute') and has_function_privilege('service_role', oid, 'execute')
    and not has_function_privilege('anon', oid, 'execute') and prosecdef), 'una sola firma y los mismos permisos')
  from pg_proc where proname = 'admin_service_action_v1';

-- Solicitudes sin conductor y tablero.
delete from public.trips;
select t.ok(bool_and(e ? 'pricing_mode' and e ? 'destination_address') and bool_or(e->>'pricing_mode' = 'agreed'),
  'sin conductor: forma de pedir y destino')
  from jsonb_array_elements(public.admin_dispatch_unserved_v1('preview', null)->'rows') e;
select t.ok(j->>'pricing_mode' = modo and (j->'destination_address' = 'null'::jsonb) = (modo = 'agreed'),
  'detalle de la solicitud: ' || modo)
  from t.m, lateral (select public.admin_dispatch_request_drivers_v1('preview', id)->'request' j) x where modo <> 'normal';
do $$
declare v uuid; j jsonb;
begin
  v := t.asignado('agreed');
  j := public.admin_dashboard_state_v2('preview')->'activity';
  perform t.ok(j @> jsonb_build_array(jsonb_build_object('subtitle', 'Recogida inventada → Sin destino')), 'tablero: sin destino');
  v := t.asignado('normal');
  j := public.admin_dashboard_state_v2('preview')->'activity';
  perform t.ok(j @> jsonb_build_array(jsonb_build_object('subtitle', 'Recogida inventada → Destino inventado')), 'tablero: con destino');
end $$;
