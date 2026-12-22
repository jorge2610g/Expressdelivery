-- Foto del pasajero sin revisión (propietario, 2026-12-22): «que no lo deje pendiente».
-- * Si la foto no coincide con la de perfil, la persona toma otra. Al tercer intento, si es una persona real, esa
--   foto pasa a ser la de perfil y la referencia, y sigue. Nadie la revisa y no se bloquea a nadie.
-- * Un dibujo o una foto sin cara nunca queda como foto de perfil. Al tercer intento el viaje se puede pedir igual
--   (permiso de 30 minutos, sin guardar la foto) y se vuelve a pedir en el siguiente.
-- * Sin límite diario. Sigue el tope mensual de Luxand.
-- * passenger_identity_checks.decision guarda cada caso: replaced (tercer intento) y passed (siguió sin foto).
-- * Lo pendiente queda solo para los conductores.
-- No había ninguna foto pendiente al aplicarla.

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
  return jsonb_build_object('enabled', true, 'needs', v_need, 'has_reference', v_ref is not null);
end $$;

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

-- decision: approved, rejected (no_face, not_live, mismatch) o unavailable. replaced: aprobada por tercer intento.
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
  v_tries integer;
  v_replaced boolean := false;
  v_passed boolean := false;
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
    v_decision := 'rejected'; v_reason := 'mismatch';
  else
    v_decision := 'approved';
  end if;

  if v_decision = 'rejected' then
    -- Rechazos seguidos de este mismo pedido: se cuenta desde la última vez que pudo seguir.
    select 1 + count(*) into v_tries from public.passenger_identity_checks k
     where k.user_id = p_user and k.kind = c.kind and k.decision = 'rejected' and k.id <> c.id
       and k.created_at >= now() - interval '24 hours'
       and k.created_at > coalesce((select max(d.created_at) from public.passenger_identity_checks d
              where d.user_id = p_user and d.kind = c.kind and d.decision in ('approved', 'replaced', 'passed')), '-infinity');
    if v_tries >= 3 and v_reason = 'mismatch' then
      v_decision := 'approved'; v_replaced := true;
    elsif v_tries >= 3 and c.kind <> 'profile_photo' then
      v_passed := true;
    end if;
  end if;

  update public.passenger_identity_checks
     set status = case when v_decision = 'unavailable' then 'error' else 'done' end,
         decision = case when v_replaced then 'replaced' when v_passed then 'passed' else v_decision end, similarity = v_sim, liveness = v_live,
         calls_spent = coalesce(nullif(p_result->>'calls_spent', '')::integer, 0),
         error = left(coalesce(v_reason, p_result->>'error'), 120), finished_at = now()
   where id = p_check;

  if v_decision = 'approved' and c.kind = 'daily_photo' and not v_replaced then
    update public.passenger_identity set status = 'approved', reasons = '{}', similarity = v_sim, liveness = v_live,
      last_check_kind = c.kind, last_selfie_on = v_today, updated_at = now() where user_id = p_user;
    v_allowed := true;
  elsif v_decision = 'approved' then
    update public.passenger_identity set status = 'approved', reasons = '{}', similarity = v_sim, liveness = v_live,
      reference_path = p_path, selfie_path = p_path, verified_at = now(), last_check_kind = c.kind, last_selfie_on = v_today,
      photo_skip_until = null, updated_at = now() where user_id = p_user;
    v_allowed := true;
  elsif v_passed then
    update public.passenger_identity set photo_skip_until = now() + interval '30 minutes', updated_at = now()
     where user_id = p_user;
    v_allowed := true;
  elsif c.kind = 'daily_photo' and v_reason in ('mismatch', 'not_live') then
    update public.passenger_identity set status = 'retry', similarity = v_sim, liveness = v_live,
      reasons = array[case when v_reason = 'mismatch' then 'selfie_mismatch' else 'selfie_liveness_failed' end],
      last_check_kind = c.kind, updated_at = now() where user_id = p_user;
  elsif c.kind = 'daily_photo' and v_decision = 'unavailable' and r.status = 'approved' then
    -- Como antes: si el servicio falla, la selfie del día no corta el viaje de quien ya estaba verificado.
    update public.passenger_identity set last_selfie_on = v_today, updated_at = now() where user_id = p_user;
    v_allowed := true;
  elsif c.kind = 'daily_photo' and v_decision = 'unavailable' then
    update public.passenger_identity set photo_skip_until = now() + interval '30 minutes', updated_at = now()
     where user_id = p_user;
    v_allowed := true;
  elsif c.kind = 'first_photo' and v_decision = 'rejected' then
    update public.passenger_identity set photo_skip_until = null, updated_at = now() where user_id = p_user;
  end if;
  return jsonb_build_object('ok', true, 'kind', c.kind, 'decision', v_decision, 'reason', v_reason, 'allowed', v_allowed,
    'replaced', v_replaced, 'keep', v_decision = 'approved' and (c.kind <> 'daily_photo' or v_replaced));
end $$;

drop function if exists public.admin_passenger_photo_pending_v1(text);
drop function if exists public.admin_passenger_photo_review_v1(uuid, boolean, text);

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
  ' ''pending_photo_path'', r.pending_photo_path, ''pending_photo_at'', r.pending_photo_at,', '');

alter table public.passenger_identity drop column if exists pending_photo_path, drop column if exists pending_photo_at;
