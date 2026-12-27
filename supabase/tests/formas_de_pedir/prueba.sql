create schema t;
create function t.ok(p boolean, p_msg text) returns void language plpgsql as $$
begin if p is not true then raise exception 'FALLA: %', p_msg; end if; raise notice 'ok: %', p_msg; end $$;
create function t.falla(p_sql text, p_parte text, p_msg text) returns void language plpgsql as $$
begin
  begin execute p_sql;
  exception when others then
    perform t.ok(position(p_parte in sqlerrm) > 0, p_msg || ' (' || sqlerrm || ')'); return;
  end;
  raise exception 'FALLA (no dio error): %', p_msg;
end $$;

insert into public.service_zones values ('00000000-0000-0000-0000-0000000000a1','CL','CLP');
insert into public.users(id, full_name) values
  ('00000000-0000-0000-0000-0000000000b1','Pasajero Inventado'),
  ('00000000-0000-0000-0000-0000000000c1','Conductor Inventado');
insert into public.driver_profiles(id, online_status) values ('00000000-0000-0000-0000-0000000000c1','online');
insert into public.zone_service_catalog values ('00000000-0000-0000-0000-0000000000a1','motorcycle','both');

create function t.pedir(p_modo text, p_fare numeric, p_canal text default 'preview', p_extra text default '')
returns uuid language plpgsql as $$
declare v uuid := gen_random_uuid();
begin
  execute format('insert into public.ride_requests(id,passenger_id,zone_id,channel,pricing_mode,proposed_fare%s)
    values(%L,%L,%L,%L,%L,%L%s)',
    case when p_extra = '' then '' else ',' || split_part(p_extra,'=',1) end,
    v, '00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', p_canal, p_modo, p_fare,
    case when p_extra = '' then '' else ',' || split_part(p_extra,'=',2) end);
  return v;
end $$;

create function t.precio(p uuid) returns numeric language sql volatile
as $$ select proposed_fare from public.ride_requests where id = p $$;

select t.ok(enabled = (environment = 'preview'), 'interruptor ' || environment)
  from public.feature_switch_scopes where switch_key = 'ride_request_modes_enabled';

-- Apagado (Producción): todo como antes.
select t.falla($$select t.pedir('driver_offer', null, 'production')$$, 'no está disponible', 'sin precio apagado');
select t.falla($$select t.pedir(null, 1000, 'production')$$, 'mínima recomendada', 'menos de lo sugerido apagado');
select t.ok(t.precio(t.pedir(null, 3000, 'production')) = 3000, 'ofertado normal apagado');

-- Menos de lo sugerido.
select t.ok(t.precio(t.pedir(null, 1000)) = 1000, 'ofrece menos');
select t.ok(t.precio(t.pedir(null, 100)) = 100, 'un paso');
-- El conductor responde con más (bajo o sobre lo sugerido) y el pasajero lo acepta.
select set_config('test.uid','00000000-0000-0000-0000-0000000000b1',false);
create table t.baja as select t.pedir(null, 1000) id, 1500::numeric oferta
  union all select t.pedir(null, 1000), 9000;
do $$
declare r record; v_offer uuid;
begin
  for r in select * from t.baja loop
    insert into public.driver_offers(ride_request_id, driver_id, proposed_fare)
      values (r.id, '00000000-0000-0000-0000-0000000000c1', r.oferta) returning id into v_offer;
    perform public.select_ride_offer(v_offer);
    update public.driver_profiles set online_status = 'online';
    perform t.ok((select final_fare from public.trips where ride_request_id = r.id) = r.oferta,
      'contraoferta de ' || r.oferta || ' sobre 1000');
  end loop;
end $$;
delete from public.trips where ride_request_id in (select id from t.baja);
delete from public.driver_offers where ride_request_id in (select id from t.baja);
delete from public.ride_requests where id in (select id from t.baja);
update public.driver_profiles set online_status = 'online';
select t.falla($$select t.pedir(null, 99)$$, 'mínima recomendada', 'menos de un paso');
select t.falla($$select t.pedir(null, null)$$, 'mínima recomendada', 'ofertado sin precio');

-- Sin precio.
select set_config('test.lluvia','300',false);
create table t.v as select t.pedir('driver_offer', null) id;
select t.ok(proposed_fare is null and pricing_mode = 'driver_offer' and dispatch_style = 'bidding'
  and fare_rounding_increment = 1 and coalesce(rain_surcharge,0) = 0, 'solicitud sin precio, sin lluvia')
  from public.ride_requests where id = (select id from t.v);
select set_config('test.lluvia','0',false);
select t.falla($$select t.pedir('driver_offer', 2500)$$, 'lo pone el conductor', 'precio inventado');
select t.falla($$select t.pedir('driver_offer', null, 'preview', 'payment_method=''wallet''')$$, 'cupón ni billetera', 'billetera');
select t.falla($$select t.pedir('driver_offer', null, 'preview', 'wallet_apply_requested=true')$$, 'cupón ni billetera', 'mixto');
select t.falla($$select t.pedir('driver_offer', null, 'preview', 'benefit_coupon_code=''X''')$$, 'cupón ni billetera', 'cupón');
select t.falla($$select t.pedir('driver_offer', null, 'preview', 'service_mode=''parcel''')$$, 'viajes con destino', 'envío');
select t.falla($$select t.pedir('driver_offer', null, 'preview', 'destination_latitude=null')$$, 'viajes con destino', 'sin destino (fase B)');
update public.zone_service_catalog set price_mode = 'fixed';
select t.falla($$select t.pedir('driver_offer', null)$$, 'solo con precio fijo', 'servicio solo fijo');
update public.zone_service_catalog set price_mode = 'both';
update public.app_settings set extra_moto_trips_enabled = true;
insert into public.feature_switch_scopes values ('extra_moto_trips_enabled','preview',null,null,true);
select set_config('test.activos','1',false);
select t.falla($$select t.pedir('driver_offer', null)$$, 'otro viaje activo', 'viaje adicional');
select set_config('test.activos','0',false);
update public.app_settings set extra_moto_trips_enabled = false;

-- Nadie le pone precio antes de aceptar (subir oferta, cambio directo).
select t.falla($$update public.ride_requests set proposed_fare = 3000 where id = (select id from t.v)$$, 'lo pone el conductor', 'subir oferta');
select t.falla($$update public.ride_requests set pricing_mode = 'offer', proposed_fare = 3000 where id = (select id from t.v)$$, 'cambiar la forma', 'cambiar de modo');
select t.falla($$update public.ride_requests set status = 'driver_selected' where id = (select id from t.v)$$, 'todavía no tiene precio', 'aceptar sin precio');

-- Asignación a mano sin tarifa.
select t.falla($$select public.admin_assign_ride((select id from t.v), '00000000-0000-0000-0000-0000000000c1')$$, 'todavía no tiene precio', 'asignar sin precio');

-- El pasajero acepta una oferta: queda el monto del conductor.
select set_config('test.uid','00000000-0000-0000-0000-0000000000b1',false);
with o as (insert into public.driver_offers(ride_request_id, driver_id, proposed_fare)
  select id, '00000000-0000-0000-0000-0000000000c1', 1800 from t.v returning id)
select public.select_ride_offer(o.id) from o;
select t.ok(r.proposed_fare = 1800 and r.status = 'driver_selected' and x.final_fare = 1800 and x.boarding_pin is not null,
  'aceptada: precio y PIN') from public.ride_requests r join public.trips x on x.ride_request_id = r.id where r.id = (select id from t.v);

-- Soporte lo libera: la copia conserva el precio y la solicitud vuelve a buscar sin precio.
insert into public.ride_requests select (jsonb_populate_record(null::public.ride_requests,
  to_jsonb(q) || jsonb_build_object('id', gen_random_uuid(), 'status', 'cancelled'))).* from public.ride_requests q where q.id = (select id from t.v);
select t.ok(count(*) = 1, 'copia con precio') from public.ride_requests where status = 'cancelled' and proposed_fare = 1800;
update public.ride_requests set status = 'searching' where id = (select id from t.v);
select t.ok(proposed_fare is null and pricing_mode = 'driver_offer', 'liberada sin precio') from public.ride_requests where id = (select id from t.v);

-- Asignación a mano con tarifa escrita por el administrador.
update public.driver_profiles set online_status = 'online';
update public.trips set status = 'cancelled';
select public.admin_assign_ride((select id from t.v), '00000000-0000-0000-0000-0000000000c1', 2000);
select t.ok(proposed_fare = 2000, 'asignada con tarifa') from public.ride_requests where id = (select id from t.v);

-- Ofertado normal: aceptar no vuelve a validar el mínimo.
create table t.n as select t.pedir(null, 3000) id;
update public.driver_profiles set online_status = 'online';
with o as (insert into public.driver_offers(ride_request_id, driver_id, proposed_fare)
  select id, '00000000-0000-0000-0000-0000000000c1', 3200 from t.n returning id)
select public.select_ride_offer(o.id) from o;
select t.ok(r.proposed_fare = 3000 and x.final_fare = 3200, 'ofertado: igual que antes')
  from public.ride_requests r join public.trips x on x.ride_request_id = r.id where r.id = (select id from t.n);
