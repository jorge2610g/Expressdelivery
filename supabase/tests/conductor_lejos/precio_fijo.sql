-- Precio fijo lejano: la sanción es del conductor. Sigue después de prueba.sql.
delete from public.passenger_wait_suspensions;
insert into public.account_runtime_bindings values ('00000000-0000-0000-0000-0000000000c1', 'preview') on conflict do nothing;
create function t.fijo(p_ack boolean default true, p_lat numeric default 0.0306) returns uuid language plpgsql as $$
declare v_r uuid; v_t uuid;
begin
  update public.passenger_wait_suspensions set suspended_until = now() - interval '1 second' where suspended_until is not null;
  perform t.como('c1');
  update public.driver_profiles set online_status = 'offline';
  update public.driver_profiles set online_status = 'online';
  perform t.mover(p_lat);
  insert into public.ride_requests(passenger_id, zone_id, pickup_latitude, pickup_longitude, dispatch_style, pricing_mode)
  values ('00000000-0000-0000-0000-0000000000aa', '00000000-0000-0000-0000-000000000001', 0, 0, 'sequential', 'fixed') returning id into v_r;
  if p_ack then perform public.far_pickup_ack_v1(v_r); end if;
  update public.ride_requests set status = 'driver_selected' where id = v_r;
  insert into public.trips(ride_request_id, passenger_id, driver_id, status)
  values (v_r, '00000000-0000-0000-0000-0000000000aa', auth.uid(), 'driver_arriving') returning id into v_t;
  update public.driver_profiles set online_status = 'busy';
  return v_t;
end $$;
-- Lo mismo que hace cancel_trip: cancela y lo devuelve a en línea.
create function t.suelta(p_trip uuid, p_quien text default 'c1') returns text language plpgsql as $$
begin
  perform t.cancela(p_trip, p_quien);
  update public.driver_profiles set online_status = 'online';
  return (select online_status from public.driver_profiles);
end $$;
create function t.conecta() returns text language plpgsql as $$
begin
  perform t.como('c1');
  update public.driver_profiles set online_status = 'offline';
  update public.driver_profiles set online_status = 'online';
  return 'conecta';
exception when others then return sqlerrm;
end $$;
do $$
declare v uuid; x jsonb; v_id uuid;
begin
  v := t.fijo(false);
  perform t.ok(public.far_pickup_cancel_notice_v1(v)->>'suspends' = 'false' and t.suelta(v) = 'online' and t.n() = 0, 'sin aviso aceptado: sin sanción');
  v := t.fijo(true, 0.02);
  perform t.ok(t.suelta(v) = 'online' and t.n() = 0, 'a menos de 3 km: sin sanción');
  v := t.fijo();
  perform t.ok(t.suelta(v, 'aa') = 'online' and t.n() = 0, 'cancela el pasajero: nadie queda sancionado');
  -- El pasajero cancela por la espera: queda inactivo el conductor.
  v := t.fijo(); perform t.como('aa');
  update public.trips set status = 'cancelled', cancellation_reason = 'El tiempo de espera es muy largo' where id = v;
  update public.driver_profiles set online_status = 'online';
  perform t.ok((select online_status = 'offline' from public.driver_profiles) and t.n() = 1, 'el pasajero cancela por la espera: conductor fuera de línea');
  perform t.como('c1');
  perform t.ok(public.my_far_pickup_suspension_v1()->>'passenger_cancelled' = 'true', 'sabe que canceló el pasajero');
  perform t.ok(t.conecta() like 'Estás inactivo%' and t.pide() = 'pide', 'solo queda inactivo el conductor');
  delete from public.passenger_wait_suspensions;
  v := t.fijo(false); perform t.como('aa');
  update public.trips set status = 'cancelled', cancellation_reason = 'El tiempo de espera es muy largo' where id = v;
  perform t.ok(t.n() = 0, 'por la espera pero sin aviso aceptado: sin sanción');
  v := t.fijo(); update public.trips set status = 'driver_waiting' where id = v;
  perform t.ok(t.suelta(v) = 'online' and t.n() = 0, 'ya llegó: sin sanción');

  v := t.fijo();
  x := public.far_pickup_cancel_notice_v1(v);
  perform t.ok(x->>'suspends' = 'true' and x->>'one_day' = 'true', 'avisa que queda inactivo');
  perform t.ok(t.suelta(v) = 'offline' and t.n() = 1, 'primera: la cancelación pasa y queda fuera de línea');
  perform t.ok(t.conecta() like 'Estás inactivo por 1 día%', 'no puede conectarse');
  x := public.my_far_pickup_suspension_v1();
  perform t.ok(x->>'suspended' = 'true' and x->>'until' is not null, 'su estado');
  perform t.ok(t.pide() = 'pide', 'el pasajero sigue pidiendo');
  perform t.como('ad'); x := public.admin_wait_suspensions_v1('preview');
  perform t.ok(x->0->>'suspended_role' = 'driver' and x->0->>'active' = 'true', 'sale en el panel como conductor');
  perform public.admin_lift_wait_suspension_v1((x->0->>'id')::uuid, null, 'preview');
  perform t.ok(t.conecta() = 'conecta', 'reactivado: se conecta');

  v := t.fijo(); perform t.suelta(v);
  perform t.ok((select max(occurrence) = 2 from public.passenger_wait_suspensions), 'reactivar 1 día no borra la cuenta: segunda');
  perform t.como('ad'); x := public.admin_wait_suspensions_v1('preview');
  perform public.admin_lift_wait_suspension_v1((x->0->>'id')::uuid, null, 'preview');
  v := t.fijo();
  perform t.ok(public.far_pickup_cancel_notice_v1(v)->>'one_day' = 'false', 'tercera: no promete 1 día');
  perform t.suelta(v);
  perform t.ok((select requires_admin and suspended_until is null from public.passenger_wait_suspensions where occurrence = 3), 'tercera: administrador');
  perform t.ok(t.conecta() like '%administrador%', 'tercera: no se conecta');
  perform t.ok(public.passenger_wait_occurrence_v1('00000000-0000-0000-0000-0000000000c1') = 1, 'cada papel cuenta aparte');
  update public.feature_switch_scopes set enabled = false where environment = 'preview';
  perform t.ok(t.conecta() = 'conecta', 'apagado: sin efecto');
  update public.feature_switch_scopes set enabled = true where environment = 'preview';
  perform t.como('ad'); x := public.admin_wait_suspensions_v1('preview');
  select id into v_id from public.passenger_wait_suspensions where requires_admin;
  perform public.admin_lift_wait_suspension_v1(v_id, null, 'preview');
  perform t.ok(t.conecta() = 'conecta' and public.wait_occurrence_v1('00000000-0000-0000-0000-0000000000c1', 'driver') = 1,
    'levantar la tercera: vuelve a cero');
end $$;
