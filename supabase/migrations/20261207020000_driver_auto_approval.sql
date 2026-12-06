-- Aprobación AUTOMÁTICA de conductores (FUNCIÓN GRANDE pedida por el propietario).
-- * Dos interruptores del panel, APAGADOS por defecto:
--     auto_approval_shadow_enabled «Aprobación automática de conductores (modo sombra)»
--     auto_approval_real_enabled   «Aprobación automática de conductores (modo real)»
--   El modo real exige el modo sombra encendido (si se apaga la sombra, el real se apaga solo).
-- * SOMBRA: el sistema decide y registra «habría aprobado / revisión manual»; la aprobación sigue
--   siendo de una persona. REAL: aprueba solo cuando TODO concuerda. NUNCA rechaza.
-- * Solo cuentas de Prueba (account_runtime_bindings.environment = 'preview'). Producción queda SIN
--   efecto aunque app_settings.doc_review_production_enabled se encienda: aquí se exige 'preview'.
--   Además hace falta que la lectura de documentos (doc_review_access_v1) esté habilitada.
-- * Todo se decide en el servidor. Ninguna función nueva es ejecutable por anon/authenticated,
--   salvo las de lectura del panel (que verifican rol de administración).
-- * El resultado de una aprobación automática es el MISMO que el de una persona (partes aprobadas,
--   documentos verificados, estado aprobado, aviso al conductor) y deja en el historial
--   origin = 'auto' (admin_user_id nulo = «Aprobación automática»).

-- ───────────── parámetros (estrictos por defecto) e interruptores ─────────────
alter table public.app_settings
  add column if not exists auto_approval_shadow_enabled boolean not null default false,
  add column if not exists auto_approval_real_enabled boolean not null default false,
  add column if not exists auto_approval_min_confidence numeric not null default 0.80,
  add column if not exists auto_approval_face_similarity_min numeric not null default 0.85,
  add column if not exists auto_approval_face_liveness_min numeric not null default 0.60,
  add column if not exists auto_approval_name_min_common integer not null default 3,
  add column if not exists auto_approval_name_min_ratio numeric not null default 0.80,
  -- Propios de la aprobación automática: NO usan los topes del piloto de Luxand.
  add column if not exists auto_approval_luxand_monthly_call_cap integer not null default 120,
  add column if not exists auto_approval_luxand_max_checks_driver_day integer not null default 3,
  add column if not exists auto_approval_luxand_min_gap_seconds integer not null default 15,
  add column if not exists auto_approval_luxand_max_attempts_per_photos integer not null default 2;

do $$
declare v_keys text[]; v_sql text;
begin
  v_keys := public.app_feature_switch_keys_v1();
  select array(select distinct k from unnest(v_keys || array['auto_approval_shadow_enabled', 'auto_approval_real_enabled']) k order by k)
    into v_keys;
  v_sql := 'create or replace function public.app_feature_switch_keys_v1() returns text[] '
        || 'language sql immutable as $f$ select ' || quote_literal(v_keys::text) || '::text[] $f$';
  execute v_sql;
end $$;

-- El modo real no puede estar encendido sin el modo sombra.
create or replace function public.trg_app_settings_auto_approval_modes()
returns trigger
language plpgsql set search_path to 'public' as $$
begin
  if coalesce(new.auto_approval_real_enabled, false) and not coalesce(new.auto_approval_shadow_enabled, false) then
    if coalesce(old.auto_approval_real_enabled, false) then
      new.auto_approval_real_enabled := false; -- se apagó la sombra: el real se apaga con ella
    else
      raise exception 'Primero enciende «Aprobación automática de conductores (modo sombra)».';
    end if;
  end if;
  return new;
end $$;
revoke all on function public.trg_app_settings_auto_approval_modes() from public, anon, authenticated;
drop trigger if exists trg_app_settings_auto_approval_modes on public.app_settings;
create trigger trg_app_settings_auto_approval_modes
  before update of auto_approval_shadow_enabled, auto_approval_real_enabled on public.app_settings
  for each row execute function public.trg_app_settings_auto_approval_modes();

-- ───────────── historial: acciones del sistema no tienen administrador ─────────────
alter table public.admin_audit_log alter column admin_user_id drop not null;
alter table public.driver_manual_identity_review_history alter column actor_id drop not null;

-- ───────────── nombres: huellas por palabra (nunca el nombre legible) ─────────────
alter table public.document_review_jobs add column if not exists name_token_hashes text[];

-- Solo mientras el trabajo está «running» (antes de cerrarlo): así nunca hay un trabajo «done» sin huellas
-- por una carrera con la evaluación.
create or replace function public.document_review_set_names_v1(p_job uuid, p_hashes text[])
returns boolean
language plpgsql security definer set search_path to 'public' as $$
declare v_n integer;
begin
  update public.document_review_jobs
     set name_token_hashes = (select array(select distinct h from unnest(p_hashes) h where h ~ '^[0-9a-f]{64}$' order by h))
   where id = p_job and status = 'running';
  get diagnostics v_n = row_count;
  return v_n > 0;
end $$;
revoke all on function public.document_review_set_names_v1(uuid, text[]) from public, anon, authenticated;
grant execute on function public.document_review_set_names_v1(uuid, text[]) to service_role;

-- ───────────── tablas ─────────────
create table if not exists public.driver_auto_approval_face_checks (
  id uuid primary key default gen_random_uuid(),
  driver_id uuid not null references public.users(id) on delete cascade,
  photos_signature text not null,
  status text not null default 'pending' check (status in ('pending', 'done', 'error')),
  created_at timestamptz not null default now(),
  finished_at timestamptz,
  liveness_live boolean,
  liveness_score numeric,
  similarity_score numeric,
  similarity_match boolean,
  document_face_found boolean,
  document_auto_cropped boolean,
  calls_reserved integer not null default 2,
  calls_spent integer not null default 0,
  error text,
  thresholds jsonb
);
create index if not exists driver_auto_approval_face_checks_driver_idx
  on public.driver_auto_approval_face_checks(driver_id, created_at desc);
create index if not exists driver_auto_approval_face_checks_sig_idx
  on public.driver_auto_approval_face_checks(driver_id, photos_signature);
alter table public.driver_auto_approval_face_checks enable row level security;
revoke all on public.driver_auto_approval_face_checks from public, anon, authenticated;
grant all on public.driver_auto_approval_face_checks to service_role;

create table if not exists public.driver_auto_approval_decisions (
  id uuid primary key default gen_random_uuid(),
  driver_id uuid not null references public.users(id) on delete cascade,
  mode text not null check (mode in ('shadow', 'real')),
  decision text not null check (decision in ('would_approve', 'manual_review', 'approved')),
  reasons text[] not null default '{}',
  scores jsonb not null default '{}'::jsonb,
  evidence_signature text not null,
  identity_job_id uuid references public.document_review_jobs(id) on delete set null,
  license_job_id uuid references public.document_review_jobs(id) on delete set null,
  face_check_id uuid references public.driver_auto_approval_face_checks(id) on delete set null,
  case_ids uuid[] not null default '{}',
  revisions integer not null default 1,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- Lo que hizo después una persona (para medir acierto): approved | rejected.
  human_outcome text check (human_outcome in ('approved', 'rejected')),
  human_outcome_at timestamptz,
  unique (driver_id, evidence_signature, mode)
);
create index if not exists driver_auto_approval_decisions_driver_idx
  on public.driver_auto_approval_decisions(driver_id, created_at desc);
create index if not exists driver_auto_approval_decisions_created_idx
  on public.driver_auto_approval_decisions(created_at desc);
alter table public.driver_auto_approval_decisions enable row level security;
revoke all on public.driver_auto_approval_decisions from public, anon, authenticated;
grant all on public.driver_auto_approval_decisions to service_role;

-- ───────────── acceso y modo ─────────────
-- null = habilitada; si no, el motivo. Prueba únicamente.
create or replace function public.driver_auto_approval_access_v1(p_driver uuid)
returns text
language plpgsql stable security definer set search_path to 'public' as $$
declare v_on boolean; v_env text;
begin
  if p_driver is null then return 'not_allowed'; end if;
  select coalesce(auto_approval_shadow_enabled, false) into v_on from public.app_settings where id = true;
  if not coalesce(v_on, false) then return 'disabled'; end if;
  select environment into v_env from public.account_runtime_bindings where user_id = p_driver;
  if v_env is distinct from 'preview' then return 'not_allowed'; end if;
  if public.doc_review_access_v1(p_driver) is not null then return 'reads_disabled'; end if;
  return null;
end $$;
revoke all on function public.driver_auto_approval_access_v1(uuid) from public, anon, authenticated;
grant execute on function public.driver_auto_approval_access_v1(uuid) to service_role;

create or replace function public.driver_auto_approval_mode_v1(p_driver uuid)
returns text
language plpgsql stable security definer set search_path to 'public' as $$
declare v_real boolean;
begin
  if public.driver_auto_approval_access_v1(p_driver) is not null then return null; end if;
  select coalesce(auto_approval_real_enabled, false) into v_real from public.app_settings where id = true;
  return case when coalesce(v_real, false) then 'real' else 'shadow' end;
end $$;
revoke all on function public.driver_auto_approval_mode_v1(uuid) from public, anon, authenticated;
grant execute on function public.driver_auto_approval_mode_v1(uuid) to service_role;

-- Clase de un requisito por su código.
create or replace function public.driver_auto_approval_code_kind_v1(p_code text)
returns text
language sql immutable set search_path to 'public' as $$
  select case
    when lower(coalesce(p_code, '')) in ('identity_card', 'national_id', 'id_card', 'identity', 'carnet', 'cedula', 'cédula') then 'identity'
    when lower(coalesce(p_code, '')) ~ '(licen|driving)' then 'license'
    when lower(coalesce(p_code, '')) ~ 'vehic' then 'vehicle'
    else 'other' end
$$;
revoke all on function public.driver_auto_approval_code_kind_v1(text) from public, anon, authenticated;
grant execute on function public.driver_auto_approval_code_kind_v1(text) to service_role;

-- ───────────── fotos para la verificación facial ─────────────
create or replace function public.driver_auto_approval_photos_v1(p_driver uuid)
returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare v_profile text; v_front text; v_ep text; v_ef text;
begin
  select nullif(trim(profile_photo_path), '') into v_profile from public.driver_profiles where id = p_driver;
  select nullif(trim(d.front_object_path), '') into v_front
    from public.driver_documents d join public.driver_document_requirements r on r.id = d.requirement_id
    where d.driver_id = p_driver and public.driver_auto_approval_code_kind_v1(r.code) = 'identity'
    order by d.updated_at desc nulls last limit 1;
  select metadata->>'eTag' into v_ep from storage.objects where bucket_id = 'driver-onboarding' and name = v_profile;
  select metadata->>'eTag' into v_ef from storage.objects where bucket_id = 'driver-onboarding' and name = v_front;
  return jsonb_build_object('profile_path', v_profile, 'front_path', v_front,
    'profile_etag', v_ep, 'front_etag', v_ef,
    'sig', case when v_profile is null or v_front is null or v_ep is null or v_ef is null then null
                else md5(v_profile || '|' || v_ep || '|' || v_front || '|' || v_ef) end);
end $$;
revoke all on function public.driver_auto_approval_photos_v1(uuid) from public, anon, authenticated;
grant execute on function public.driver_auto_approval_photos_v1(uuid) to service_role;

-- Reserva atómica de una verificación facial (2 llamadas a Luxand: vida + similitud).
-- Si ya existe una verificación terminada con las MISMAS fotos, se reutiliza (no se gasta nada).
create or replace function public.driver_auto_approval_face_reserve_v1(p_driver uuid)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare
  s record; v_ph jsonb; v_sig text; v_done uuid; v_used integer; v_day integer; v_last timestamptz;
  v_same integer; v_id uuid;
begin
  if public.driver_auto_approval_access_v1(p_driver) is not null then
    return jsonb_build_object('ok', false, 'error', 'not_allowed');
  end if;
  perform pg_advisory_xact_lock(hashtext('driver_auto_approval_face'));
  select * into s from public.app_settings where id = true;
  v_ph := public.driver_auto_approval_photos_v1(p_driver);
  v_sig := v_ph->>'sig';
  if v_sig is null then return jsonb_build_object('ok', false, 'error', 'missing_photos'); end if;
  if v_ph->>'profile_etag' = v_ph->>'front_etag' then return jsonb_build_object('ok', false, 'error', 'same_image'); end if;

  select id into v_done from public.driver_auto_approval_face_checks
    where driver_id = p_driver and photos_signature = v_sig and status = 'done'
    order by created_at desc limit 1;
  if v_done is not null then return jsonb_build_object('ok', true, 'reuse', true, 'id', v_done); end if;

  -- Intentos «pending» abandonados (más de 5 min) cuentan como gastados y ya no bloquean.
  update public.driver_auto_approval_face_checks
     set status = 'error', error = 'abandoned', calls_spent = greatest(calls_spent, calls_reserved), finished_at = now()
   where driver_id = p_driver and status = 'pending' and created_at < now() - interval '5 minutes';
  if exists (select 1 from public.driver_auto_approval_face_checks
             where driver_id = p_driver and status = 'pending') then
    return jsonb_build_object('ok', false, 'error', 'in_progress');
  end if;

  select count(*) into v_same from public.driver_auto_approval_face_checks
    where driver_id = p_driver and photos_signature = v_sig;
  if v_same >= coalesce(s.auto_approval_luxand_max_attempts_per_photos, 2) then
    return jsonb_build_object('ok', false, 'error', 'attempts');
  end if;
  select coalesce(sum(case when status = 'pending' then calls_reserved else calls_spent end), 0)
    into v_used from public.driver_auto_approval_face_checks where created_at >= date_trunc('month', now());
  if v_used + 2 > coalesce(s.auto_approval_luxand_monthly_call_cap, 120) then
    return jsonb_build_object('ok', false, 'error', 'monthly_cap');
  end if;
  select count(*), max(created_at) into v_day, v_last from public.driver_auto_approval_face_checks
    where driver_id = p_driver and created_at >= now() - interval '24 hours';
  if v_day >= coalesce(s.auto_approval_luxand_max_checks_driver_day, 3) then
    return jsonb_build_object('ok', false, 'error', 'daily_limit');
  end if;
  if v_last is not null and now() - v_last < make_interval(secs => coalesce(s.auto_approval_luxand_min_gap_seconds, 15)) then
    return jsonb_build_object('ok', false, 'error', 'too_soon');
  end if;

  insert into public.driver_auto_approval_face_checks(driver_id, photos_signature, calls_reserved, thresholds)
  values (p_driver, v_sig, 2, jsonb_build_object('similarity_min', s.auto_approval_face_similarity_min,
          'liveness_min', s.auto_approval_face_liveness_min))
  returning id into v_id;
  return jsonb_build_object('ok', true, 'reuse', false, 'id', v_id,
    'profile_path', v_ph->>'profile_path', 'front_path', v_ph->>'front_path',
    'similarity_min', s.auto_approval_face_similarity_min, 'liveness_min', s.auto_approval_face_liveness_min);
end $$;
revoke all on function public.driver_auto_approval_face_reserve_v1(uuid) from public, anon, authenticated;
grant execute on function public.driver_auto_approval_face_reserve_v1(uuid) to service_role;

-- ───────────── lectura de un documento: motivos y datos que faltan ─────────────
create or replace function public.driver_auto_approval_read_check_v1(p_doc uuid, p_kind text)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare
  d public.driver_documents%rowtype; s record; j public.document_review_jobs%rowtype;
  v_pref text := case p_kind when 'identity_card' then 'identity' else 'license' end;
  v_sig text; v_reasons text[] := '{}'; v_missing text[] := '{}'; v_min numeric; v_n integer;
  v_read_kind text; v_dups integer := 0; v_keys text[];
begin
  select * into d from public.driver_documents where id = p_doc;
  select * into s from public.app_settings where id = true;
  if not found or nullif(trim(coalesce(d.front_object_path, '')), '') is null
     or nullif(trim(coalesce(d.document_number, '')), '') is null then
    return jsonb_build_object('reasons', '[]'::jsonb, 'missing', to_jsonb(array[v_pref || '_incomplete']));
  end if;
  v_sig := public.doc_review_signature_v1(d.front_object_path, d.document_number, d.expires_at);
  select * into j from public.document_review_jobs
    where document_id = d.id and signature = v_sig and kind = p_kind order by created_at desc limit 1;
  if not found or j.status in ('pending', 'running') then
    return jsonb_build_object('reasons', '[]'::jsonb, 'missing', to_jsonb(array['read_' || v_pref]));
  end if;
  if j.status = 'error' then
    return jsonb_build_object('reasons', to_jsonb(array[v_pref || '_unreadable']), 'missing', '[]'::jsonb, 'job_id', j.id);
  end if;

  -- Lecturas anteriores a esta función no traen huellas del nombre: una sola relectura.
  if j.is_identity_document and j.name_token_hashes is null and j.calls_spent < 2 then
    update public.document_review_jobs
       set status = 'pending', attempts = 0, next_attempt_at = now(), finished_at = null, error = null
     where id = j.id and status = 'done';
    return jsonb_build_object('reasons', '[]'::jsonb, 'missing', to_jsonb(array['read_' || v_pref]), 'job_id', j.id);
  end if;

  if not coalesce(j.is_identity_document, false) then
    return jsonb_build_object('reasons', to_jsonb(array[v_pref || '_not_document']), 'missing', '[]'::jsonb, 'job_id', j.id);
  end if;
  v_read_kind := case j.read_document_type when 'licencia_conducir' then 'driver_license'
                   when 'cedula_identidad' then 'identity_card' when 'cedula_extranjero' then 'identity_card' end;
  if v_read_kind is distinct from p_kind then v_reasons := array_append(v_reasons, v_pref || '_wrong_type'); end if;
  if j.matches_typed is distinct from 'coincide' then v_reasons := array_append(v_reasons, v_pref || '_number_mismatch'); end if;
  if j.expired is null then v_reasons := array_append(v_reasons, v_pref || '_expiry_unknown');
  elsif j.expired then v_reasons := array_append(v_reasons, v_pref || '_expired'); end if;
  if j.rut_valid is false then v_reasons := array_append(v_reasons, v_pref || '_rut_invalid'); end if;

  -- Confianza mínima de los campos que deciden.
  select min(case when jsonb_typeof(j.confidence->k) = 'number' then (j.confidence->>k)::numeric end), count(*)
    into v_min, v_n
    from unnest(array['number', 'surnames', 'given_names', 'expiry_date', 'document_type']) k;
  if j.confidence is null or exists (
       select 1 from unnest(array['number', 'surnames', 'given_names', 'expiry_date', 'document_type']) k
       where jsonb_typeof(j.confidence->k) is distinct from 'number')
     or v_min < coalesce(s.auto_approval_min_confidence, 0.8) then
    v_reasons := array_append(v_reasons, v_pref || '_low_confidence');
  end if;

  -- Número repetido en otra cuenta (se vuelve a mirar ahora, no solo cuando se leyó).
  v_keys := public.document_number_keys_v1(d.document_number, j.country);
  select count(distinct o.driver_id) into v_dups
    from public.driver_documents o
    left join public.driver_profiles op on op.id = o.driver_id
    where o.driver_id <> d.driver_id and o.document_type = p_kind and o.document_number is not null
      and v_keys[1] is not null and v_keys[1] = any(public.document_number_keys_v1(o.document_number, j.country))
      and (op.country_code is null or j.country not in ('BO', 'CL') or op.country_code = j.country)
      and not exists (select 1 from public.document_review_cases r
                      where r.driver_id = d.driver_id and r.kind = p_kind
                        and r.status in ('approved', 'same_person') and r.linked_driver_id = o.driver_id);
  if v_dups = 0 and j.number_hmac is not null then
    select count(distinct c.driver_id) into v_dups from public.document_review_cases c
      where c.number_hmac = j.number_hmac and c.kind = p_kind and c.driver_id <> d.driver_id
        and not exists (select 1 from public.document_review_cases r
                        where r.driver_id = d.driver_id and r.kind = p_kind
                          and r.status in ('approved', 'same_person') and r.linked_driver_id = c.driver_id);
  end if;
  if v_dups > 0 then v_reasons := array_append(v_reasons, v_pref || '_number_duplicate'); end if;

  return jsonb_build_object('reasons', to_jsonb(v_reasons), 'missing', '[]'::jsonb, 'job_id', j.id,
    'min_confidence', v_min, 'hashes', to_jsonb(coalesce(j.name_token_hashes, '{}'::text[])));
end $$;
revoke all on function public.driver_auto_approval_read_check_v1(uuid, text) from public, anon, authenticated;
grant execute on function public.driver_auto_approval_read_check_v1(uuid, text) to service_role;

-- ───────────── aprobar (modo real): mismo resultado final que una persona ─────────────
-- Se llama SOLO desde la evaluación, con la cuenta y los documentos ya bloqueados.
create or replace function public.driver_auto_approval_apply_v1(p_driver uuid, p_decision uuid)
returns void
language plpgsql security definer set search_path to 'public' as $$
declare
  v_prof public.driver_profiles%rowtype; d record; v_parts jsonb; v_slot text; v_path text; v_entry jsonb;
  v_ver integer; v_old text; v_new_status text;
begin
  perform set_config('app.auto_approval', 'on', true);
  select * into v_prof from public.driver_profiles where id = p_driver for update;
  if v_prof.approval_status is distinct from 'pending' then raise exception 'not_pending'; end if;

  for d in
    select x.*, public.driver_auto_approval_code_kind_v1(r.code) as kind
    from public.driver_documents x join public.driver_document_requirements r on r.id = x.requirement_id
    where x.driver_id = p_driver and r.active
      and (r.country_code is null or upper(r.country_code) = upper(v_prof.country_code))
      and (r.zone_id is null or r.zone_id = v_prof.zone_id)
    for update of x
  loop
    v_parts := coalesce(d.review_parts, '{}'::jsonb);
    foreach v_slot in array array['front', 'back', 'selfie', 'profile'] loop
      v_path := case v_slot
        when 'front' then nullif(trim(coalesce(d.front_object_path, '')), '')
        when 'back' then nullif(trim(coalesce(d.back_object_path, '')), '')
        when 'selfie' then nullif(trim(coalesce(d.selfie_object_path, '')), '')
        else case when d.kind = 'identity' then nullif(trim(coalesce(v_prof.profile_photo_path, '')), '') end end;
      if v_path is null then continue; end if;
      v_entry := v_parts->v_slot;
      v_ver := coalesce((v_entry->>'version')::integer, 0) + 1;
      v_old := coalesce(v_entry->>'status', 'pending');
      v_parts := jsonb_set(v_parts, array[v_slot], jsonb_build_object(
        'status', 'approved', 'reason', null, 'path', v_path, 'version', v_ver,
        'reviewed_at', now(), 'reviewed_by', null, 'origin', 'auto'), true);
      if d.kind = 'identity' then
        insert into public.driver_manual_identity_review_history(
          document_id, actor_id, slot, from_status, to_status, from_version, to_version, reason, channel)
        values (d.id, null, v_slot, v_old, 'approved', v_ver - 1, v_ver, null, 'preview');
      end if;
    end loop;
    update public.driver_documents
       set review_parts = v_parts, reviewed_at = now(), reviewed_by = null, updated_at = now()
     where id = d.id
     returning status into v_new_status;
    -- Solo se exige «verificado» en los documentos de identidad y licencia (los demás se aceptan si llegaron).
    if d.kind in ('identity', 'license') and v_new_status is distinct from 'verified' then
      raise exception 'document_not_verified:%', d.kind;
    end if;
  end loop;

  -- Igual que la revisión humana del carné: la verificación manual más reciente queda verificada.
  update public.identity_verifications set
      status = 'verified', reviewed_by = null, reviewed_at = now(), updated_at = now(), completed_at = now()
   where id = (select i.id from public.identity_verifications i
                where i.user_id = p_driver and i.provider = 'express_manual' and i.subject_role = 'driver'
                order by i.created_at desc limit 1);

  update public.driver_profiles set approval_status = 'approved', updated_at = now() where id = p_driver;

  insert into public.notifications(user_id, title, body, type, channel)
  values (p_driver, 'Estado de conductor', 'Tu cuenta de conductor fue aprobada. Ya puedes ponerte en línea.',
          'driver_approval', 'preview');

  insert into public.admin_audit_log(admin_user_id, action, entity_type, entity_id, details)
  values (null, 'set_driver_approval', 'driver_profile', p_driver::text,
          jsonb_build_object('status', 'approved', 'origin', 'auto', 'source', 'auto_approval',
                             'decision_id', p_decision, 'environment', 'preview'));
  perform set_config('app.auto_approval', 'off', true);
end $$;
revoke all on function public.driver_auto_approval_apply_v1(uuid, uuid) from public, anon, authenticated;
grant execute on function public.driver_auto_approval_apply_v1(uuid, uuid) to service_role;

-- ───────────── evaluación ─────────────
-- p_face_unavailable = true: la verificación facial no se pudo hacer (Luxand caído, sin saldo, tope).
-- Devuelve status: not_enabled | not_pending | pending_data | needs_face | decided.
create or replace function public.driver_auto_approval_evaluate_v1(p_driver uuid, p_face_unavailable boolean default false)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare
  s record; v_mode text; v_prof public.driver_profiles%rowtype;
  v_reasons text[] := '{}'; v_missing text[] := '{}'; v_scores jsonb := '{}'::jsonb;
  v_idd public.driver_documents%rowtype; v_lic public.driver_documents%rowtype;
  v_ri jsonb; v_rl jsonb; v_ph jsonb; v_face public.driver_auto_approval_face_checks%rowtype;
  v_sig text; v_decision text; v_dec_id uuid; v_existing public.driver_auto_approval_decisions%rowtype;
  v_a text[]; v_b text[]; v_common integer; v_ratio numeric; v_case_ids uuid[] := '{}';
  r record; v_others text := ''; v_my_etags text[]; v_err text; v_final text;
begin
  perform pg_advisory_xact_lock(hashtext('driver_auto_approval'), hashtext(p_driver::text));
  v_mode := public.driver_auto_approval_mode_v1(p_driver);
  if v_mode is null then return jsonb_build_object('ok', true, 'status', 'not_enabled'); end if;
  select * into s from public.app_settings where id = true;
  select * into v_prof from public.driver_profiles where id = p_driver for update;
  if not found or v_prof.approval_status is distinct from 'pending' then
    return jsonb_build_object('ok', true, 'status', 'not_pending', 'mode', v_mode);
  end if;
  if nullif(trim(coalesce(v_prof.country_code, '')), '') is null then v_reasons := array_append(v_reasons, 'country_missing'); end if;

  select x.* into v_idd from public.driver_documents x join public.driver_document_requirements r on r.id = x.requirement_id
    where x.driver_id = p_driver and public.driver_auto_approval_code_kind_v1(r.code) = 'identity'
    order by x.updated_at desc nulls last limit 1 for update of x;
  select x.* into v_lic from public.driver_documents x join public.driver_document_requirements r on r.id = x.requirement_id
    where x.driver_id = p_driver and public.driver_auto_approval_code_kind_v1(r.code) = 'license'
    order by x.updated_at desc nulls last limit 1 for update of x;

  -- 1) y 2) Carné y licencia.
  if v_idd.id is null then v_missing := array_append(v_missing, 'identity_document');
  else
    v_ri := public.driver_auto_approval_read_check_v1(v_idd.id, 'identity_card');
    v_reasons := v_reasons || coalesce(array(select jsonb_array_elements_text(v_ri->'reasons')), '{}');
    v_missing := v_missing || coalesce(array(select jsonb_array_elements_text(v_ri->'missing')), '{}');
  end if;
  if v_lic.id is null then v_missing := array_append(v_missing, 'license_document');
  else
    v_rl := public.driver_auto_approval_read_check_v1(v_lic.id, 'driver_license');
    v_reasons := v_reasons || coalesce(array(select jsonb_array_elements_text(v_rl->'reasons')), '{}');
    v_missing := v_missing || coalesce(array(select jsonb_array_elements_text(v_rl->'missing')), '{}');
  end if;
  v_scores := jsonb_build_object(
    'identity_min_confidence', v_ri->'min_confidence', 'license_min_confidence', v_rl->'min_confidence');

  -- 3) Nombre del carné = nombre de la licencia (palabras en huella; sin acentos, mayúsculas ni orden).
  if v_ri ? 'hashes' and v_rl ? 'hashes' and (v_ri->'reasons') = '[]'::jsonb and (v_rl->'reasons') = '[]'::jsonb then
    select coalesce(array(select jsonb_array_elements_text(v_ri->'hashes')), '{}'),
           coalesce(array(select jsonb_array_elements_text(v_rl->'hashes')), '{}') into v_a, v_b;
    if coalesce(array_length(v_a, 1), 0) = 0 or coalesce(array_length(v_b, 1), 0) = 0 then
      v_reasons := array_append(v_reasons, 'names_unreadable');
    else
      select count(*) into v_common from unnest(v_a) x where x = any(v_b);
      v_ratio := v_common::numeric / least(array_length(v_a, 1), array_length(v_b, 1));
      v_scores := v_scores || jsonb_build_object('name_common_words', v_common, 'name_ratio', round(v_ratio, 2));
      if v_common < coalesce(s.auto_approval_name_min_common, 3) or v_ratio < coalesce(s.auto_approval_name_min_ratio, 0.8) then
        v_reasons := array_append(v_reasons, 'names_differ');
      end if;
    end if;
  end if;

  -- 5) Otros requisitos de la zona: ya enviados (el vehículo no bloquea y no se valida).
  for r in
    select q.id, q.code, q.require_number, q.require_front, q.require_back, q.require_selfie
    from public.driver_document_requirements q
    where q.active and q.required
      and (q.country_code is null or upper(q.country_code) = upper(coalesce(v_prof.country_code, '')))
      and (q.zone_id is null or q.zone_id = v_prof.zone_id)
      and public.driver_auto_approval_code_kind_v1(q.code) = 'other'
  loop
    if not exists (select 1 from public.driver_documents o
                   where o.driver_id = p_driver and o.requirement_id = r.id
                     and (not r.require_number or nullif(trim(coalesce(o.document_number, '')), '') is not null)
                     and (not r.require_front or nullif(trim(coalesce(o.front_object_path, '')), '') is not null)
                     and (not r.require_back or nullif(trim(coalesce(o.back_object_path, '')), '') is not null)
                     and (not r.require_selfie or nullif(trim(coalesce(o.selfie_object_path, '')), '') is not null)) then
      v_missing := array_append(v_missing, 'document_' || lower(r.code));
    end if;
  end loop;

  -- 7) Casos abiertos con bloqueo o foto repetida en otra cuenta.
  select coalesce(array_agg(c.id), '{}') into v_case_ids from public.document_review_cases c
    where c.driver_id = p_driver and c.blocks_online and c.status in ('pending', 'rejected');
  if array_length(v_case_ids, 1) > 0 then v_reasons := array_append(v_reasons, 'open_blocking_case'); end if;

  v_ph := public.driver_auto_approval_photos_v1(p_driver);
  if v_ph->>'profile_path' is null then v_missing := array_append(v_missing, 'profile_photo'); end if;
  if v_ph->>'profile_etag' is not null and v_ph->>'front_etag' is not null then
    if v_ph->>'profile_etag' = v_ph->>'front_etag' then v_reasons := array_append(v_reasons, 'face_same_image'); end if;
    v_my_etags := array[v_ph->>'profile_etag', v_ph->>'front_etag'];
    if exists (
      select 1 from storage.objects so
      join (select profile_photo_path as p from public.driver_profiles where id <> p_driver and profile_photo_path is not null
            union all select front_object_path from public.driver_documents where driver_id <> p_driver
            union all select back_object_path from public.driver_documents where driver_id <> p_driver
            union all select selfie_object_path from public.driver_documents where driver_id <> p_driver) x on x.p = so.name
      where so.bucket_id = 'driver-onboarding' and so.metadata->>'eTag' = any(v_my_etags)) then
      v_reasons := array_append(v_reasons, 'duplicate_image');
    end if;
  end if;

  -- 4) Foto de perfil: vida y parecido con la foto del carné (solo si lo demás va bien).
  if array_length(v_reasons, 1) is null and array_length(v_missing, 1) is null then
    if v_ph->>'sig' is null then
      v_reasons := array_append(v_reasons, 'face_unavailable');
    else
      select * into v_face from public.driver_auto_approval_face_checks
        where driver_id = p_driver and photos_signature = v_ph->>'sig' and status = 'done'
        order by created_at desc limit 1;
      if not found then
        if p_face_unavailable then v_reasons := array_append(v_reasons, 'face_unavailable');
        else return jsonb_build_object('ok', true, 'status', 'needs_face', 'mode', v_mode); end if;
      else
        v_scores := v_scores || jsonb_build_object('face_similarity', v_face.similarity_score,
          'face_liveness', v_face.liveness_score, 'face_is_live', v_face.liveness_live);
        if v_face.document_face_found is false then v_reasons := array_append(v_reasons, 'face_no_face_in_document');
        elsif v_face.similarity_score is null or v_face.liveness_live is null then v_reasons := array_append(v_reasons, 'face_unavailable');
        else
          if v_face.liveness_live is not true or coalesce(v_face.liveness_score, 1) < coalesce(s.auto_approval_face_liveness_min, 0.6) then
            v_reasons := array_append(v_reasons, 'face_not_live');
          end if;
          if v_face.similarity_score < coalesce(s.auto_approval_face_similarity_min, 0.85) then
            v_reasons := array_append(v_reasons, 'face_low_similarity');
          end if;
        end if;
      end if;
    end if;
  end if;

  v_reasons := (select coalesce(array_agg(distinct x order by x), '{}') from unnest(v_reasons) x);
  if array_length(v_reasons, 1) is null and array_length(v_missing, 1) is not null then
    return jsonb_build_object('ok', true, 'status', 'pending_data', 'mode', v_mode, 'missing', to_jsonb(v_missing));
  end if;

  -- Huella de la evidencia: si cambia cualquier foto, número o vencimiento, es otra decisión.
  select coalesce(string_agg(coalesce(o.requirement_id::text, '') || ':' || coalesce(o.front_object_path, '') || ':' ||
           coalesce(o.back_object_path, '') || ':' || coalesce(o.selfie_object_path, '') || ':' ||
           coalesce(o.document_number, '') || ':' || coalesce(o.expires_at::text, ''), '|' order by o.id), '')
    into v_others from public.driver_documents o where o.driver_id = p_driver;
  v_sig := md5(v_others || '#' || coalesce(v_ph->>'sig', coalesce(v_prof.profile_photo_path, '')));

  v_decision := case when array_length(v_reasons, 1) is null then (case v_mode when 'real' then 'approved' else 'would_approve' end)
                     else 'manual_review' end;
  v_scores := v_scores || jsonb_build_object('face_check_id', v_face.id);

  select * into v_existing from public.driver_auto_approval_decisions
    where driver_id = p_driver and evidence_signature = v_sig and mode = v_mode for update;
  if found and v_existing.decision = 'approved' then
    return jsonb_build_object('ok', true, 'status', 'decided', 'mode', v_mode, 'decision', 'approved',
                              'decision_id', v_existing.id, 'reasons', '[]'::jsonb);
  end if;
  if found and v_existing.human_outcome is not null then
    return jsonb_build_object('ok', true, 'status', 'decided', 'mode', v_mode, 'decision', v_existing.decision,
                              'decision_id', v_existing.id, 'reasons', to_jsonb(v_existing.reasons));
  end if;

  if found then
    update public.driver_auto_approval_decisions set
      decision = case when v_decision = 'approved' then 'manual_review' else v_decision end,
      reasons = v_reasons, scores = v_scores, case_ids = v_case_ids,
      identity_job_id = nullif(v_ri->>'job_id', '')::uuid, license_job_id = nullif(v_rl->>'job_id', '')::uuid,
      face_check_id = v_face.id, revisions = revisions + 1, updated_at = now()
     where id = v_existing.id returning id into v_dec_id;
  else
    insert into public.driver_auto_approval_decisions(driver_id, mode, decision, reasons, scores, evidence_signature,
        identity_job_id, license_job_id, face_check_id, case_ids)
    values (p_driver, v_mode, case when v_decision = 'approved' then 'manual_review' else v_decision end,
        v_reasons, v_scores, v_sig, nullif(v_ri->>'job_id', '')::uuid, nullif(v_rl->>'job_id', '')::uuid,
        v_face.id, v_case_ids)
    returning id into v_dec_id;
  end if;
  v_final := case when v_decision = 'approved' then 'manual_review' else v_decision end;

  if v_decision = 'approved' then
    begin
      perform public.driver_auto_approval_apply_v1(p_driver, v_dec_id);
      update public.driver_auto_approval_decisions set decision = 'approved', updated_at = now() where id = v_dec_id;
      v_final := 'approved';
    exception when others then
      get stacked diagnostics v_err = message_text;
      update public.driver_auto_approval_decisions
         set decision = 'manual_review', reasons = array['approval_failed'],
             scores = scores || jsonb_build_object('error', left(v_err, 120)), updated_at = now()
       where id = v_dec_id;
      v_reasons := array['approval_failed'];
    end;
  end if;

  return jsonb_build_object('ok', true, 'status', 'decided', 'mode', v_mode, 'decision', v_final,
                            'decision_id', v_dec_id, 'reasons', to_jsonb(v_reasons));
end $$;
revoke all on function public.driver_auto_approval_evaluate_v1(uuid, boolean) from public, anon, authenticated;
grant execute on function public.driver_auto_approval_evaluate_v1(uuid, boolean) to service_role;

-- Conductores de Prueba que esperan una decisión (para «Leer pendientes ahora»). De a pocos.
create or replace function public.driver_auto_approval_candidates_v1(p_limit integer default 3)
returns uuid[]
language sql stable security definer set search_path to 'public' as $$
  select coalesce(array_agg(x.id), '{}') from (
    select dp.id from public.driver_profiles dp
    join public.account_runtime_bindings b on b.user_id = dp.id and b.environment = 'preview'
    where dp.approval_status = 'pending'
      and public.driver_auto_approval_access_v1(dp.id) is null
      and exists (select 1 from public.driver_documents d where d.driver_id = dp.id)
      and not exists (select 1 from public.driver_auto_approval_decisions q
                      where q.driver_id = dp.id and q.created_at > now() - interval '10 minutes')
    order by dp.updated_at desc
    limit greatest(1, least(coalesce(p_limit, 3), 10))) x
$$;
revoke all on function public.driver_auto_approval_candidates_v1(integer) from public, anon, authenticated;
grant execute on function public.driver_auto_approval_candidates_v1(integer) to service_role;

-- ───────────── lo que hizo después una persona ─────────────
create or replace function public.trg_driver_auto_approval_outcome()
returns trigger
language plpgsql security definer set search_path to 'public' as $$
begin
  begin
    if coalesce(current_setting('app.auto_approval', true), '') = 'on' then return new; end if;
    if new.approval_status in ('approved', 'rejected', 'suspended') then
      update public.driver_auto_approval_decisions
         set human_outcome = case when new.approval_status = 'approved' then 'approved' else 'rejected' end,
             human_outcome_at = now()
       where driver_id = new.id and human_outcome is null;
    end if;
  exception when others then
    null;
  end;
  return new;
end $$;
revoke all on function public.trg_driver_auto_approval_outcome() from public, anon, authenticated;
drop trigger if exists zz_driver_auto_approval_outcome on public.driver_profiles;
create trigger zz_driver_auto_approval_outcome
  after update of approval_status on public.driver_profiles
  for each row when (old.approval_status is distinct from new.approval_status)
  execute function public.trg_driver_auto_approval_outcome();

-- ───────────── panel (solo lectura; verifica rol) ─────────────
create or replace function public.admin_auto_approval_overview_v1(p_mode text default null, p_limit integer default 100)
returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare v_env text; s record; v_zone uuid; v_calls integer;
begin
  if not public.document_review_admin_ok_v1(false) then raise exception 'No autorizado'; end if;
  v_env := public.admin_current_runtime_environment();
  v_zone := nullif(public.admin_access_context()->>'zone_id', '')::uuid;
  select * into s from public.app_settings where id = true;
  select coalesce(sum(case when status = 'pending' then calls_reserved else calls_spent end), 0) into v_calls
    from public.driver_auto_approval_face_checks where created_at >= date_trunc('month', now());
  return jsonb_build_object(
    'shadow_enabled', coalesce(s.auto_approval_shadow_enabled, false),
    'real_enabled', coalesce(s.auto_approval_shadow_enabled, false) and coalesce(s.auto_approval_real_enabled, false),
    'luxand_calls_this_month', v_calls,
    'luxand_monthly_cap', s.auto_approval_luxand_monthly_call_cap,
    'metrics', (
      select jsonb_build_object(
        'total', count(*),
        'would_approve', count(*) filter (where decision = 'would_approve'),
        'would_approve_agreed', count(*) filter (where decision = 'would_approve' and human_outcome = 'approved'),
        'would_approve_disagreed', count(*) filter (where decision = 'would_approve' and human_outcome = 'rejected'),
        'would_approve_open', count(*) filter (where decision = 'would_approve' and human_outcome is null),
        'manual_review', count(*) filter (where decision = 'manual_review'),
        'manual_review_person_approved', count(*) filter (where decision = 'manual_review' and human_outcome = 'approved'),
        'manual_review_person_rejected', count(*) filter (where decision = 'manual_review' and human_outcome = 'rejected'),
        'manual_review_open', count(*) filter (where decision = 'manual_review' and human_outcome is null),
        'approved_auto', count(*) filter (where decision = 'approved'),
        'approved_auto_reversed', count(*) filter (where decision = 'approved' and human_outcome = 'rejected'))
      from public.driver_auto_approval_decisions q
      join public.account_runtime_bindings b on b.user_id = q.driver_id and b.environment = v_env
      where p_mode is null or p_mode = 'all' or q.mode = p_mode),
    'waiting_for_data', (
      select count(*) from public.driver_profiles dp
      join public.account_runtime_bindings b on b.user_id = dp.id and b.environment = v_env
      where dp.approval_status = 'pending'
        and not exists (select 1 from public.driver_auto_approval_decisions q where q.driver_id = dp.id)),
    'decisions', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
        select q.id, q.created_at, q.mode, q.decision, q.reasons, q.human_outcome, q.human_outcome_at, q.revisions,
               upper(left(replace(q.driver_id::text, '-', ''), 6)) as account_code,
               q.scores->'face_similarity' as face_similarity, q.scores->'face_liveness' as face_liveness,
               q.scores->'identity_min_confidence' as identity_confidence,
               q.scores->'license_min_confidence' as license_confidence,
               q.scores->'name_ratio' as name_ratio
        from public.driver_auto_approval_decisions q
        join public.account_runtime_bindings b on b.user_id = q.driver_id and b.environment = v_env
        left join public.driver_profiles dp on dp.id = q.driver_id
        where (p_mode is null or p_mode = 'all' or q.mode = p_mode)
          and (v_zone is null or dp.zone_id = v_zone)
        order by q.created_at desc
        limit greatest(1, least(coalesce(p_limit, 100), 300))) x), '[]'::jsonb));
end $$;
revoke all on function public.admin_auto_approval_overview_v1(text, integer) from public, anon;
grant execute on function public.admin_auto_approval_overview_v1(text, integer) to authenticated;

-- Insignia de la ficha del conductor.
create or replace function public.admin_driver_auto_approval_badge_v1(p_driver uuid)
returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare q record; v_env text;
begin
  if not public.document_review_admin_ok_v1(false) then raise exception 'No autorizado'; end if;
  v_env := public.admin_current_runtime_environment();
  if exists (select 1 from public.account_runtime_bindings b where b.user_id = p_driver and b.environment is distinct from v_env) then
    return null;
  end if;
  select * into q from public.driver_auto_approval_decisions where driver_id = p_driver order by updated_at desc limit 1;
  if not found then return null; end if;
  return jsonb_build_object('mode', q.mode, 'decision', q.decision, 'reasons', to_jsonb(q.reasons),
    'face_similarity', q.scores->'face_similarity', 'human_outcome', q.human_outcome, 'at', q.updated_at);
end $$;
revoke all on function public.admin_driver_auto_approval_badge_v1(uuid) from public, anon;
grant execute on function public.admin_driver_auto_approval_badge_v1(uuid) to authenticated;
