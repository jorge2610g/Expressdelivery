-- Personas: pasajero ...aa, conductor ...c1, administrador ...ad. Zona ...01. Recogida en 0,0.
insert into public.service_zones values ('00000000-0000-0000-0000-000000000001', 'Ciudad de prueba', 'BO');
insert into public.users(id, full_name, phone) values
  ('00000000-0000-0000-0000-0000000000aa', 'María', '70000000'),
  ('00000000-0000-0000-0000-0000000000c1', 'Carlos', '70000001'),
  ('00000000-0000-0000-0000-0000000000ad', 'Admin', null);
insert into public.account_runtime_bindings values ('00000000-0000-0000-0000-0000000000aa', 'preview');
insert into public.driver_profiles values ('00000000-0000-0000-0000-0000000000c1', null, 0.0306, 0, now()); -- ~3,4 km

create function t.como(p text) returns void language sql as $$
  select set_config('test.uid', coalesce('00000000-0000-0000-0000-0000000000' || p, ''), false) $$;
create function t.mover(p_lat numeric, p_hace interval default '0') returns void language sql as $$
  update public.driver_profiles set latitude = p_lat, location_updated_at = now() - p_hace $$;
-- Solicitud + oferta + aceptación (ack) + viaje. Devuelve el viaje.
create function t.viaje(p_ack boolean default true) returns uuid language plpgsql as $$
declare v_r uuid; v_o uuid; v_t uuid;
begin
  perform t.mover(0.0306);
  perform t.como('aa');
  insert into public.ride_requests(passenger_id, zone_id, pickup_latitude, pickup_longitude)
  values (auth.uid(), '00000000-0000-0000-0000-000000000001', 0, 0) returning id into v_r;
  insert into public.driver_offers(ride_request_id, driver_id, eta_minutes)
  values (v_r, '00000000-0000-0000-0000-0000000000c1', 2) returning id into v_o;
  if p_ack then perform public.far_driver_offer_ack_v1(v_o); end if;
  update public.ride_requests set status = 'driver_selected' where id = v_r;
  insert into public.trips(ride_request_id, passenger_id, driver_id)
  values (v_r, auth.uid(), '00000000-0000-0000-0000-0000000000c1') returning id into v_t;
  return v_t;
end $$;
-- Hace como si hubieran pasado p minutos desde la aceptación.
create function t.pasan(p_trip uuid, p int) returns void language sql as $$
  update public.passenger_wait_acks a set created_at = a.created_at - make_interval(mins => p)
    from public.trips x where x.id = p_trip and a.ride_request_id = x.ride_request_id;
  update public.trips set created_at = created_at - make_interval(mins => p) where id = p_trip $$;
create function t.cancela(p_trip uuid, p_quien text default 'aa') returns void language plpgsql as $$
begin
  perform t.como(p_quien);
  update public.trips set status = 'cancelled', cancellation_reason = 'demora' where id = p_trip;
end $$;
create function t.n() returns bigint language sql as $$ select count(*) from public.passenger_wait_suspensions $$;
create function t.pide() returns text language plpgsql as $$
begin
  perform t.como('aa');
  insert into public.ride_requests(passenger_id, status) values (auth.uid(), 'searching');
  delete from public.ride_requests where zone_id is null;
  return 'pide';
exception when others then return sqlerrm;
end $$;

select t.ok('far_driver_warning_enabled' = any(public.feature_switch_scoped_keys_v1())
  and 'socure_docv_enabled' = any(public.feature_switch_scoped_keys_v1()), 'la clave se suma sin perder otras');
select t.ok(public.far_driver_eta_minutes_v1(3.4) = 10 and public.far_driver_eta_minutes_v1(3.35) = 10, 'fórmula de minutos');

-- Menos de 3 km: no guarda.
do $$ declare v_o uuid; v_r uuid; x jsonb; begin
  perform t.como('aa'); perform t.mover(0.02);
  insert into public.ride_requests(passenger_id, zone_id, pickup_latitude, pickup_longitude)
  values (auth.uid(), '00000000-0000-0000-0000-000000000001', 0, 0) returning id into v_r;
  insert into public.driver_offers(ride_request_id, driver_id) values (v_r, '00000000-0000-0000-0000-0000000000c1') returning id into v_o;
  x := public.far_driver_offer_ack_v1(v_o);
  perform t.ok(x->>'far' = 'false' and (select count(*) from public.passenger_wait_acks) = 0, 'cerca: sin aceptación');
  update public.driver_offers set expires_at = now() - interval '1 second' where id = v_o;
  begin perform public.far_driver_offer_ack_v1(v_o); raise exception 'aceptó vencida';
  exception when others then perform t.ok(sqlerrm like '%disponible%', 'oferta vencida: error'); end;
  perform t.como('c1');
  begin perform public.far_driver_offer_ack_v1(v_o); raise exception 'aceptó ajena';
  exception when others then perform t.ok(sqlerrm = 'No autorizado', 'solicitud de otro: error'); end;
end $$;

-- Casos que no suspenden.
do $$ declare v uuid; x jsonb; begin
  v := t.viaje();
  perform t.ok((select count(*) = 1 and min(distance_km) > 3 from public.passenger_wait_acks), 'lejos: guarda la aceptación');
  perform t.como('aa'); x := public.far_driver_cancel_notice_v1(v);
  perform t.ok(x->>'suspends' = 'true' and x->>'driver_name' = 'Carlos' and x->>'eta_minutes' = '10' and x->>'one_day' = 'true', 'aviso antes de cancelar');
  perform t.cancela(v, 'ad'); perform t.ok(t.n() = 0, 'cancela soporte: no suspende');
  v := t.viaje(); perform t.cancela(v, 'c1'); perform t.ok(t.n() = 0, 'cancela el conductor: no suspende');
  v := t.viaje(); perform t.cancela(v, null); perform t.ok(t.n() = 0, 'tarea automática: no suspende');
  v := t.viaje(false); perform t.cancela(v); perform t.ok(t.n() = 0, 'sin aceptación: no suspende');
  v := t.viaje(); update public.trips set status = 'driver_waiting' where id = v;
  perform t.cancela(v); perform t.ok(t.n() = 0, 'conductor ya llegó: no suspende');
  v := t.viaje(); perform t.pasan(v, 15); perform t.mover(0.005); perform t.cancela(v);
  perform t.ok(t.n() = 0, 'pasó el tiempo avisado: no suspende');
  v := t.viaje(); perform t.pasan(v, 5); perform t.cancela(v); perform t.ok(t.n() = 0, 'no avanzó: no suspende');
  v := t.viaje(); perform t.pasan(v, 5); perform t.mover(0.01, '10 minutes'); perform t.cancela(v);
  perform t.ok(t.n() = 0, 'ubicación vieja: no suspende');
  v := t.viaje(); update public.feature_switch_scopes set enabled = false where environment = 'preview';
  perform t.cancela(v); perform t.ok(t.n() = 0, 'interruptor apagado: no suspende');
  update public.feature_switch_scopes set enabled = true where environment = 'preview';
end $$;

-- Suspende, bloquea, se levanta.
do $$ declare v uuid; x jsonb; v_id uuid; begin
  v := t.viaje(); perform t.pasan(v, 5); perform t.mover(0.015); perform t.cancela(v);
  perform t.ok(t.n() = 1 and (select occurrence = 1 and not requires_admin
      and suspended_until between now() + interval '23 hours' and now() + interval '25 hours'
      from public.passenger_wait_suspensions), 'avanzaba: suspende 1 día');
  perform t.ok(t.pide() like '%suspendida por 1 día%', 'no puede pedir');
  begin insert into public.marketplace_orders(customer_id) values ('00000000-0000-0000-0000-0000000000aa');
    raise exception 'pidió';
  exception when others then perform t.ok(sqlerrm like '%suspendida%', 'tampoco pide en el Market'); end;
  perform t.como('aa'); x := public.my_wait_suspension_v1();
  perform t.ok(x->>'suspended' = 'true' and x->>'requires_admin' = 'false' and x->>'until' is not null, 'consulta del pasajero');
  update public.feature_switch_scopes set enabled = false where environment = 'preview';
  perform t.ok(t.pide() = 'pide' and public.my_wait_suspension_v1()->>'suspended' = 'false', 'apagado: sin efecto');
  update public.feature_switch_scopes set enabled = true where environment = 'preview';
  update public.passenger_wait_suspensions set suspended_until = now() - interval '1 second';
  perform t.ok(t.pide() = 'pide', 'vencida: puede pedir');

  v := t.viaje(); perform t.cancela(v);
  perform t.ok((select count(*) = 2 and max(occurrence) = 2 from public.passenger_wait_suspensions), 'segunda vez');
  update public.passenger_wait_suspensions set suspended_until = now() - interval '1 second';
  v := t.viaje(); perform t.cancela(v);
  perform t.ok((select requires_admin and suspended_until is null from public.passenger_wait_suspensions where occurrence = 3), 'tercera: administrador');
  perform t.ok(t.pide() like '%administrador%', 'tercera: bloquea');

  perform t.como('aa');
  begin perform public.admin_wait_suspensions_v1('preview'); raise exception 'vio';
  exception when others then perform t.ok(sqlerrm = 'No autorizado', 'el pasajero no ve el panel'); end;
  perform t.como('ad'); x := public.admin_wait_suspensions_v1('preview');
  perform t.ok(jsonb_array_length(x) = 3 and x->0->>'active' = 'true' and x->0->>'passenger_name' = 'María'
    and x->0->>'driver_name' = 'Carlos' and x->0->>'zone_name' = 'Ciudad de prueba'
    and x->0->>'cancel_reason' = 'demora', 'lista del panel: activas primero');
  v_id := (x->0->>'id')::uuid;
  perform public.admin_lift_wait_suspension_v1(v_id, 'revisado', 'preview');
  x := public.admin_wait_suspensions_v1('preview');
  perform t.ok(x->0->>'active' = 'false' or x->0->>'active' is null, 'levantada');
  perform t.ok((select lifted_by = '00000000-0000-0000-0000-0000000000ad' and lift_note = 'revisado'
    from public.passenger_wait_suspensions where id = v_id), 'guarda quién y cuándo');
  perform t.ok(t.pide() = 'pide', 'levantada: puede pedir');
  v := t.viaje(); perform t.cancela(v);
  perform t.ok((select occurrence = 1 from public.passenger_wait_suspensions order by ctid desc limit 1), 'tras levantar, vuelve a contar desde 1');
end $$;
