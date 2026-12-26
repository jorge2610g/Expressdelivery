-- Plan obligatorio del conductor distinto en Prueba y en Producción (propietario, 2026-12-26).
-- Iquique: obligatorio solo para las cuentas de Prueba. Producción conserva `enforce_access`, sin cambios.
-- `enforce_access_preview` vacío = en Prueba vale lo mismo que en Producción (Trinidad sigue igual).

alter table public.driver_subscription_zone_settings
  add column if not exists enforce_access_preview boolean;
comment on column public.driver_subscription_zone_settings.enforce_access_preview is
  'Plan obligatorio para cuentas de Prueba; null = igual que enforce_access.';

create or replace function public.subscription_flags_for_driver_v1(p_driver uuid, p_zone_id uuid, p_partner_id uuid)
returns table(enabled boolean, enforce_access boolean)
language sql stable security definer set search_path to 'public' as $function$
  select f.enabled,
         case when p_partner_id is null and public.admin_user_runtime_environment(p_driver) = 'preview'
              then coalesce((select z.enforce_access_preview from public.driver_subscription_zone_settings z
                              where z.zone_id = p_zone_id), f.enforce_access)
              else f.enforce_access end
    from public.subscription_group_flags(p_zone_id, p_partner_id) f
$function$;
revoke all on function public.subscription_flags_for_driver_v1(uuid, uuid, uuid) from public, anon, authenticated;

do $patch$
declare v_def text; i int;
  v_fn constant text[] := array['driver_subscription_allows_dispatch(uuid)', 'driver_subscription_catalog_for_me()',
    'my_driver_subscription_state_base()', 'my_driver_work_modes_v1(text)', 'app_zone_context(numeric,numeric,text)'];
  v_old constant text[] := array[
    'public.subscription_group_flags(v_zone_id, v_group)', 'public.subscription_group_flags(v_zone_id, v_group)',
    'public.subscription_group_flags(v_zone_id, v_group)', 'public.subscription_group_flags(v_zone, ',
    'coalesce(zs.enforce_access,false)'];
  v_new constant text[] := array[
    'public.subscription_flags_for_driver_v1(p_driver_id, v_zone_id, v_group)',
    'public.subscription_flags_for_driver_v1(v_uid, v_zone_id, v_group)',
    'public.subscription_flags_for_driver_v1(v_uid, v_zone_id, v_group)',
    'public.subscription_flags_for_driver_v1(v_uid, v_zone, ',
    'coalesce((select f.enforce_access from public.subscription_flags_for_driver_v1(auth.uid(), v_zone_id, null) f),false)'];
begin
  for i in 1..array_length(v_fn, 1) loop
    v_def := pg_get_functiondef(('public.' || v_fn[i])::regprocedure);
    if length(v_def) - length(replace(v_def, v_old[i], '')) <> length(v_old[i]) then
      raise exception 'No se encontró el fragmento esperado en %', v_fn[i];
    end if;
    execute replace(v_def, v_old[i], v_new[i]);
  end loop;
end $patch$;

-- Los conductores simulados de Prueba en Iquique reciben un plan de prueba para seguir en línea.
insert into public.driver_zone_subscriptions(driver_id, zone_id, plan_id, status, started_at, expires_at, updated_at)
select d.id, z.id, p.id, 'active', now(), now() + interval '10 years', now()
  from public.driver_profiles d
  join public.account_runtime_bindings b on b.user_id = d.id and b.environment = 'preview'
  join public.service_zones z on z.id = d.zone_id and z.zone_key = 'iquique'
  join public.driver_subscription_plans p on p.zone_key = z.zone_key and p.code = 'monthly' and p.partner_id is null
  join auth.users u on u.id = d.id and u.email like '%@example.invalid'
on conflict (driver_id, zone_id) do update
  set plan_id = excluded.plan_id, status = excluded.status, expires_at = excluded.expires_at, updated_at = now();

update public.driver_subscription_zone_settings s
   set enforce_access_preview = true
  from public.service_zones z
 where z.id = s.zone_id and z.zone_key = 'iquique';
