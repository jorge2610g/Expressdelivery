-- Dos correcciones de admin_service_action_v1 halladas al probar con el servidor real:
-- 1) un conductor que aún lleva otro servicio no se pone «en línea» al soltar este;
-- 2) la copia archivada del viaje liberado no cuenta como un viaje nuevo del pasajero.
create or replace function public.service_driver_free_v1(p_driver_id uuid) returns boolean
language sql stable security definer set search_path to 'public' as $$
  select not exists (select 1 from public.trips t where t.driver_id = p_driver_id and t.status not in ('completed','cancelled'))
     and not exists (select 1 from public.delivery_requests d where d.courier_id = p_driver_id and d.status not in ('delivered','cancelled'));
$$;
revoke all on function public.service_driver_free_v1(uuid) from public, anon, authenticated;

do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.admin_service_action_v1(text,uuid,text,uuid,text,boolean,text)'::regprocedure);
  if position('service_driver_free_v1' in d) > 0 then return; end if;
  n := regexp_replace(d, '(set online_status = ''online'', updated_at = now\(\) where id = [a-z_.]+)', '\1 and public.service_driver_free_v1(id)', 'g');
  if n = d then raise exception 'no se encontró el paso de conductor en línea'; end if;
  d := n;
  n := replace(d, '      insert into public.ride_requests select (jsonb_populate_record(', '      update public.ride_requests set status = ''offers_received'' where id = q.id;
      begin
      insert into public.ride_requests select (jsonb_populate_record(');
  n := replace(n, '''cancellation_reason'', ''Liberado por soporte'', ''scheduled_for''', '''payment_method'', case when q.payment_method = ''wallet'' then ''cash'' else q.payment_method end, ''cancellation_reason'', ''Liberado por soporte'', ''scheduled_for''');
  n := replace(n, 'returning id into v_clone;', 'returning id into v_clone;
      exception when others then raise exception ''Este viaje no se puede liberar ahora. Usa «Reasignar». (%)'', sqlerrm; end;');
  if n not like '%offers_received%' or n not like '%no se puede liberar ahora%' or n not like '%''wallet'' then ''cash''%' then raise exception 'no se encontró el paso de liberar'; end if;
  execute n;
end $$;
