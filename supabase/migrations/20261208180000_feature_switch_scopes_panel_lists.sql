-- El panel de interruptores por alcance necesita ademas las zonas, los paises y el historial.
create or replace function public.admin_feature_switch_scopes_v1()
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  if auth.uid() is null or not public.is_admin() then raise exception 'No autorizado'; end if;
  if coalesce(public.admin_access_context()->>'role','') not in ('super_admin','zone_monitor') then
    raise exception 'Requiere rol administrativo central';
  end if;
  return jsonb_build_object(
    'keys', to_jsonb(public.feature_switch_scoped_keys_v1()),
    'rules', coalesce((select jsonb_agg(jsonb_build_object(
        'switch_key', s.switch_key, 'environment', s.environment, 'country_code', s.country_code,
        'zone_id', s.zone_id, 'zone_name', z.name, 'enabled', s.enabled, 'updated_at', s.updated_at)
        order by s.switch_key, s.environment, s.country_code nulls first, z.name nulls first)
      from public.feature_switch_scopes s left join public.service_zones z on z.id = s.zone_id), '[]'::jsonb),
    'zones', coalesce((select jsonb_agg(jsonb_build_object(
        'id', z.id, 'name', z.name, 'city', z.city, 'country_code', z.country_code)
        order by z.country_code, z.name) from public.service_zones z), '[]'::jsonb),
    'countries', coalesce((select jsonb_agg(jsonb_build_object(
        'country_code', c.country_code, 'name', c.name) order by c.name)
        from public.service_countries c), '[]'::jsonb),
    'log', coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
        select l.switch_key, l.enabled, l.previous, l.created_at,
               l.scope_environment, l.scope_country_code, z2.name as scope_zone_name,
               coalesce(nullif(trim(u.full_name),''), 'Administrador') as who
        from public.app_feature_switch_log l
        left join public.users u on u.id = l.changed_by
        left join public.service_zones z2 on z2.id = l.scope_zone_id
        order by l.created_at desc limit 30) x), '[]'::jsonb));
end $$;
revoke all on function public.admin_feature_switch_scopes_v1() from public, anon;
grant execute on function public.admin_feature_switch_scopes_v1() to authenticated;
