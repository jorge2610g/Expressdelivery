create trigger guarda before insert on public.driver_offers for each row execute function public.enforce_driver_subscription_offer();
create trigger pedido after update of status, queued_driver_id, reserved_driver_id on public.ride_requests for each row execute function public.driver_commission_on_request_v1();
create trigger viaje after insert or update of driver_id, status on public.trips for each row execute function public.driver_commission_on_trip_v1();
create trigger cobro after insert or update of status on public.payment_transactions for each row execute function public.settle_trip_commission_for_payment();

create function t.ok(b boolean, que text) returns void language plpgsql as $$
begin if b is distinct from true then raise exception 'FALLA: %', que; end if; raise notice 'bien: %', que; end $$;
create function t.pedido(z uuid, modo text, precio numeric, servicio text default 'taxi') returns public.ride_requests language sql as $$
  insert into public.ride_requests(passenger_id, zone_id, pricing_mode, proposed_fare, service_mode)
  values ('00000000-0000-0000-0000-0000000000aa', z, modo, precio, servicio) returning * $$;
create function t.puede(d uuid, r public.ride_requests) returns boolean language sql as $$ select public.driver_ride_block_v1(d, r) is null $$;
-- El pasajero elige la oferta, el viaje termina y se paga.
create function t.elegir(r uuid, d uuid, precio numeric) returns uuid language plpgsql as $$
declare v uuid;
begin
  perform set_config('t.uid', '00000000-0000-0000-0000-0000000000aa', false);
  update public.driver_offers set status = 'selected' where ride_request_id = r and driver_id = d;
  update public.ride_requests set status = 'driver_selected' where id = r;
  insert into public.trips(ride_request_id, driver_id, status, final_fare) values (r, d, 'driver_arriving', precio) returning id into v;
  return v;
end $$;
create function t.pagar(v uuid) returns void language plpgsql as $$
begin
  update public.trips set status = 'completed' where id = v;
  insert into public.payment_transactions(trip_id, payee_id, status, amount)
  select v, driver_id, 'paid', final_fare from public.trips where id = v;
end $$;

do $$
declare
  on_ uuid := '10000000-0000-0000-0000-000000000001'; off_ uuid := '10000000-0000-0000-0000-000000000002';
  sin uuid := '20000000-0000-0000-0000-000000000001'; con uuid := '20000000-0000-0000-0000-000000000002';
  solo uuid := '20000000-0000-0000-0000-000000000003'; debe uuid := '20000000-0000-0000-0000-000000000004';
  r public.ride_requests; r2 public.ride_requests; v uuid; fallo boolean;
begin
  insert into public.service_zones values (on_, 'BOB', 'BO'), (off_, 'BOB', 'BO');
  insert into t.zonas_encendidas values (on_);
  insert into public.fare_rules values (true, 'production', 'zone_service', on_, 'fixed', 'mototaxi', 5);
  insert into t.planes values (con), (solo);
  insert into public.driver_work_modes values (solo, false, true);

  -- Quién recibe qué
  r := t.pedido(on_, 'offer', 7);
  perform t.ok(t.puede(sin, r), 'sin plan recibe ofertado');
  perform t.ok(t.puede(sin, t.pedido(on_, 'driver_offer', null)), 'sin plan recibe «el conductor pone el precio»');
  perform t.ok(t.puede(sin, t.pedido(on_, 'fixed', 7)), 'sin plan recibe precio fijo');
  perform t.ok(t.puede(sin, t.pedido(on_, 'agreed', null)), 'sin plan recibe «sin destino»');
  perform t.ok(not t.puede(sin, t.pedido(off_, 'agreed', null)), 'zona apagada: «sin destino» necesita plan');
  perform t.ok(not t.puede(sin, t.pedido(on_, 'offer', 7, 'parcel')), 'sin plan no recibe envíos');
  perform t.ok(not t.puede(sin, t.pedido(off_, 'offer', 7)), 'zona apagada: sin plan no recibe nada');
  perform t.ok(t.puede(con, r), 'con plan recibe ofertado');
  perform t.ok(not t.puede(solo, r), 'con plan y ofertado apagado no lo recibe');
  perform t.ok((select offered and fixed and not has_plan from public.driver_work_choice_v1(sin)), 'sin plan salen los dos');

  -- Comisión sobre el precio acordado, no sobre el pedido
  insert into public.driver_offers(ride_request_id, driver_id, proposed_fare) values (r.id, sin, 9);
  v := t.elegir(r.id, sin, 9);
  perform t.ok((select amount = 0.90 and status = 'reserved' from public.driver_trip_commissions where ride_request_id = r.id), 'reserva 10 % de 9');
  perform t.pagar(v);
  perform t.ok((select sum(amount) = -0.90 and count(*) = 1 from public.wallet_transactions where user_id = sin), 'cobra 0,90 una vez');
  perform t.ok((select commission_amount = 0.90 and driver_net_amount = 8.10 from public.payment_transactions where trip_id = v), 'el pago dice la comisión');
  update public.payment_transactions set status = 'paid' where trip_id = v;
  perform t.ok((select count(*) = 1 from public.wallet_transactions where user_id = sin), 'repetir el pago no cobra de nuevo');

  -- Cancelado: no se cobra
  r := t.pedido(on_, 'offer', 7);
  insert into public.driver_offers(ride_request_id, driver_id, proposed_fare) values (r.id, sin, 7);
  v := t.elegir(r.id, sin, 7);
  update public.trips set status = 'cancelled' where id = v;
  perform t.ok((select status = 'cancelled' from public.driver_trip_commissions where ride_request_id = r.id), 'cancelar suelta la reserva');
  perform t.ok((select count(*) = 1 from public.wallet_transactions where user_id = sin), 'cancelar no cobra');

  -- Sin destino: no hay precio, no hay comisión y el viaje no falla
  r := t.pedido(on_, 'agreed', null);
  v := t.elegir(r.id, sin, null); perform t.pagar(v);
  perform t.ok(not exists (select 1 from public.driver_trip_commissions where ride_request_id = r.id), '«sin destino» no cobra comisión');

  -- Con plan no paga
  r := t.pedido(on_, 'offer', 7);
  insert into public.driver_offers(ride_request_id, driver_id, proposed_fare) values (r.id, con, 7);
  v := t.elegir(r.id, con, 7); perform t.pagar(v);
  perform t.ok(not exists (select 1 from public.driver_trip_commissions where ride_request_id = r.id), 'con plan no hay comisión');

  -- Zona apagada, con plan: igual que hoy
  r := t.pedido(off_, 'offer', 7);
  insert into public.driver_offers(ride_request_id, driver_id, proposed_fare) values (r.id, con, 7);
  v := t.elegir(r.id, con, 7); perform t.pagar(v);
  perform t.ok(not exists (select 1 from public.driver_trip_commissions where ride_request_id = r.id), 'zona apagada no cobra');

  -- Límite de deuda Bs 5
  insert into public.wallet_transactions(user_id, amount, country_code, channel) values (debe, -4.5, 'BO', 'production');
  r := t.pedido(on_, 'offer', 5); r2 := t.pedido(on_, 'offer', 5);
  perform t.ok(t.puede(debe, r), 'debe 4,50 y la comisión es 0,50: cabe justo');
  begin
    insert into public.driver_offers(ride_request_id, driver_id, proposed_fare) values (r.id, debe, 8); fallo := false;
  exception when others then fallo := sqlerrm like 'Llegaste al límite%'; end;
  perform t.ok(fallo, 'ofertar 8 pasa el límite: se mide con su precio');
  insert into public.driver_offers(ride_request_id, driver_id, proposed_fare) values (r.id, debe, 5), (r2.id, debe, 5);
  v := t.elegir(r.id, debe, 5); perform t.pagar(v);
  perform t.ok(not t.puede(debe, t.pedido(on_, 'offer', 5)), 'en el límite no recibe ofertados nuevos');
  perform t.ok(not t.puede(debe, t.pedido(on_, 'fixed', 5)), 'en el límite tampoco precio fijo');
  perform t.ok(not t.puede(debe, t.pedido(on_, 'agreed', null)), 'en el límite tampoco «sin destino»');
  v := t.elegir(r2.id, debe, 5);
  perform t.ok((select amount = 0.50 from public.driver_trip_commissions where ride_request_id = r2.id),
    'una oferta ya enviada se puede elegir y cobra');
end $$;

-- Textos de los avisos
select t.ok(pg_get_functiondef('public.expire_driver_subscriptions_offline_v1()'::regprocedure) like '%Viajes en pausa%Sigues recibiendo viajes, ahora con%trabajar sin comisión.%', 'avisos actualizados');
select t.ok(not has_function_privilege('authenticated', 'public.driver_ride_pays_commission_v1(public.ride_requests)', 'execute'), 'la función nueva no es pública');
