-- Con otra foto de perfil pedida, volver a enviar la misma no cuenta: la app mostraba la anterior
-- como lista y «Guardar» la reenviaba. Solo cambia esa comprobación.
create or replace function public.update_my_driver_profile_photo_for_review(p_profile_photo_path text)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_status text;
  v_auto boolean;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;
  if not public.driver_owns_onboarding_object(p_profile_photo_path) then
    raise exception 'Foto de perfil inválida';
  end if;
  perform 1 from public.driver_profiles where id = v_uid for update;
  if exists (select 1 from public.driver_profiles where id = v_uid and profile_photo_reupload_required
             and profile_photo_path = trim(p_profile_photo_path)) then
    raise exception 'Toma una foto nueva: la anterior no sirve.';
  end if;
  if public.driver_has_active_service_v1(v_uid) then
    raise exception 'Termina tu servicio antes de cambiar tu foto.';
  end if;
  if public.driver_renewal_keeps_online_v1(v_uid, 'photo') then
    return public.driver_renewal_open_photo_v1(v_uid, p_profile_photo_path);
  end if;
  if exists (select 1 from public.driver_renewals where driver_id = v_uid and status = 'open') then
    raise exception 'Ya estamos verificando tu cambio anterior. Espera un momento.';
  end if;

  update public.driver_profiles
  set profile_photo_path = nullif(trim(coalesce(p_profile_photo_path,'')),''),
      approval_status = 'pending',
      online_status = 'offline',
      updated_at = now()
  where id = v_uid;

  if not found then
    raise exception 'Perfil de conductor no encontrado';
  end if;

  v_auto := public.driver_renewal_started_v1(v_uid);
  select approval_status into v_status from public.driver_profiles where id = v_uid;

  return jsonb_build_object(
    'ok', true,
    'approval_status', v_status,
    'auto_verification', v_auto,
    'profile_photo_path', p_profile_photo_path
  );
end;
$function$;
