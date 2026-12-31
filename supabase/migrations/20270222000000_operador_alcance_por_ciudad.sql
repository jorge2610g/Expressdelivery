-- Regla común para abrir módulos del panel a un operador de zona.
-- El administrador principal pasa siempre y sin cambios. El operador solo pasa con su permiso,
-- en su ciudad, en Producción y con el módulo ya preparado (runtime_ready).

-- Para funciones que reciben ciudad: devuelve la ciudad con la que hay que trabajar.
-- Principal: la que mandó el panel. Operador: siempre la suya; otra ciudad o Prueba dan error.
create or replace function public.admin_zone_scope_v1(p_perm text, p_zone uuid, p_channel text default null)
returns uuid language plpgsql stable security definer set search_path to 'public' as $$
declare v_role text; v_zone uuid;
begin
  select a.access_role, a.zone_id into v_role, v_zone
  from public.admin_users a join public.users u on u.id = a.user_id
  where a.user_id = auth.uid() and a.active = true and u.account_status = 'active';
  if v_role = 'super_admin' then return p_zone; end if;
  if v_role is distinct from 'operator' or v_zone is null
     or (p_zone is not null and p_zone <> v_zone)
     or (p_channel is not null and lower(trim(p_channel)) <> 'production')
     or not exists (select 1 from public.admin_operator_module_capabilities c
                     where c.module_key = split_part(p_perm, '.', 1) and c.runtime_ready)
     or not coalesce(public.admin_can(p_perm, v_zone), false) then
    raise exception 'No autorizado';
  end if;
  return v_zone;
end $$;

-- Para funciones que actúan sobre un registro: p_record_zone es la ciudad del registro real.
-- Un registro sin ciudad (compartido) solo lo toca el principal.
create or replace function public.admin_zone_require_v1(p_perm text, p_record_zone uuid, p_channel text default null)
returns void language plpgsql stable security definer set search_path to 'public' as $$
begin
  if public.is_admin() then return; end if;
  if p_record_zone is null then raise exception 'No autorizado'; end if;
  perform public.admin_zone_scope_v1(p_perm, p_record_zone, p_channel);
end $$;

revoke all on function public.admin_zone_scope_v1(text, uuid, text) from public, anon, authenticated;
revoke all on function public.admin_zone_require_v1(text, uuid, text) from public, anon, authenticated;
