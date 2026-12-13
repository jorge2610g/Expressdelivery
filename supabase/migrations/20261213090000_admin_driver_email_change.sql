-- Cambiar el correo de un conductor en la MISMA cuenta (mismo uid: billetera, viajes,
-- suscripcion y verificacion se conservan). Las usa solo la Edge Function
-- admin-driver-email (service_role), que antes valida que quien llama es administrador.
--
-- El correo vive solo en auth.users. Las identidades externas (Google, etc.) del correo
-- viejo se borran para que ese correo no siga entrando a la cuenta del conductor.

create or replace function public.admin_driver_email_change_check(
  p_user_id uuid,
  p_new_email text
) returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_old_email text;
  v_is_driver boolean;
  v_in_use boolean;
  v_has_email_identity boolean;
  v_zone uuid;
  v_env text;
  v_new text := lower(btrim(coalesce(p_new_email, '')));
begin
  select u.email into v_old_email from auth.users u where u.id = p_user_id;

  select true, dp.zone_id into v_is_driver, v_zone
  from public.driver_profiles dp
  where dp.id = p_user_id;
  v_is_driver := coalesce(v_is_driver, false);

  select exists (
    select 1 from auth.users u
    where u.id <> p_user_id and v_new <> '' and lower(u.email) = v_new
  ) or exists (
    select 1 from auth.identities i
    where i.user_id <> p_user_id and v_new <> '' and lower(i.identity_data ->> 'email') = v_new
  ) into v_in_use;

  select exists (
    select 1 from auth.identities i
    where i.user_id = p_user_id and i.provider = 'email'
  ) into v_has_email_identity;

  select b.environment into v_env
  from public.account_runtime_bindings b
  where b.user_id = p_user_id;

  return jsonb_build_object(
    'is_driver', v_is_driver,
    'old_email', v_old_email,
    'email_in_use', coalesce(v_in_use, false),
    'has_email_identity', coalesce(v_has_email_identity, false),
    'zone_id', v_zone,
    'environment', v_env
  );
end;
$function$;

create or replace function public.admin_driver_email_change_finalize(
  p_user_id uuid,
  p_old_email text,
  p_new_email text,
  p_actor uuid,
  p_stage text default 'post'
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_removed integer := 0;
  v_sessions integer := 0;
begin
  if not exists (select 1 from public.driver_profiles dp where dp.id = p_user_id) then
    raise exception 'Este usuario no es conductor.';
  end if;
  if p_stage not in ('pre', 'post') then
    raise exception 'Etapa no valida.';
  end if;
  if coalesce(btrim(p_old_email), '') = '' then
    raise exception 'Falta el correo anterior.';
  end if;

  -- Idempotente: la Edge la llama antes (pre) y despues (post) de cambiar el correo.
  -- Identidades externas del correo viejo (Google, etc.). La identidad 'email' se conserva:
  -- Auth ya la actualizo con el correo nuevo.
  delete from auth.identities i
  where i.user_id = p_user_id
    and i.provider <> 'email'
    and lower(i.identity_data ->> 'email') = lower(p_old_email);
  get diagnostics v_removed = row_count;

  -- Cierra las sesiones abiertas; los refresh tokens caen en cascada (session_id).
  delete from auth.sessions s where s.user_id = p_user_id;
  get diagnostics v_sessions = row_count;

  insert into public.admin_audit_log(admin_user_id, action, entity_type, entity_id, details)
  values (
    p_actor,
    'driver_email_change',
    'driver_profiles',
    p_user_id::text,
    jsonb_build_object(
      'stage', p_stage,
      'old_email', p_old_email,
      'new_email', p_new_email,
      'removed_identities', v_removed,
      'closed_sessions', v_sessions
    )
  );

  return jsonb_build_object(
    'removed_identities', v_removed,
    'closed_sessions', v_sessions
  );
end;
$function$;

revoke all on function public.admin_driver_email_change_check(uuid, text) from public, anon, authenticated;
revoke all on function public.admin_driver_email_change_finalize(uuid, text, text, uuid, text) from public, anon, authenticated;
grant execute on function public.admin_driver_email_change_check(uuid, text) to service_role;
grant execute on function public.admin_driver_email_change_finalize(uuid, text, text, uuid, text) to service_role;
