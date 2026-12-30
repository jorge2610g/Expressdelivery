\set yo '00000000-0000-0000-0000-000000000001'
\set otro '00000000-0000-0000-0000-000000000002'
\set viaje '00000000-0000-0000-0000-0000000000aa'
insert into public.trips values (:'viaje', 'driver_waiting', :'yo', :'otro');
insert into public.voice_call_sessions values (:'otro', 'stream', now());

create function public.envios(p_alert boolean) returns bigint language plpgsql as $$
begin
  delete from public.llamadas_http;
  perform public.send_trip_tracking_push('00000000-0000-0000-0000-0000000000aa', p_alert);
  return (select count(*) from public.llamadas_http);
end $$;
create function public.exigir(ok boolean, texto text) returns text language plpgsql as $$
begin
  if ok is not true then raise exception 'FALLA: %', texto; end if;
  return 'OK ' || texto;
end $$;

-- iPhone: solo lo que debe sonar, sin versión mínima.
insert into public.native_push_tokens values (:'yo', 'ios', 1);
select public.exigir(public.envios(true) = 1, 'iPhone recibe el aviso que suena');
select public.exigir(public.envios(false) = 0, 'iPhone no recibe las actualizaciones de posición');
-- Android: igual que antes.
update public.native_push_tokens set platform = 'android', app_build = 202;
select public.exigir(public.envios(true) = 0, 'Android viejo sigue fuera');
update public.native_push_tokens set app_build = 203;
select public.exigir(public.envios(false) = 1, 'Android 203 sigue recibiendo todo');

delete from public.native_push_tokens;
insert into public.native_push_tokens values (:'otro', 'ios', 1);
select public.exigir(public.call_route_for_counterpart(:'otro') ->> 'route' = 'internet', 'llamada a iPhone cerrado');
update public.native_push_tokens set platform = 'android', app_build = 211;
select public.exigir(public.call_route_for_counterpart(:'otro') ->> 'route' = 'unavailable', 'Android viejo sin ruta');
update public.native_push_tokens set app_build = 212;
select public.exigir(public.call_route_for_counterpart(:'otro') ->> 'route' = 'internet', 'Android 212 igual que antes');
