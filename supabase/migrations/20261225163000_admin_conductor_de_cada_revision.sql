-- El panel muestra de qué conductor es cada documento por revisar y cada decisión automática,
-- para poder abrir su ficha. Solo lectura: para el administrador central y el operador que revisa documentos en su ciudad, que ya
-- ven esa ficha; el entorno y la zona se limitan igual que en el resto del panel.
create or replace function public.admin_driver_review_people_v1(p_cases uuid[], p_decisions uuid[] default '{}')
returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare v_env text; v_zone uuid;
begin
  if not (public.document_review_admin_ok_v1(false) or (public.admin_zone_role_now() = 'operator'
    and public.admin_can('drivers.review_documents', nullif(public.admin_access_context()->>'zone_id', '')::uuid))) then
    raise exception 'No autorizado';
  end if;
  v_env := public.admin_current_runtime_environment();
  v_zone := nullif(public.admin_access_context()->>'zone_id', '')::uuid;
  return coalesce((
    select jsonb_object_agg(x.ref, jsonb_build_object('driver_id', x.driver_id, 'name', nullif(trim(u.full_name), '')))
    from (
      select c.id::text as ref, c.driver_id from public.document_review_cases c
        where c.id = any(coalesce(p_cases, '{}'))
      union all
      select q.id::text, q.driver_id from public.driver_auto_approval_decisions q
        where q.id = any(coalesce(p_decisions, '{}'))
    ) x
    join public.account_runtime_bindings b on b.user_id = x.driver_id and b.environment = v_env
    join public.users u on u.id = x.driver_id
    left join public.driver_profiles dp on dp.id = x.driver_id
    where v_zone is null or dp.zone_id = v_zone), '{}'::jsonb);
end $$;
revoke all on function public.admin_driver_review_people_v1(uuid[], uuid[]) from public, anon;
grant execute on function public.admin_driver_review_people_v1(uuid[], uuid[]) to authenticated;
