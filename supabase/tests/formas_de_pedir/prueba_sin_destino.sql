\set pasajero '''00000000-0000-0000-0000-0000000000b1'''
\set conductor '''00000000-0000-0000-0000-0000000000c1'''
update public.driver_profiles set online_status = 'online';
update public.trips set status = 'cancelled';
select set_config('test.activos','0',false), set_config('test.uid', '', false);

create function t.sin_destino(p_canal text default 'preview', p_col text default '', p_val text default '')
returns uuid language plpgsql as $$
declare v uuid := gen_random_uuid();
begin
  execute format('insert into public.ride_requests(id,passenger_id,zone_id,channel,pricing_mode,proposed_fare,
      destination_address,destination_latitude,destination_longitude,route_distance_km,route_duration_minutes)
    values(%L,%L,%L,%L,''agreed'',null,null,null,null,null,null)', v,
    '00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', p_canal);
  return v;
end $$;
create function t.sin_destino_con(p_col text, p_val text) returns void language plpgsql as $$
declare v_row jsonb;
begin
  v_row := jsonb_build_object('id', gen_random_uuid(), 'passenger_id', '00000000-0000-0000-0000-0000000000b1',
    'zone_id', '00000000-0000-0000-0000-0000000000a1', 'channel', 'preview', 'pricing_mode', 'agreed',
    'status', 'searching', 'payment_method', 'cash', 'category', 'motorcycle', 'service_mode', 'taxi',
    'pickup_latitude', 1, 'pickup_longitude', 1, 'expires_at', now() + interval '5 minutes',
    'dispatch_style', 'bidding') || jsonb_build_object(p_col, p_val);
  insert into public.ride_requests select (jsonb_populate_record(null::public.ride_requests, v_row)).*;
end $$;

select t.falla($$select t.sin_destino('production')$$, 'no está disponible', 'sin destino apagado');
select t.falla($$select t.sin_destino_con('destination_address', 'Algún lado')$$, 'no lleva destino', 'con destino escrito');
select t.falla($$select t.sin_destino_con('proposed_fare', '2000')$$, 'lo pone el conductor', 'con precio');
select t.falla($$select t.sin_destino_con('payment_method', 'wallet')$$, 'cupón ni billetera', 'billetera');
select t.falla($$select t.sin_destino_con('scheduled_for', (now() + interval '1 day')::text)$$, 'para ahora', 'programado');
select t.falla($$select t.sin_destino_con('service_mode', 'parcel')$$, 'solo para viajes', 'envío');
select t.falla($$insert into public.ride_requests(passenger_id, proposed_fare, destination_address)
  values ('00000000-0000-0000-0000-0000000000b1', 3000, null)$$, 'destino_check', 'los demás exigen destino');
select t.falla($$insert into public.ride_requests(passenger_id, proposed_fare, destination_latitude)
  values ('00000000-0000-0000-0000-0000000000b1', 3000, null)$$, 'destino_punto_check', 'los demás exigen el punto');

select set_config('test.lluvia','300',false);
create table t.a as select t.sin_destino() id;
select t.ok(proposed_fare is null and base_fare is null and destination_address is null and dispatch_style = 'bidding'
  and coalesce(rain_surcharge,0) = 0 and pricing_mode = 'agreed', 'solicitud sin destino ni precio')
  from public.ride_requests where id = (select id from t.a);
select set_config('test.lluvia','0',false);
update public.driver_profiles set accepted_payment_methods = '{driver_qr}';
select t.ok(public.driver_accepts_ride_payment_v1(:conductor, r), 'no se filtra por forma de pago')
  from public.ride_requests r where r.id = (select id from t.a);
update public.driver_profiles set accepted_payment_methods = null;
select t.falla($$insert into public.driver_offers(ride_request_id, driver_id, proposed_fare)
  select id, '00000000-0000-0000-0000-0000000000c1', 1500 from t.a$$, 'solo se puede aceptar', 'nadie oferta');
select t.falla($$update public.ride_requests set proposed_fare = 3000 where id = (select id from t.a)$$, 'no lleva destino ni precio', 'subir oferta');
select t.falla($$update public.ride_requests set pricing_mode = 'offer' where id = (select id from t.a)$$, 'cambiar la forma', 'cambiar de modo');
select t.falla($$select public.admin_assign_ride((select id from t.a), '00000000-0000-0000-0000-0000000000c1', 2000)$$, 'solo se puede aceptar', 'asignar a mano');

-- Plan vigente, igual que para un viaje ofertado.
select set_config('test.uid', :conductor, false), set_config('test.plan','no',false);
select t.falla($$select public.driver_accept_agreed_ride_v1((select id from t.a), 'preview')$$, 'suscripción no está activa', 'sin plan');
select set_config('test.modos','no',false);
select t.falla($$select public.driver_accept_agreed_ride_v1((select id from t.a), 'preview')$$, 'suscripción no está activa', 'sin plan y sin modos');
select set_config('test.plan','si',false), set_config('test.modos','si',false);
select t.falla($$select public.driver_accept_agreed_ride_v1((select id from t.a), 'production')$$, 'entorno', 'otro entorno');

select t.ok(public.driver_accept_agreed_ride_v1((select id from t.a), 'preview') is not null, 'aceptado');
select t.ok(x.status = 'driver_arriving' and x.final_fare is null and x.boarding_pin is null
  and r.status = 'driver_selected' and r.proposed_fare is null, 'asignado sin precio ni PIN')
  from public.trips x join public.ride_requests r on r.id = x.ride_request_id where r.id = (select id from t.a);
select t.ok(count(*) = 0, 'sin ofertas') from public.driver_offers where ride_request_id = (select id from t.a);
select t.falla($$select public.driver_accept_agreed_ride_v1((select id from t.a), 'preview')$$, 'no disponible', 'ya tomado');

-- Seguimiento sin destino, monto ni forma de pago.
create function t.viaje() returns uuid language sql as $$ select id from public.trips where ride_request_id = (select id from t.a) $$;
create function t.track() returns jsonb language sql volatile as $$ select public.trip_tracking_payload(t.viaje()) $$;
select t.ok(t.track()->>'fare_label' = '' and t.track()->>'destination' = '', 'aviso sin monto ni destino');

select t.falla($$select public.advance_trip(t.viaje(), 'completed')$$, 'inválida', 'no se finaliza antes de llegar');
select public.advance_trip(t.viaje(), 'driver_waiting');
select set_config('test.uid', :pasajero, false);
select t.ok(public.acknowledge_driver_waiting(t.viaje()), '«Ya voy»');
select t.ok(status = 'in_progress', 'en viaje sin PIN') from public.trips where id = t.viaje();
select t.ok(t.track()->>'text' = 'Ya están conectados. Acuerden el destino y el precio.'
  and t.track()->>'subtext' = '', 'aviso en viaje');
select set_config('test.uid', :conductor, false), set_config('test.revisado','no',false);
select public.advance_trip(t.viaje(), 'completed');
select t.ok(x.status = 'completed' and x.payment_status = 'pending' and x.final_fare is null, 'finalizado sin cobro')
  from public.trips x where id = t.viaje();
select t.ok(count(*) = 0, 'sin pagos') from public.payment_transactions;
select t.ok(current_setting('test.revisado') = 'no', 'sin revisión de recorrido');
select t.ok(online_status = 'online' and completed_trips = 1, 'conductor libre') from public.driver_profiles where id = :conductor;
select t.ok(t.track()->>'title' = 'Viaje finalizado', 'aviso final');
select t.ok(not public.driver_ride_counts_v1(r), 'no cuenta para metas') from public.ride_requests r where id = (select id from t.a);
select set_config('test.modos','no',false);
select t.ok(not public.driver_ride_counts_v1(r), 'tampoco con los modos apagados') from public.ride_requests r where id = (select id from t.a);
select set_config('test.modos','si',false);

-- Finalizar directo al recoger (sin «Ya voy»).
create table t.b as select t.sin_destino() id;
select public.driver_accept_agreed_ride_v1((select id from t.b), 'preview');
select public.advance_trip(id, 'driver_waiting') from public.trips where ride_request_id = (select id from t.b);
select public.advance_trip(id, 'completed') from public.trips where ride_request_id = (select id from t.b);
select t.ok(status = 'completed', 'finalizar al recoger') from public.trips where ride_request_id = (select id from t.b);

-- Ofertado normal: sigue exigiendo el PIN y registra el pago.
create table t.o as select t.pedir(null, 3000) id;
with o as (insert into public.driver_offers(ride_request_id, driver_id, proposed_fare)
  select id, :conductor, 3000 from t.o returning id)
select set_config('test.uid', :pasajero, false), public.select_ride_offer(o.id) from o;
select set_config('test.uid', :conductor, false);
select public.advance_trip(id, 'driver_waiting') from public.trips where ride_request_id = (select id from t.o);
select t.falla($$select public.advance_trip(id, 'completed') from public.trips where ride_request_id = (select id from t.o)$$,
  'inválida', 'ofertado no finaliza al recoger');

-- Para la prueba de dos conductores a la vez (correr.sh).
update public.driver_profiles set online_status = 'online';
update public.trips set status = 'cancelled';
insert into public.users(id, full_name) values ('00000000-0000-0000-0000-0000000000c2','Otro Conductor');
insert into public.driver_profiles(id, online_status) values ('00000000-0000-0000-0000-0000000000c2','online');
create table t.dos as select t.sin_destino() id;
