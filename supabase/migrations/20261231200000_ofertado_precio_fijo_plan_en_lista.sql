-- «Qué eligieron los conductores» (R43) también muestra el plan vigente de cada conductor. Solo lectura.
create or replace function public.admin_driver_work_people_v1(p_zone_id uuid, p_channel text, p_group text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare v_channel text;
begin
  perform public.admin_driver_work_guard_v1();
  v_channel := public.admin_assert_environment(p_channel);
  p_zone_id := public.admin_scope_zone(p_zone_id);
  if p_group is null or p_group not in ('offered','fixed','both','paused') then raise exception 'Grupo inválido'; end if;
  return coalesce((select jsonb_agg(to_jsonb(p) || jsonb_build_object('plan',
      (select jsonb_build_object('name', q.name, 'expires_at', x.expires_at)
         from public.driver_zone_subscriptions x join public.driver_subscription_plans q on q.id = x.plan_id
        where x.driver_id = p.driver_id and x.zone_id = p_zone_id and x.status = 'active' and x.expires_at > now()
        order by x.expires_at desc limit 1)) order by p.name)
    from public.driver_work_people_v1(p_zone_id, v_channel) p
    where case p_group when 'offered' then p.offered and not p.fixed when 'fixed' then p.fixed and not p.offered
      when 'both' then p.fixed and p.offered else p.paused end), '[]'::jsonb);
end;
$function$;
