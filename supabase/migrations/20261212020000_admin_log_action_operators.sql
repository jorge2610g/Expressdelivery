-- El registro de auditoría exigía is_admin() (solo administrador principal), por lo que
-- cualquier acción de un operador que registra su historial (aprobar fotos, permisos,
-- etc.) fallaba con «No autorizado» y se revertía. Ahora lo puede escribir cualquier
-- administrador activo (principal u operador), siempre a su propio nombre.
create or replace function public.admin_log_action(
  p_action text, p_entity_type text, p_entity_id text, p_details jsonb default '{}'::jsonb)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_id uuid;
begin
  if not exists (
    select 1 from public.admin_users a
    join public.users u on u.id = a.user_id
    where a.user_id = auth.uid() and a.active = true
      and a.access_role in ('super_admin', 'operator')
      and u.account_status = 'active'
  ) then
    raise exception 'No autorizado';
  end if;

  insert into public.admin_audit_log(admin_user_id, action, entity_type, entity_id, details)
  values (auth.uid(), p_action, p_entity_type, p_entity_id, coalesce(p_details, '{}'::jsonb))
  returning id into v_id;

  return v_id;
end;
$function$;
