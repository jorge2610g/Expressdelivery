-- p_acepto y p_llego: hace cuántos segundos aceptó y llegó el conductor.
create function public.caso(p_nombre text, p_quien text, p_acepto int, p_llego int, p_cobro numeric,
  p_falta int, p_modo text default 'taxi') returns void language plpgsql as $$
declare r uuid := gen_random_uuid(); t uuid := gen_random_uuid(); p uuid := gen_random_uuid();
  d uuid := gen_random_uuid(); q jsonb;
begin
  insert into ride_requests values (r,'00000000-0000-0000-0000-000000000001','production',p_modo);
  insert into trips values (t,r,p,d,case when p_llego is null then 'driver_arriving' else 'driver_waiting' end,
    'production',now()-make_interval(secs=>p_acepto));
  if p_llego is not null then
    insert into trip_status_history values (t,'driver_waiting',now()-make_interval(secs=>p_llego)); end if;
  perform set_config('t.uid',(case p_quien when 'pasajero' then p else d end)::text,true);
  q := cancellation_fee_quote_v1(t,'production');
  if (q->>'fee')::numeric <> p_cobro or (q->>'grace_seconds')::int <> p_falta then
    raise exception 'FALLA %: esperaba % / %, dio %', p_nombre, p_cobro, p_falta, q; end if;
  raise notice 'ok %', p_nombre;
end $$;
select caso('a los 90 segundos paga','pasajero',90,null,2,210);
select caso('a los 4:59 paga','pasajero',299,null,2,1);
select caso('a los 5 minutos es gratis','pasajero',300,null,0,0);
select caso('a los 10 minutos es gratis','pasajero',600,null,0,0);
select caso('el conductor llegó hace 1 minuto: paga','pasajero',600,60,2,240);
select caso('el conductor llegó hace 6 minutos: gratis','pasajero',900,360,0,0);
select caso('envío: sin cobro','pasajero',30,null,0,0,'parcel');
select caso('conductor en camino paga','conductor',600,null,3,0);
select caso('conductor antes de esperar 5 minutos paga','conductor',600,60,3,240);
select caso('conductor después de esperar no paga','conductor',900,360,0,0);
