-- Foto de perfil que no cumple: 5 intentos, 10 minutos de espera y otros 5, sin límite. Nunca pasa a una persona por
-- la calidad de la foto (propietario, 2026-12-27). Antes: a la tercera, o con 20 en un día, iba a revisión manual.
-- La comparación de la cara con el carnet no cambia.
alter table public.driver_photo_checks add column if not exists attempt smallint;

create or replace function public.driver_photo_check_begin_v1(p_user uuid, p_path text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare c record;
begin
  if not public.driver_photo_quality_enabled_v1(p_user) then return jsonb_build_object('run', false, 'reason', 'disabled'); end if;
  if split_part(coalesce(p_path, ''), '/', 1) <> p_user::text or p_path like '%..%' or not exists (
       select 1 from storage.objects o where o.bucket_id = 'driver-onboarding' and o.name = p_path) then
    return jsonb_build_object('run', false, 'reason', 'bad_path');
  end if;
  -- La selfie de Socure no gasta intentos ni espera.
  if p_path not like '%/socure-%' then
    select x.status, x.attempt, x.created_at into c from public.driver_photo_checks x
     where x.user_id = p_user and x.status <> 'error' and x.path not like '%/socure-%'
     order by x.created_at desc limit 1;
    if c.status = 'rejected' and c.attempt >= 5 and c.created_at > now() - interval '10 minutes' then
      return jsonb_build_object('run', false, 'reason', 'wait', 'wait_minutes',
        greatest(1, ceil(extract(epoch from c.created_at + interval '10 minutes' - now()) / 60)::integer));
    end if;
  end if;
  return jsonb_build_object('run', true);
end $$;

-- Guarda el resultado y dice cuántos intentos quedan. Una foto buena o 10 minutos sin intentar devuelven los 5.
create or replace function public.driver_photo_check_save_v1(p_user uuid, p_path text, p_status text, p_reasons text[])
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare c record; v_attempt smallint;
begin
  perform pg_advisory_xact_lock(hashtext('driver_photo_check'), hashtext(p_user::text));
  if p_status = 'rejected' and p_path not like '%/socure-%' then
    select x.status, x.path, x.attempt, x.created_at into c from public.driver_photo_checks x
     where x.user_id = p_user and x.status <> 'error' and x.path not like '%/socure-%'
     order by x.created_at desc limit 1;
    v_attempt := case
      when c.status is distinct from 'rejected' or c.created_at <= now() - interval '10 minutes' then 1
      when c.path = p_path then coalesce(c.attempt, 1)
      else least(coalesce(c.attempt, 1) + 1, 5) end;
  end if;
  insert into public.driver_photo_checks(user_id, path, etag, status, reasons, attempt)
  values (p_user, p_path, (select o.metadata->>'eTag' from storage.objects o
    where o.bucket_id = 'driver-onboarding' and o.name = p_path), p_status, coalesce(p_reasons, '{}'), v_attempt);
  return jsonb_build_object('accepted', p_status <> 'rejected', 'last', false, 'left', 5 - v_attempt,
    'wait_minutes', case when v_attempt >= 5 then 10 else 0 end);
end $$;

-- Una foto rechazada que se envió igual (app antigua o registro) no va a una persona: se pide otra.
create or replace function public.driver_photo_quality_retry_v1(p_driver uuid) returns boolean
language plpgsql security definer set search_path to 'public' as $$
declare p public.driver_profiles%rowtype; v_reason text := 'Toma otra foto: cara descubierta, con polera y buena luz.';
begin
  if not public.driver_photo_quality_enabled_v1(p_driver) then return false; end if;
  select * into p from public.driver_profiles where id = p_driver for update;
  if p.id is null or p.manual_review_required or public.driver_photo_check_status_v1(p_driver,
       public.driver_auto_approval_photos_v1(p_driver)->>'profile_path') is distinct from 'rejected' then
    return false;
  end if;
  if p.approval_status = 'approved' then
    if not exists (select 1 from public.driver_renewals where driver_id = p_driver and status = 'open') then return false; end if;
    perform public.driver_renewal_retry_v1(p_driver);
    return true;
  end if;
  if p.approval_status is distinct from 'pending' then return false; end if;
  if not p.profile_photo_reupload_required then
    update public.driver_profiles set profile_photo_reupload_required = true, profile_photo_reupload_reason = v_reason,
      updated_at = now() where id = p_driver;
    insert into public.notifications(user_id, title, body, type, channel, metadata)
    values (p_driver, 'Necesitamos otra foto de perfil', v_reason, 'driver_document_review',
      public.feature_switch_env_v1(p_driver), jsonb_build_object('route', 'driver_documents', 'slot', 'profile',
        'status', 'rejected', 'channel', public.feature_switch_env_v1(p_driver), 'deep_link', 'express://driver-documents/profile'));
  end if;
  return true;
end $$;
revoke all on function public.driver_photo_quality_retry_v1(uuid) from public, anon, authenticated;
grant execute on function public.driver_photo_quality_retry_v1(uuid) to service_role;

do $do$
declare
  f text := pg_get_functiondef('public.driver_auto_approval_evaluate_v1(uuid, boolean)'::regprocedure);
  a text := $a$  v_out := public.driver_auto_approval_evaluate_core_v1(p_driver, p_face_unavailable);$a$;
  g text := pg_get_functiondef('public.update_my_driver_profile_photo_for_review(text)'::regprocedure);
  b text := $b$             and profile_photo_path = trim(p_profile_photo_path)) then$b$;
begin
  if position('driver_photo_quality_retry_v1' in f) = 0 then
    if length(f) - length(replace(f, a, '')) <> length(a) then raise exception 'driver_auto_approval_evaluate_v1 cambió'; end if;
    execute replace(f, a, $n$  if public.driver_auto_approval_mode_v1(p_driver) = 'real' and public.driver_photo_quality_retry_v1(p_driver) then
    return jsonb_build_object('ok', true, 'status', 'waiting_corrections', 'mode', 'real');
  end if;
$n$ || a);
  end if;
  if position('driver_photo_check_status_v1' in g) = 0 then
    if length(g) - length(replace(g, b, '')) <> length(b) then raise exception 'update_my_driver_profile_photo_for_review cambió'; end if;
    execute replace(g, b, $n$             and profile_photo_path = trim(p_profile_photo_path))
     or (public.driver_photo_quality_enabled_v1(v_uid)
         and public.driver_photo_check_status_v1(v_uid, trim(p_profile_photo_path)) = 'rejected') then$n$);
  end if;
end $do$;
