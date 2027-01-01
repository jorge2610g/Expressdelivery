create trigger revisar after insert on public.trips for each row when (new.status = 'completed') execute function public.trip_integrity_on_complete();
create function public.ok(b boolean, que text) returns void language plpgsql as $$
begin if b is distinct from true then raise exception 'FALLA: %', que; end if; raise notice 'bien: %', que; end $$;
create function public.viaje(modo text, cuando timestamptz, estado text default 'completed', marcado text default null) returns uuid language plpgsql as $$
declare r uuid; v uuid;
begin
  insert into public.ride_requests(zone_id, channel, category, pricing_mode)
  values ('10000000-0000-0000-0000-000000000001', 'production', 'motorcycle', modo) returning id into r;
  insert into public.trips(ride_request_id, driver_id, status, channel, completed_at)
  values (r, '20000000-0000-0000-0000-000000000001', estado, 'production', cuando) returning id into v;
  if marcado is not null then insert into public.trip_integrity_flags values (v, marcado); end if;
  return v;
end $$;
create function public.cuenta(c uuid) returns integer language sql as $$
  select rides from public.championship_standings_v1(c, (select ends_at from public.driver_championships where id = c)) $$;
insert into public.users values ('20000000-0000-0000-0000-000000000001', 'Conductor Prueba');
insert into public.driver_profiles values ('20000000-0000-0000-0000-000000000001', '10000000-0000-0000-0000-000000000001');
insert into public.account_runtime_bindings values ('20000000-0000-0000-0000-000000000001', 'production');
insert into public.driver_championships values
  ('30000000-0000-0000-0000-000000000012', 'production', '10000000-0000-0000-0000-000000000001', 'moto', '2026-12-01 04:00+00', '2027-01-01 04:00+00'),
  ('30000000-0000-0000-0000-000000000001', 'production', '10000000-0000-0000-0000-000000000001', 'moto', '2027-01-01 04:00+00', '2027-02-01 04:00+00');
select public.viaje('offer', '2027-01-05 15:00+00'), public.viaje('fixed', '2027-01-05 16:00+00'),
       public.viaje('driver_offer', '2027-01-05 17:00+00'), public.viaje('agreed', '2027-01-05 18:00+00');
select public.ok(public.cuenta('30000000-0000-0000-0000-000000000001') = 4, 'cuentan ofertado, fijo, precio del conductor y sin destino');
select public.viaje('agreed', '2027-01-06 15:00+00', 'cancelled'), public.viaje('agreed', '2027-01-06 16:00+00', 'completed', 'open');
select public.ok(public.cuenta('30000000-0000-0000-0000-000000000001') = 4, 'cancelados y sospechosos no cuentan');
select public.viaje('agreed', '2026-12-31 14:00+00'), public.viaje('offer', '2026-12-31 15:00+00');
select public.ok(public.cuenta('30000000-0000-0000-0000-000000000012') = 1, 'la tabla de diciembre no cambia');
select public.ok((select count(*) = 3 from public.revisados x join public.trips t on t.id = x.trip_id
  join public.ride_requests r on r.id = t.ride_request_id where r.pricing_mode = 'agreed'), 'sin destino pasa por la revisión');
