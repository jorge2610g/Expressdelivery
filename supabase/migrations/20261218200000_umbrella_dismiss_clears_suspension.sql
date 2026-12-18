-- Al descartar un reporte de «moto sin sombrilla», el conductor recupera Moto Plus
-- en el día si ya no le queda ningún reporte vigente de hoy (hora de Bolivia).
-- Antes el descarte solo marcaba el reporte y la suspensión hasta las 6:00 seguía.
create or replace function public.admin_moto_umbrella_dismiss_v1(p_report_id uuid, p_dismissed boolean)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_rep record; v_context jsonb; v_cleared boolean := false;
begin
  if auth.uid() is null or not public.is_admin() then raise exception 'No autorizado'; end if;
  select m.id, m.zone_id, m.channel, m.driver_id into v_rep from public.moto_umbrella_reports m where m.id=p_report_id;
  if v_rep.id is null then raise exception 'Reporte no encontrado'; end if;
  if v_rep.channel not in ('preview','production') or not public.admin_environment_allowed(v_rep.channel) then raise exception 'No autorizado'; end if;
  v_context := public.admin_access_context();
  if v_context->>'zone_id' is not null and (v_context->>'zone_id')::uuid <> v_rep.zone_id then raise exception 'Zona administrativa no autorizada'; end if;
  update public.moto_umbrella_reports set dismissed=coalesce(p_dismissed,true),
    dismissed_at=case when coalesce(p_dismissed,true) then now() end,
    dismissed_by=case when coalesce(p_dismissed,true) then auth.uid() end where id=p_report_id;

  if coalesce(p_dismissed,true)
     and exists(select 1 from public.driver_profiles dp
                 where dp.id=v_rep.driver_id and dp.moto_comfort_suspended_until > now())
     and not exists(select 1 from public.moto_umbrella_reports m
                     where m.driver_id=v_rep.driver_id and m.had_umbrella=false and not m.dismissed
                       and (m.created_at at time zone 'America/La_Paz')::date
                           = (now() at time zone 'America/La_Paz')::date) then
    perform set_config('app.moto_rpc','on',true);
    update public.driver_profiles set moto_comfort_suspended_until=null where id=v_rep.driver_id;
    v_cleared := true;
    perform public.driver_integrity_notify(v_rep.driver_id,'Moto Plus habilitado de nuevo',
      'Revisamos el reporte de sombrilla y lo descartamos. Ya puedes volver a activar Moto Plus.',
      'moto_umbrella_dismissed');
  end if;
  return jsonb_build_object('ok',true,'suspension_cleared',v_cleared);
end $function$;

-- Corrige a quien ya quedó suspendido por un reporte descartado.
do $$
declare r record;
begin
  perform set_config('app.moto_rpc','on',true);
  for r in
    select dp.id from public.driver_profiles dp
     where dp.moto_comfort_suspended_until > now()
       and exists(select 1 from public.moto_umbrella_reports m
                   where m.driver_id=dp.id and m.had_umbrella=false and m.dismissed
                     and (m.created_at at time zone 'America/La_Paz')::date = (now() at time zone 'America/La_Paz')::date)
       and not exists(select 1 from public.moto_umbrella_reports m
                       where m.driver_id=dp.id and m.had_umbrella=false and not m.dismissed
                         and (m.created_at at time zone 'America/La_Paz')::date = (now() at time zone 'America/La_Paz')::date)
  loop
    update public.driver_profiles set moto_comfort_suspended_until=null where id=r.id;
    perform public.driver_integrity_notify(r.id,'Moto Plus habilitado de nuevo',
      'Revisamos el reporte de sombrilla y lo descartamos. Ya puedes volver a activar Moto Plus.',
      'moto_umbrella_dismissed');
  end loop;
end $$;
