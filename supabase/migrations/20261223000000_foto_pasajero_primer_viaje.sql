-- Foto del pasajero: selfie en el primer viaje, selfie del día y foto del Perfil (propietario, 2026-12-22).
-- * Primer viaje sin foto: una selfie con cara y de una persona real. Sin carnet. Queda como foto de perfil
--   y como referencia de las siguientes selfies.
-- * Selfie del día: se compara con la referencia y nunca la reemplaza.
-- * Cambiar la foto desde el Perfil: se compara con la anterior. Si no coincide, queda en revisión.
-- * Si el servicio de reconocimiento no responde en el primer viaje, el pasajero puede pedir sin foto
--   durante 30 minutos y luego se le vuelve a pedir. Nunca se guarda una foto sin comprobar.
-- * Usa el interruptor que ya existe (passenger_identity_verification_enabled); no cambia dónde está encendido.
-- * Las apps instaladas siguen con su recorrido de carnet (kinds identity y selfie).

alter table public.passenger_identity
  add column if not exists photo_skip_until timestamptz,
  add column if not exists pending_photo_path text,
  add column if not exists pending_photo_at timestamptz;
alter table public.passenger_identity_checks add column if not exists decision text;
alter table public.passenger_identity_checks drop constraint if exists passenger_identity_checks_kind_check;
alter table public.passenger_identity_checks add constraint passenger_identity_checks_kind_check
  check (kind in ('identity', 'selfie', 'first_photo', 'daily_photo', 'profile_photo'));

-- Referencia vigente: si la administración pidió los datos de nuevo, la anterior ya no vale.
create or replace function public.passenger_photo_reference_v1(p_user uuid)
returns text language sql stable security definer set search_path to 'public' as $$
  select case when i.status = 'retry' and 'admin_requested_again' = any(i.reasons) then null
              else i.reference_path end
    from public.passenger_identity i where i.user_id = p_user;
$$;
revoke all on function public.passenger_photo_reference_v1(uuid) from public, anon, authenticated;
grant execute on function public.passenger_photo_reference_v1(uuid) to service_role;

create or replace function public.passenger_photo_state_v1()
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare
  v_uid uuid := auth.uid();
  r public.passenger_identity%rowtype;
  v_ref text;
  v_need text;
begin
  if v_uid is null then raise exception 'No autenticado'; end if;
  if not public.passenger_identity_enabled_v1() then
    return jsonb_build_object('enabled', false, 'needs', 'none');
  end if;
  select * into r from public.passenger_identity where user_id = v_uid;
  v_ref := public.passenger_photo_reference_v1(v_uid);
  v_need := case
    when v_ref is null then case when r.photo_skip_until > now() then 'none' else 'first_photo' end
    when r.status is distinct from 'approved'
      or r.last_selfie_on is distinct from public.passenger_identity_today_v1() then 'daily_photo'
    else 'none' end;
  return jsonb_build_object('enabled', true, 'needs', v_need, 'has_reference', v_ref is not null,
    'in_review', r.pending_photo_path is not null);
end $$;
revoke all on function public.passenger_photo_state_v1() from public, anon;
grant execute on function public.passenger_photo_state_v1() to authenticated, service_role;

create or replace function public.passenger_photo_begin_v1(p_user uuid, p_kind text, p_path text, p_consent text)
returns jsonb language plpgsql security definer set search_path to 'public', 'storage' as $$
declare
  s record;
  v_ref text;
  v_check uuid;
  v_used integer;
begin
  if p_kind not in ('first_photo', 'daily_photo', 'profile_photo') then
    return jsonb_build_object('ok', false, 'error', 'bad_kind');
  end if;
  if not public.passenger_identity_enabled_for_v1(p_user) then
    return jsonb_build_object('ok', false, 'error', 'disabled');
  end if;
  if p_path is null or split_part(p_path, '/', 1) <> p_user::text or p_path like '%..%'
     or not exists (select 1 from storage.objects o where o.bucket_id = 'passenger-verification' and o.name = p_path) then
    return jsonb_build_object('ok', false, 'error', 'bad_path');
  end if;
  insert into public.passenger_identity (user_id, status, reasons, attempts)
    values (p_user, 'none', '{}', 0) on conflict (user_id) do nothing;
  perform 1 from public.passenger_identity where user_id = p_user for update;
  v_ref := public.passenger_photo_reference_v1(p_user);
  if p_kind = 'first_photo' and v_ref is not null then
    return jsonb_build_object('ok', false, 'error', 'has_reference');
  elsif p_kind = 'daily_photo' and v_ref is null then
    return jsonb_build_object('ok', false, 'error', 'needs_first_photo');
  elsif p_kind = 'first_photo' and nullif(btrim(coalesce(p_consent, '')), '') is null then
    return jsonb_build_object('ok', false, 'error', 'consent_required');
  end if;
  select * into s from public.app_settings where id = true;
  if (select count(*) from public.passenger_identity_checks c
       where c.user_id = p_user and c.kind = p_kind and c.status <> 'error'
         and c.created_at >= now() - interval '24 hours') >= coalesce(s.passenger_identity_max_selfies_day, 6) then
    return jsonb_build_object('ok', false, 'error', 'daily_limit');
  end if;
  if p_kind = 'first_photo' then
    update public.passenger_identity set consent_at = now(), consent_version = left(btrim(p_consent), 40), updated_at = now()
     where user_id = p_user;
  end if;
  select coalesce(sum(case when c.status = 'pending' then c.calls_reserved else c.calls_spent end), 0)
    into v_used from public.passenger_identity_checks c where c.created_at >= date_trunc('month', now());
  insert into public.passenger_identity_checks (user_id, kind, calls_reserved) values (p_user, p_kind, 2)
    returning id into v_check;
  return jsonb_build_object('ok', true, 'check_id', v_check, 'reference_path', v_ref,
    'profile_path', (select u.profile_photo_path from public.users u where u.id = p_user),
    'similarity_min', coalesce(s.auto_approval_face_similarity_min, 0.85),
    'liveness_min', coalesce(s.auto_approval_face_liveness_min, 0.6),
    'face_allowed', v_used + 2 <= coalesce(s.auto_approval_luxand_monthly_call_cap, 120));
end $$;
revoke all on function public.passenger_photo_begin_v1(uuid, text, text, text) from public, anon, authenticated;
grant execute on function public.passenger_photo_begin_v1(uuid, text, text, text) to service_role;

-- decision: approved, rejected (no_face, not_live, mismatch), review o unavailable.
-- allowed: el viaje se puede pedir. keep: la foto subida se conserva.
create or replace function public.passenger_photo_apply_v1(p_user uuid, p_check uuid, p_path text, p_result jsonb)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  s record;
  c public.passenger_identity_checks%rowtype;
  r public.passenger_identity%rowtype;
  v_ref text;
  v_today date := public.passenger_identity_today_v1();
  v_sim numeric := nullif(p_result->>'similarity', '')::numeric;
  v_live numeric := nullif(p_result->>'liveness', '')::numeric;
  v_live_ok boolean := case when jsonb_typeof(p_result->'live') = 'boolean' then (p_result->>'live')::boolean end;
  v_face boolean := case when jsonb_typeof(p_result->'face') = 'boolean' then (p_result->>'face')::boolean end;
  v_decision text;
  v_reason text;
  v_allowed boolean := false;
begin
  select * into c from public.passenger_identity_checks where id = p_check and user_id = p_user and status = 'pending' for update;
  if not found then return jsonb_build_object('ok', false, 'error', 'no_pending_check'); end if;
  if p_path is null or split_part(p_path, '/', 1) <> p_user::text then
    return jsonb_build_object('ok', false, 'error', 'bad_path');
  end if;
  select * into r from public.passenger_identity where user_id = p_user for update;
  select * into s from public.app_settings where id = true;
  v_ref := public.passenger_photo_reference_v1(p_user);

  if v_face is false then
    v_decision := 'rejected'; v_reason := 'no_face';
  elsif p_result->>'status' is distinct from 'done' or v_face is null or v_live_ok is null then
    v_decision := 'unavailable';
  elsif not v_live_ok then
    v_decision := 'rejected'; v_reason := 'not_live';
  elsif v_ref is not null and v_sim is null then
    v_decision := 'unavailable';
  elsif v_ref is not null and v_sim < coalesce(s.auto_approval_face_similarity_min, 0.85) then
    v_reason := 'mismatch';
    v_decision := case when c.kind = 'profile_photo' then 'review' else 'rejected' end;
  else
    v_decision := 'approved';
  end if;

  update public.passenger_identity_checks
     set status = case when v_decision = 'unavailable' then 'error' else 'done' end,
         decision = v_decision, similarity = v_sim, liveness = v_live,
         calls_spent = coalesce(nullif(p_result->>'calls_spent', '')::integer, 0),
         error = left(coalesce(v_reason, p_result->>'error'), 120), finished_at = now()
   where id = p_check;

  if v_decision = 'approved' and c.kind = 'daily_photo' then
    update public.passenger_identity set status = 'approved', reasons = '{}', similarity = v_sim, liveness = v_live,
      last_check_kind = c.kind, last_selfie_on = v_today, updated_at = now() where user_id = p_user;
    v_allowed := true;
  elsif v_decision = 'approved' then
    update public.passenger_identity set status = 'approved', reasons = '{}', similarity = v_sim, liveness = v_live,
      reference_path = p_path, selfie_path = p_path, verified_at = now(), last_check_kind = c.kind, last_selfie_on = v_today,
      photo_skip_until = null, pending_photo_path = null, pending_photo_at = null, updated_at = now() where user_id = p_user;
    v_allowed := true;
  elsif v_decision = 'review' then
    update public.passenger_identity set pending_photo_path = p_path, pending_photo_at = now(), updated_at = now()
     where user_id = p_user;
  elsif c.kind = 'daily_photo' and v_reason in ('mismatch', 'not_live') then
    update public.passenger_identity set status = 'retry', similarity = v_sim, liveness = v_live,
      reasons = array[case when v_reason = 'mismatch' then 'selfie_mismatch' else 'selfie_liveness_failed' end],
      last_check_kind = c.kind, updated_at = now() where user_id = p_user;
  elsif c.kind = 'daily_photo' and v_decision = 'unavailable' and r.status = 'approved' then
    -- Como antes: si el servicio falla, la selfie del día no corta el viaje de quien ya estaba verificado.
    update public.passenger_identity set last_selfie_on = v_today, updated_at = now() where user_id = p_user;
    v_allowed := true;
  elsif c.kind = 'first_photo' and v_decision = 'rejected' then
    update public.passenger_identity set photo_skip_until = null, updated_at = now() where user_id = p_user;
  end if;
  return jsonb_build_object('ok', true, 'kind', c.kind, 'decision', v_decision, 'reason', v_reason, 'allowed', v_allowed,
    'keep', v_decision = 'review' or (v_decision = 'approved' and c.kind <> 'daily_photo'),
    'replaced_pending', case when v_decision = 'review' or (v_decision = 'approved' and c.kind <> 'daily_photo')
                             then nullif(r.pending_photo_path, p_path) end);
end $$;
revoke all on function public.passenger_photo_apply_v1(uuid, uuid, text, jsonb) from public, anon, authenticated;
grant execute on function public.passenger_photo_apply_v1(uuid, uuid, text, jsonb) to service_role;

-- «Pedir mi viaje sin foto»: solo si la comprobación falló por el servicio, nunca tras un rechazo.
create or replace function public.passenger_photo_skip_v1(p_path text default null)
returns jsonb language plpgsql security definer set search_path to 'public', 'storage' as $$
declare
  v_uid uuid := auth.uid();
  c public.passenger_identity_checks%rowtype;
  v_found boolean;
  v_ok boolean;
begin
  if v_uid is null then raise exception 'No autenticado'; end if;
  if not public.passenger_identity_enabled_v1() then return jsonb_build_object('ok', true); end if;
  if public.passenger_photo_reference_v1(v_uid) is not null then
    return jsonb_build_object('ok', false, 'error', 'has_reference');
  end if;
  select * into c from public.passenger_identity_checks
   where user_id = v_uid and kind = 'first_photo' and created_at >= now() - interval '24 hours'
   order by created_at desc limit 1;
  v_found := found;
  if v_found then
    v_ok := c.status = 'error' or (c.status = 'pending' and c.created_at < now() - interval '30 seconds');
  else
    -- El servicio ni siquiera contestó: basta con que la foto se haya subido hace poco.
    v_ok := coalesce(split_part(p_path, '/', 1) = v_uid::text, false) and exists (
      select 1 from storage.objects o where o.bucket_id = 'passenger-verification' and o.name = p_path
        and o.created_at >= now() - interval '15 minutes');
  end if;
  if not v_ok then return jsonb_build_object('ok', false, 'error', 'not_allowed'); end if;
  insert into public.passenger_identity as t (user_id, status, reasons, attempts, photo_skip_until)
    values (v_uid, 'none', '{}', 0, now() + interval '30 minutes')
    on conflict (user_id) do update set photo_skip_until = excluded.photo_skip_until, updated_at = now();
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.passenger_photo_skip_v1(text) from public, anon;
grant execute on function public.passenger_photo_skip_v1(text) to authenticated, service_role;

create or replace function public.passenger_identity_set_photo_v1(p_user uuid, p_path text)
returns boolean language plpgsql security definer set search_path to 'public' as $$
begin
  if split_part(coalesce(p_path, ''), '/', 1) <> p_user::text or p_path like '%..%' then
    return false;
  end if;
  update public.users set profile_photo_path = p_path, profile_photo_taken_at = now(), updated_at = now() where id = p_user;
  return true;
end $$;

-- Panel: foto nueva del Perfil que no coincidió con la anterior.
create or replace function public.admin_passenger_photo_pending_v1(p_channel text default 'production')
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('user_id', i.user_id, 'name', u.full_name, 'at', i.pending_photo_at)
                                    order by i.pending_photo_at), '[]'::jsonb)
            from public.passenger_identity i join public.users u on u.id = i.user_id
           where i.pending_photo_path is not null
             and public.admin_user_runtime_environment(i.user_id) = public.normalize_runtime_channel(p_channel));
end $$;
revoke all on function public.admin_passenger_photo_pending_v1(text) from public, anon;
grant execute on function public.admin_passenger_photo_pending_v1(text) to authenticated, service_role;

create or replace function public.admin_passenger_photo_review_v1(p_user uuid, p_approve boolean, p_profile_path text default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare r public.passenger_identity%rowtype;
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  select * into r from public.passenger_identity where user_id = p_user for update;
  if not found or r.pending_photo_path is null then
    return jsonb_build_object('ok', false, 'error', 'not_found');
  end if;
  if p_approve then
    if p_profile_path is null or split_part(p_profile_path, '/', 1) <> p_user::text or p_profile_path like '%..%' then
      return jsonb_build_object('ok', false, 'error', 'bad_path');
    end if;
    update public.passenger_identity set status = 'approved', reasons = '{}', reference_path = pending_photo_path,
      selfie_path = pending_photo_path, verified_at = now(), pending_photo_path = null, pending_photo_at = null, updated_at = now()
     where user_id = p_user;
    update public.users set profile_photo_path = p_profile_path, profile_photo_taken_at = now(), updated_at = now() where id = p_user;
  else
    update public.passenger_identity set pending_photo_path = null, pending_photo_at = null, updated_at = now() where user_id = p_user;
  end if;
  return jsonb_build_object('ok', true, 'photo_path', r.pending_photo_path);
end $$;
revoke all on function public.admin_passenger_photo_review_v1(uuid, boolean, text) from public, anon;
grant execute on function public.admin_passenger_photo_review_v1(uuid, boolean, text) to authenticated, service_role;

-- Cambios sobre funciones actuales: si el texto esperado no está una sola vez, no se aplica nada.
create or replace function pg_temp.cambiar(p_fn text, p_antes text, p_despues text)
returns void language plpgsql as $t$
declare v text;
begin
  select pg_get_functiondef(p.oid) into strict v from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname = p_fn;
  if (length(v) - length(replace(v, p_antes, ''))) <> length(p_antes) then
    raise exception 'No se encontró una sola vez el texto a cambiar en %', p_fn;
  end if;
  execute replace(v, p_antes, p_despues);
end $t$;

select pg_temp.cambiar('admin_passenger_identity_get_v1',
  '''reference_path'', r.reference_path,',
  '''reference_path'', r.reference_path, ''pending_photo_path'', r.pending_photo_path, ''pending_photo_at'', r.pending_photo_at,');

-- Error de hoy: si no se encontraba una cara, la selfie del día quedaba aceptada.
select pg_temp.cambiar('passenger_identity_apply_v1',
  'if v_face_status = ''done'' and v_sim is not null and not v_face_ok then',
  'if v_face_status = ''done'' and not v_face_ok then');

-- El viaje se acepta con la foto aprobada (sin exigir carnet vigente) o con el permiso de 30 minutos.
create or replace function public.guard_ride_passenger_identity()
returns trigger language plpgsql security definer set search_path to '' as $$
declare
  v_status text;
  v_reference text;
  v_skip timestamptz;
begin
  if auth.uid() is null or auth.uid() is distinct from new.passenger_id then return new; end if;
  if coalesce(new.merchant_courier, false) then return new; end if;
  if not public.passenger_identity_enabled_for_v1(new.passenger_id) then return new; end if;
  select i.status, i.reference_path, i.photo_skip_until into v_status, v_reference, v_skip
    from public.passenger_identity i where i.user_id = new.passenger_id;
  if (v_status = 'approved' and v_reference is not null) or v_skip > now() then
    return new;
  end if;
  raise exception 'Verifica tu identidad para pedir un viaje.'
    using errcode = 'P0001', hint = 'passenger_identity_required', detail = 'passenger_identity_required';
end $$;

-- Cierra el atajo: donde la verificación está encendida, la foto solo la pone el servidor.
select pg_temp.cambiar('passenger_set_profile_photo',
  '  if v_path = ''''',
  '  if public.passenger_identity_enabled_v1() then
    raise exception ''Cambia tu foto desde tu Perfil. Actualiza la app si no ves la opción.'';
  end if;
  if v_path = ''''');
alter policy passenger_profile_insert_self on storage.objects with check (
  bucket_id = 'passenger-profile' and (storage.foldername(name))[1] = auth.uid()::text
  and not public.passenger_identity_enabled_v1());
alter policy passenger_profile_update_self on storage.objects using (
  bucket_id = 'passenger-profile' and (storage.foldername(name))[1] = auth.uid()::text
  and not public.passenger_identity_enabled_v1())
with check (
  bucket_id = 'passenger-profile' and (storage.foldername(name))[1] = auth.uid()::text
  and not public.passenger_identity_enabled_v1());
alter policy passenger_profile_delete_self on storage.objects using (
  bucket_id = 'passenger-profile' and (storage.foldername(name))[1] = auth.uid()::text
  and not public.passenger_identity_enabled_v1());
