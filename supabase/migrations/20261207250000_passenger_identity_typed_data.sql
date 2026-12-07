-- Verificación del pasajero: el pasajero escribe el número de su carnet y la fecha de vencimiento, y el
-- servidor los compara con lo que se lee en la foto. Si no coinciden (o no se pueden leer) cuenta como un
-- intento fallido (sin revisión de administrador). Sin interruptor nuevo: cuelga del ya existente.
alter table public.passenger_identity
  add column if not exists typed_document_number text,
  add column if not exists typed_expiry_date date;

-- Compara el número escrito con el leído: iguales, o con un complemento de más (p. ej. «1A») en uno de los dos.
create or replace function public.passenger_identity_numbers_match_v1(p_typed text, p_read text)
returns boolean
language sql
immutable
set search_path = public
as $$
  with t as (select upper(regexp_replace(coalesce(p_typed, ''), '[^[:alnum:]]', '', 'g')) as v),
       r as (select upper(regexp_replace(coalesce(p_read, ''), '[^[:alnum:]]', '', 'g')) as v)
  select length(t.v) >= 5 and length(r.v) >= 5
     and (t.v = r.v
          or (length(r.v) > length(t.v) and left(r.v, length(t.v)) = t.v
              and substr(r.v, length(t.v) + 1) ~ '^[0-9]?[A-Z]$')
          or (length(t.v) > length(r.v) and left(t.v, length(r.v)) = r.v
              and substr(t.v, length(r.v) + 1) ~ '^[0-9]?[A-Z]$'))
  from t, r;
$$;

drop function if exists public.passenger_identity_submit_v1(text, text, text, text);
create or replace function public.passenger_identity_submit_v1(
  p_front text,
  p_back text,
  p_selfie text,
  p_consent_version text,
  p_document_number text default null,
  p_expiry_date date default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, storage
as $$
declare
  v_uid uuid := auth.uid();
  v_path text;
  v_lock jsonb;
  v_status text;
  v_number text := nullif(btrim(coalesce(p_document_number, '')), '');
begin
  if v_uid is null then
    raise exception 'No autenticado';
  end if;
  if not public.passenger_identity_enabled_v1() then
    return jsonb_build_object('ok', false, 'error', 'disabled');
  end if;
  v_lock := public.passenger_identity_lock_v1(v_uid);
  if v_lock->>'locked_until' is not null then
    return jsonb_build_object('ok', false, 'error', 'locked', 'locked_until', v_lock->'locked_until');
  end if;
  select status into v_status from public.passenger_identity where user_id = v_uid;
  if v_status = 'manual_review' then
    return jsonb_build_object('ok', false, 'error', 'in_review');
  end if;
  if nullif(btrim(coalesce(p_consent_version, '')), '') is null then
    raise exception 'Falta la aceptación';
  end if;
  if v_number is null or length(regexp_replace(v_number, '[^[:alnum:]]', '', 'g')) not between 5 and 20
     or p_expiry_date is null then
    return jsonb_build_object('ok', false, 'error', 'missing_data');
  end if;
  foreach v_path in array array[p_front, p_back, p_selfie] loop
    if v_path is null or btrim(v_path) = '' or split_part(v_path, '/', 1) <> v_uid::text or v_path like '%..%' then
      raise exception 'Ruta de foto inválida';
    end if;
    if not exists (
      select 1 from storage.objects o where o.bucket_id = 'passenger-verification' and o.name = v_path
    ) then
      raise exception 'La foto no se encontró';
    end if;
  end loop;
  if (
    select count(*) from public.passenger_identity_checks c
    where c.user_id = v_uid and c.kind = 'identity' and c.created_at >= now() - interval '24 hours'
  ) >= 6 then
    return jsonb_build_object('ok', false, 'error', 'daily_limit');
  end if;

  insert into public.passenger_identity as t (
    user_id, status, consent_at, consent_version, front_path, back_path, selfie_path,
    reasons, attempts, last_check_kind, typed_document_number, typed_expiry_date
  ) values (
    v_uid, 'pending', now(), left(btrim(p_consent_version), 40), p_front, p_back, p_selfie,
    '{}', 1, 'identity', left(v_number, 30), p_expiry_date
  )
  on conflict (user_id) do update set
    status = 'pending',
    consent_at = now(),
    consent_version = excluded.consent_version,
    front_path = excluded.front_path,
    back_path = excluded.back_path,
    selfie_path = excluded.selfie_path,
    reasons = '{}',
    attempts = t.attempts + 1,
    last_check_kind = 'identity',
    typed_document_number = excluded.typed_document_number,
    typed_expiry_date = excluded.typed_expiry_date,
    updated_at = now();

  insert into public.passenger_identity_checks (user_id, kind) values (v_uid, 'identity');
  return jsonb_build_object('ok', true);
end;
$$;
revoke all on function public.passenger_identity_submit_v1(text, text, text, text, text, date) from public, anon;
grant execute on function public.passenger_identity_submit_v1(text, text, text, text, text, date) to authenticated;

-- Comparación del número y del vencimiento escritos contra lo leído del carnet (solo la primera verificación).
create or replace function public.passenger_identity_apply_v1(
  p_user uuid,
  p_check uuid,
  p_kind text,
  p_result jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  s record;
  r public.passenger_identity%rowtype;
  v_today date := public.passenger_identity_today_v1();
  v_rd jsonb := coalesce(p_result->'read', '{}'::jsonb);
  v_face jsonb := coalesce(p_result->'face', '{}'::jsonb);
  v_face_status text := coalesce(v_face->>'status', 'unavailable');
  v_sim numeric := nullif(v_face->>'similarity', '')::numeric;
  v_live numeric := nullif(v_face->>'liveness', '')::numeric;
  v_live_ok boolean := case when v_face ? 'live' and jsonb_typeof(v_face->'live') = 'boolean' then (v_face->>'live')::boolean else null end;
  v_is_doc boolean := case when v_rd ? 'is_identity_document' and jsonb_typeof(v_rd->'is_identity_document') = 'boolean' then (v_rd->>'is_identity_document')::boolean else null end;
  v_country text := upper(nullif(btrim(coalesce(v_rd->>'country', '')), ''));
  v_expiry date;
  v_birth date;
  v_issue date;
  v_name text := nullif(btrim(coalesce(v_rd->>'full_name', '')), '');
  v_status text;
  v_reasons text[] := '{}';
  v_sim_min numeric;
  v_live_min numeric;
  v_face_ok boolean;
begin
  select * into s from public.app_settings where id = true;
  select * into r from public.passenger_identity where user_id = p_user;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'not_found');
  end if;
  v_sim_min := coalesce(s.auto_approval_face_similarity_min, 0.85);
  v_live_min := coalesce(s.auto_approval_face_liveness_min, 0.6);
  begin v_expiry := nullif(v_rd->>'expiry_date', '')::date; exception when others then v_expiry := null; end;
  begin v_birth := nullif(v_rd->>'birth_date', '')::date; exception when others then v_birth := null; end;
  begin v_issue := nullif(v_rd->>'issue_date', '')::date; exception when others then v_issue := null; end;
  if v_name is not null and (length(v_name) not between 5 and 120 or v_name !~ '^[[:alpha:]][[:alpha:] ''’-]*$') then
    v_name := null;
  end if;

  update public.passenger_identity_checks
     set status = case when v_face_status = 'error' then 'error' else 'done' end,
         calls_spent = coalesce(nullif(p_result->>'calls_spent', '')::integer, 0),
         similarity = v_sim, liveness = v_live,
         error = left(p_result->>'error', 120), finished_at = now()
   where id = p_check and user_id = p_user;

  v_face_ok := v_face_status = 'done' and v_sim is not null and v_sim >= v_sim_min
               and coalesce(v_live_ok, v_live >= v_live_min, false);

  if p_kind = 'selfie' then
    -- Selfie diaria contra la foto verificada. Si no se puede comparar, no se quita la verificación.
    if v_face_status = 'done' and v_sim is not null and not v_face_ok then
      update public.passenger_identity
         set status = 'manual_review', similarity = v_sim, liveness = v_live,
             reasons = array[case when coalesce(v_live_ok, true) then 'selfie_mismatch' else 'selfie_liveness_failed' end],
             updated_at = now()
       where user_id = p_user;
      return jsonb_build_object('ok', true, 'decision', 'manual_review');
    end if;
    update public.passenger_identity
       set similarity = coalesce(v_sim, similarity), liveness = coalesce(v_live, liveness),
           reasons = case when v_face_ok then '{}' else array['face_unavailable'] end,
           updated_at = now()
     where user_id = p_user;
    return jsonb_build_object('ok', true, 'decision', case when v_face_ok then 'approved' else 'unchanged' end);
  end if;

  -- Primera vez: carnet + selfie.
  if jsonb_typeof(v_rd) = 'object' and v_rd = '{}'::jsonb then
    v_status := 'manual_review'; v_reasons := array['reader_unavailable'];
  elsif v_is_doc is distinct from true then
    v_status := 'retry'; v_reasons := array['not_identity_document'];
  elsif v_rd ? 'country' and v_country in ('OTHER', 'CL') then
    v_status := 'retry'; v_reasons := array['not_bolivian'];
  elsif v_rd ? 'country' and v_country is distinct from 'BO' then
    v_status := 'manual_review'; v_reasons := array['country_unknown'];
  elsif v_expiry is not null and v_expiry < v_today then
    v_status := 'retry'; v_reasons := array['expired'];
  elsif r.typed_expiry_date is not null and v_expiry is null then
    v_status := 'retry'; v_reasons := array['expiry_unreadable'];
  elsif r.typed_expiry_date is not null and v_expiry is distinct from r.typed_expiry_date then
    v_status := 'retry'; v_reasons := array['expiry_mismatch'];
  elsif r.typed_document_number is not null and nullif(btrim(coalesce(v_rd->>'number', '')), '') is null then
    v_status := 'retry'; v_reasons := array['number_unreadable'];
  elsif r.typed_document_number is not null
        and not public.passenger_identity_numbers_match_v1(r.typed_document_number, v_rd->>'number') then
    v_status := 'retry'; v_reasons := array['number_mismatch'];
  elsif v_name is null then
    v_status := 'manual_review'; v_reasons := array['name_unreadable'];
  elsif v_face_ok then
    v_status := 'approved';
  elsif v_face_status = 'done' and v_sim is not null then
    v_status := 'manual_review';
    v_reasons := array[case when coalesce(v_live_ok, true) then 'face_mismatch' else 'liveness_failed' end];
  else
    v_status := 'manual_review'; v_reasons := array['face_unavailable'];
  end if;

  update public.passenger_identity
     set status = v_status,
         reasons = v_reasons,
         read_full_name = v_name,
         document_type = left(v_rd->>'document_type', 60),
         document_country = left(v_country, 10),
         document_number = left(v_rd->>'number', 40),
         birth_date = v_birth, issue_date = v_issue, expiry_date = v_expiry,
         is_identity_document = v_is_doc,
         similarity = v_sim, liveness = v_live,
         reference_path = case when v_status = 'approved' then selfie_path else reference_path end,
         verified_at = case when v_status = 'approved' then now() else verified_at end,
         last_selfie_on = case when v_status = 'approved' then v_today else last_selfie_on end,
         updated_at = now()
   where user_id = p_user;

  if v_status = 'approved' and v_name is not null then
    update public.users set full_name = v_name, updated_at = now() where id = p_user;
  end if;
  return jsonb_build_object('ok', true, 'decision', v_status);
end;
$$;
