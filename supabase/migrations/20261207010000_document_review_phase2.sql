-- Fase 2 «revisión de carnets y licencias de conductores». FUNCIÓN GRANDE pedida por el propietario.
-- * Dos interruptores del panel, APAGADOS por defecto:
--     doc_review_shadow_enabled  «Leer carnets y licencias de conductores (modo sombra)»
--     doc_review_enforce_enabled «Mandar duplicados a revisión» (solo vale si el de sombra está encendido)
-- * Solo cuentas de Prueba. Producción queda SIN EFECTO hasta que el propietario lo ordene:
--   app_settings.doc_review_production_enabled (false). No está en el panel; se enciende solo por orden.
-- * Un duplicado NUNCA se bloquea solo: se manda a revisión manual. Única regla de bloqueo: el conductor
--   no puede ponerse en línea mientras su NÚMERO (cédula o licencia, mismo tipo y país) esté repetido
--   en otra cuenta y un revisor no lo haya resuelto. Los demás motivos no bloquean nada.
-- * Todo falla hacia «abierto»: si Gemini falla, el conductor no se bloquea.
-- * No se guardan nombres ni números legibles: el número solo como huella HMAC (si existe el secreto).

alter table public.app_settings
  add column if not exists doc_review_shadow_enabled boolean not null default false,
  add column if not exists doc_review_enforce_enabled boolean not null default false,
  add column if not exists doc_review_production_enabled boolean not null default false,
  add column if not exists doc_review_monthly_cap integer not null default 300,
  add column if not exists doc_review_max_per_driver_day integer not null default 8,
  add column if not exists doc_review_max_attempts integer not null default 3;

-- Claves de interruptores del panel: se parte de la lista vigente (otras funciones pueden haberla
-- ampliado) y se agregan las dos nuevas.
do $$
declare v_keys text[]; v_sql text;
begin
  v_keys := public.app_feature_switch_keys_v1();
  select array(select distinct k from unnest(v_keys || array['doc_review_shadow_enabled', 'doc_review_enforce_enabled']) k order by k)
    into v_keys;
  v_sql := 'create or replace function public.app_feature_switch_keys_v1() returns text[] '
        || 'language sql immutable as $f$ select ' || quote_literal(v_keys::text) || '::text[] $f$';
  execute v_sql;
end $$;

-- ¿Puede esta cuenta entrar al mecanismo? null = sí; si no, el motivo.
create or replace function public.doc_review_access_v1(p_user uuid)
returns text
language plpgsql stable security definer set search_path to 'public' as $$
declare v_on boolean; v_prod boolean; v_env text;
begin
  if p_user is null then return 'not_allowed'; end if;
  select coalesce(doc_review_shadow_enabled, false), coalesce(doc_review_production_enabled, false)
    into v_on, v_prod from public.app_settings where id = true;
  if not coalesce(v_on, false) then return 'disabled'; end if;
  select environment into v_env from public.account_runtime_bindings where user_id = p_user;
  if v_env = 'preview' then return null; end if;
  if v_env = 'production' and coalesce(v_prod, false) then return null; end if;
  return 'not_allowed';
end $$;
revoke all on function public.doc_review_access_v1(uuid) from public, anon, authenticated;
grant execute on function public.doc_review_access_v1(uuid) to service_role;

-- ¿Se aplican de verdad las consecuencias (aviso al conductor y bloqueo de «en línea»)?
-- Exige modo sombra + modo revisión + cuenta habilitada.
create or replace function public.doc_review_enforced_v1(p_user uuid)
returns boolean
language plpgsql stable security definer set search_path to 'public' as $$
declare v_enf boolean;
begin
  if public.doc_review_access_v1(p_user) is not null then return false; end if;
  select coalesce(doc_review_enforce_enabled, false) into v_enf from public.app_settings where id = true;
  return coalesce(v_enf, false);
end $$;
revoke all on function public.doc_review_enforced_v1(uuid) from public, anon, authenticated;
grant execute on function public.doc_review_enforced_v1(uuid) to service_role;

-- Firma de un documento guardado: cambia si cambia la foto, el número o el vencimiento.
create or replace function public.doc_review_signature_v1(p_front text, p_number text, p_expires timestamptz)
returns text
language sql immutable set search_path to 'public' as $$
  select md5(coalesce(p_front, '') || '|' || coalesce(p_number, '') || '|' || coalesce(((p_expires at time zone 'UTC')::date)::text, ''))
$$;
revoke all on function public.doc_review_signature_v1(text, text, timestamptz) from public, anon, authenticated;
grant execute on function public.doc_review_signature_v1(text, text, timestamptz) to service_role;

-- ───────────── tablas ─────────────
create table if not exists public.document_review_jobs (
  id uuid primary key default gen_random_uuid(),
  driver_id uuid not null references public.users(id) on delete cascade,
  document_id uuid references public.driver_documents(id) on delete set null,
  kind text not null check (kind in ('identity_card', 'driver_license')),
  signature text not null,
  source text not null default 'submit' check (source in ('submit', 'backfill', 'retry')),
  status text not null default 'pending' check (status in ('pending', 'running', 'done', 'error')),
  attempts integer not null default 0,
  next_attempt_at timestamptz not null default now(),
  started_at timestamptz,
  finished_at timestamptz,
  error text,
  country text,
  read_document_type text,
  is_identity_document boolean,
  rut_valid boolean,
  matches_typed text check (matches_typed in ('coincide', 'revisar', 'no_coincide', 'sin_tecleado')),
  name_matches boolean,
  expired boolean,
  confidence jsonb,
  number_hmac text,
  model text,
  estimated_cost_usd numeric not null default 0,
  latency_ms integer,
  input_tokens integer,
  output_tokens integer,
  calls_spent integer not null default 0,
  created_at timestamptz not null default now(),
  created_by uuid,
  unique (document_id, signature)
);
create index if not exists document_review_jobs_due_idx
  on public.document_review_jobs(status, next_attempt_at);
create index if not exists document_review_jobs_driver_idx
  on public.document_review_jobs(driver_id, created_at desc);
create index if not exists document_review_jobs_created_idx
  on public.document_review_jobs(created_at desc);
alter table public.document_review_jobs enable row level security;
revoke all on public.document_review_jobs from public, anon, authenticated;
grant all on public.document_review_jobs to service_role;

create table if not exists public.document_review_cases (
  id uuid primary key default gen_random_uuid(),
  driver_id uuid not null references public.users(id) on delete cascade,
  document_id uuid references public.driver_documents(id) on delete set null,
  kind text not null check (kind in ('identity_card', 'driver_license')),
  signature text not null,
  job_id uuid references public.document_review_jobs(id) on delete set null,
  reasons text[] not null default '{}',
  blocks_online boolean not null default false,
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected', 'same_person')),
  linked_driver_id uuid references public.users(id) on delete set null,
  linked_count integer not null default 0,
  country text,
  number_hmac text,
  confidence jsonb,
  min_confidence numeric,
  resolved_by uuid,
  resolved_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (document_id, signature)
);
create index if not exists document_review_cases_status_idx
  on public.document_review_cases(status, created_at desc);
create index if not exists document_review_cases_driver_idx
  on public.document_review_cases(driver_id, status);
create index if not exists document_review_cases_hmac_idx
  on public.document_review_cases(number_hmac, kind) where number_hmac is not null;
alter table public.document_review_cases enable row level security;
revoke all on public.document_review_cases from public, anon, authenticated;
grant all on public.document_review_cases to service_role;

-- ───────────── cola: al guardarse un documento ─────────────
create or replace function public.document_review_enqueue_v1(p_document uuid, p_source text default 'submit', p_by uuid default null)
returns boolean
language plpgsql security definer set search_path to 'public' as $$
declare d public.driver_documents%rowtype; v_sig text; v_n integer;
begin
  select * into d from public.driver_documents where id = p_document;
  if not found or d.document_type not in ('identity_card', 'driver_license') or d.front_object_path is null then
    return false;
  end if;
  if public.doc_review_access_v1(d.driver_id) is not null then return false; end if;
  v_sig := public.doc_review_signature_v1(d.front_object_path, d.document_number, d.expires_at);
  insert into public.document_review_jobs(driver_id, document_id, kind, signature, source, created_by)
  values (d.driver_id, d.id, d.document_type, v_sig, p_source, p_by)
  on conflict (document_id, signature) do nothing;
  get diagnostics v_n = row_count;
  return v_n > 0;
end $$;
revoke all on function public.document_review_enqueue_v1(uuid, text, uuid) from public, anon, authenticated;
grant execute on function public.document_review_enqueue_v1(uuid, text, uuid) to service_role;

-- Nunca rompe el guardado del documento: cualquier error se ignora.
create or replace function public.trg_document_review_enqueue()
returns trigger
language plpgsql security definer set search_path to 'public' as $$
begin
  begin
    perform public.document_review_enqueue_v1(new.id, 'submit', null);
  exception when others then
    null;
  end;
  return new;
end $$;
revoke all on function public.trg_document_review_enqueue() from public, anon, authenticated;
drop trigger if exists trg_zz_document_review_enqueue on public.driver_documents;
create trigger trg_zz_document_review_enqueue
  after insert or update of front_object_path, document_number, expires_at on public.driver_documents
  for each row execute function public.trg_document_review_enqueue();

-- ───────────── lectura: reservar trabajos (servidor) ─────────────
-- Toma hasta p_limit trabajos vencidos, aplicando tope mensual y tope diario por conductor.
-- p_driver null = cualquiera (administrador). Un trabajo «running» abandonado se recupera a los 5 min.
create or replace function public.document_review_claim_v1(p_driver uuid, p_limit integer default 2)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare
  s record; j record; v_used integer; v_day integer; v_out jsonb := '[]'::jsonb; v_taken integer := 0;
  v_name text; v_typed record; v_capped boolean := false;
begin
  perform pg_advisory_xact_lock(hashtext('document_review_claim'));
  select * into s from public.app_settings where id = true;
  select coalesce(sum(case when status = 'running' then 1 else calls_spent end), 0)
    into v_used from public.document_review_jobs where created_at >= date_trunc('month', now())
      or started_at >= date_trunc('month', now());
  -- Trabajos abandonados que ya agotaron sus intentos: se cierran como «no se pudo leer».
  for j in
    select * from public.document_review_jobs
    where status = 'running' and started_at < now() - interval '5 minutes'
      and attempts >= coalesce(s.doc_review_max_attempts, 3)
    for update skip locked
  loop
    update public.document_review_jobs set status = 'error', error = 'abandoned', finished_at = now() where id = j.id;
    perform public.document_review_upsert_case_v1(j.id, array['unreadable'], null, 0, null, null, null);
  end loop;
  for j in
    select * from public.document_review_jobs
    where (status = 'pending' or (status = 'running' and started_at < now() - interval '5 minutes'))
      and attempts < coalesce(s.doc_review_max_attempts, 3)
      and next_attempt_at <= now()
      and (p_driver is null or driver_id = p_driver)
    order by created_at
    limit greatest(1, least(coalesce(p_limit, 2), 10))
    for update skip locked
  loop
    if public.doc_review_access_v1(j.driver_id) is not null then continue; end if;
    if v_used + v_taken + 1 > coalesce(s.doc_review_monthly_cap, 300) then v_capped := true; exit; end if;
    select coalesce(sum(case when status = 'running' then 1 else calls_spent end), 0) into v_day
      from public.document_review_jobs
      where driver_id = j.driver_id and started_at >= now() - interval '24 hours' and id <> j.id;
    if v_day >= coalesce(s.doc_review_max_per_driver_day, 8) then continue; end if;

    select d.document_number, d.expires_at, d.front_object_path into v_typed
      from public.driver_documents d where d.id = j.document_id;
    if v_typed.front_object_path is null then
      update public.document_review_jobs set status = 'error', error = 'missing_photos', finished_at = now()
        where id = j.id;
      continue;
    end if;
    select nullif(trim(full_name), '') into v_name from public.users where id = j.driver_id;
    update public.document_review_jobs
      set status = 'running', attempts = attempts + 1, started_at = now()
      where id = j.id;
    v_taken := v_taken + 1;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'job_id', j.id, 'driver_id', j.driver_id, 'kind', j.kind, 'front_path', v_typed.front_object_path,
      'typed_number', v_typed.document_number, 'typed_expires_at', v_typed.expires_at, 'full_name', v_name));
  end loop;
  return jsonb_build_object('jobs', v_out, 'capped', v_capped);
end $$;
revoke all on function public.document_review_claim_v1(uuid, integer) from public, anon, authenticated;
grant execute on function public.document_review_claim_v1(uuid, integer) to service_role;

-- ───────────── lectura: cerrar trabajos (servidor) ─────────────
-- Crea o actualiza el caso con los motivos. NO bloquea nada por sí mismo.
create or replace function public.document_review_upsert_case_v1(
  p_job uuid, p_reasons text[], p_linked uuid, p_linked_count integer, p_country text,
  p_hmac text, p_confidence jsonb)
returns void
language plpgsql security definer set search_path to 'public' as $$
declare j public.document_review_jobs%rowtype; v_min numeric;
begin
  select * into j from public.document_review_jobs where id = p_job;
  if not found or coalesce(array_length(p_reasons, 1), 0) = 0 then return; end if;
  select min(case when value ~ '^[0-9]+(\.[0-9]+)?$' then value::numeric end) into v_min
    from jsonb_each_text(coalesce(case when jsonb_typeof(p_confidence) = 'object' then p_confidence end, '{}'::jsonb))
    where (case when value ~ '^[0-9]+(\.[0-9]+)?$' then value::numeric end) > 0 and key in ('number', 'surnames', 'given_names', 'expiry_date');
  insert into public.document_review_cases(
    driver_id, document_id, kind, signature, job_id, reasons, blocks_online, linked_driver_id,
    linked_count, country, number_hmac, confidence, min_confidence)
  values (j.driver_id, j.document_id, j.kind, j.signature, j.id, p_reasons,
          'number_duplicate' = any(p_reasons), p_linked, coalesce(p_linked_count, 0), left(p_country, 10),
          nullif(left(p_hmac, 64), ''), case when jsonb_typeof(p_confidence) = 'object' then p_confidence end, v_min)
  on conflict (document_id, signature) do update set
    job_id = excluded.job_id,
    reasons = (select array(select distinct r from unnest(document_review_cases.reasons || excluded.reasons) r order by r)),
    blocks_online = document_review_cases.blocks_online or excluded.blocks_online,
    linked_driver_id = coalesce(excluded.linked_driver_id, document_review_cases.linked_driver_id),
    linked_count = greatest(document_review_cases.linked_count, excluded.linked_count),
    country = coalesce(excluded.country, document_review_cases.country),
    number_hmac = coalesce(excluded.number_hmac, document_review_cases.number_hmac),
    confidence = coalesce(excluded.confidence, document_review_cases.confidence),
    min_confidence = coalesce(excluded.min_confidence, document_review_cases.min_confidence),
    updated_at = now()
  where document_review_cases.status = 'pending';
end $$;
revoke all on function public.document_review_upsert_case_v1(uuid, text[], uuid, integer, text, text, jsonb) from public, anon, authenticated;
grant execute on function public.document_review_upsert_case_v1(uuid, text[], uuid, integer, text, text, jsonb) to service_role;

-- p_result trae solo valores normalizados y banderas (nunca nombres ni número completo):
--   status done|error, is_identity_document, country, document_type, core, number_hmac,
--   matches_typed, name_matches, expiry (AAAA-MM-DD, solo para decidir «vencido»), confidence, métricas.
create or replace function public.document_review_finish_v1(p_job uuid, p_result jsonb)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare
  j public.document_review_jobs%rowtype;
  v_core text := nullif(p_result->>'core', '');
  v_country text := p_result->>'country';
  v_hmac text := nullif(left(p_result->>'number_hmac', 64), '');
  v_reasons text[] := '{}';
  v_linked uuid; v_count integer := 0; v_expired boolean := null; v_expiry date;
  v_read_type text := p_result->>'document_type';
  v_is_doc boolean := coalesce((p_result->>'is_identity_document')::boolean, false);
  v_read_kind text;
begin
  select * into j from public.document_review_jobs where id = p_job and status = 'running';
  if not found then return jsonb_build_object('ok', false); end if;

  if not v_is_doc then
    v_reasons := array['not_a_document'];
  else
    v_read_kind := case when v_read_type = 'licencia_conducir' then 'driver_license'
                        when v_read_type in ('cedula_identidad', 'cedula_extranjero') then 'identity_card' end;
    if v_read_kind is not null and v_read_kind <> j.kind then
      v_reasons := v_reasons || 'wrong_document_type';
    end if;
    if v_core is null or length(v_core) < 5 then
      v_reasons := v_reasons || 'unreadable';
    else
      -- Duplicado exacto del número: mismo tipo, otro conductor, mismo país (si se sabe).
      -- Se excluyen las cuentas que un revisor ya aprobó o marcó como «misma persona» para este conductor.
      with hits as (
        select d.driver_id, max(d.updated_at) as seen
        from public.driver_documents d
        left join public.driver_profiles op on op.id = d.driver_id
        where d.driver_id <> j.driver_id
          and d.document_type = j.kind
          and d.document_number is not null
          and v_core = any(public.document_number_keys_v1(d.document_number, v_country))
          and (op.country_code is null or v_country not in ('BO', 'CL') or op.country_code = v_country)
        group by d.driver_id
        union
        select c.driver_id, max(c.updated_at)
        from public.document_review_cases c
        where v_hmac is not null and c.number_hmac = v_hmac and c.kind = j.kind and c.driver_id <> j.driver_id
        group by c.driver_id
      ), open_hits as (
        select h.driver_id, h.seen from hits h
        where not exists (
          select 1 from public.document_review_cases r
          where r.driver_id = j.driver_id and r.kind = j.kind
            and r.status in ('approved', 'same_person') and r.linked_driver_id = h.driver_id)
      )
      select (array_agg(driver_id order by seen desc))[1], count(*) into v_linked, v_count from open_hits;
      if v_count > 0 then v_reasons := v_reasons || 'number_duplicate'; end if;
    end if;
    if p_result->>'matches_typed' in ('no_coincide', 'revisar') then v_reasons := v_reasons || 'number_mismatch'; end if;
    if p_result->>'name_matches' = 'false' then v_reasons := v_reasons || 'name_mismatch'; end if;
    begin
      v_expiry := nullif(p_result->>'expiry', '')::date;
    exception when others then v_expiry := null;
    end;
    if v_expiry is not null then
      v_expired := v_expiry < current_date;
      if v_expired then v_reasons := v_reasons || 'expired'; end if;
    end if;
  end if;

  update public.document_review_jobs set
    status = 'done', finished_at = now(), error = null,
    country = left(v_country, 10), read_document_type = left(v_read_type, 30),
    is_identity_document = v_is_doc,
    rut_valid = (p_result->>'rut_valid')::boolean,
    matches_typed = case when p_result->>'matches_typed' in ('coincide', 'revisar', 'no_coincide', 'sin_tecleado')
                         then p_result->>'matches_typed' end,
    name_matches = (p_result->>'name_matches')::boolean,
    expired = v_expired,
    confidence = case when jsonb_typeof(p_result->'confidence') = 'object' then p_result->'confidence' end,
    number_hmac = v_hmac,
    model = left(p_result->>'model', 60),
    estimated_cost_usd = coalesce((p_result->>'estimated_cost_usd')::numeric, 0),
    latency_ms = (p_result->>'latency_ms')::integer,
    input_tokens = (p_result->>'input_tokens')::integer,
    output_tokens = (p_result->>'output_tokens')::integer,
    calls_spent = j.calls_spent + coalesce((p_result->>'calls_spent')::integer, 1)
  where id = p_job;

  perform public.document_review_upsert_case_v1(
    p_job, v_reasons, v_linked, v_count, v_country, v_hmac, p_result->'confidence');
  return jsonb_build_object('ok', true, 'reasons', to_jsonb(v_reasons), 'duplicates', v_count);
end $$;
revoke all on function public.document_review_finish_v1(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.document_review_finish_v1(uuid, jsonb) to service_role;

-- Fallo del lector (Gemini caído, ilegible, sin cuota): se reintenta con espera; al agotar los intentos
-- el caso queda «no se pudo leer». Esto NO bloquea al conductor.
create or replace function public.document_review_fail_v1(p_job uuid, p_error text, p_calls_spent integer default 0)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare j public.document_review_jobs%rowtype; s record; v_max integer; v_final boolean;
begin
  select * into j from public.document_review_jobs where id = p_job and status = 'running';
  if not found then return jsonb_build_object('ok', false); end if;
  select * into s from public.app_settings where id = true;
  v_max := coalesce(s.doc_review_max_attempts, 3);
  v_final := j.attempts >= v_max;
  update public.document_review_jobs set
    status = case when v_final then 'error' else 'pending' end,
    error = left(p_error, 60),
    finished_at = case when v_final then now() end,
    next_attempt_at = now() + make_interval(mins => case j.attempts when 1 then 15 else 60 end),
    calls_spent = j.calls_spent + greatest(coalesce(p_calls_spent, 0), 0)
  where id = p_job;
  if v_final then
    perform public.document_review_upsert_case_v1(p_job, array['unreadable'], null, 0, null, null, null);
  end if;
  return jsonb_build_object('ok', true, 'final', v_final);
end $$;
revoke all on function public.document_review_fail_v1(uuid, text, integer) from public, anon, authenticated;
grant execute on function public.document_review_fail_v1(uuid, text, integer) to service_role;

-- ───────────── guardia «no puede ponerse en línea» ─────────────
-- Solo con modo revisión encendido, cuenta habilitada, y un caso con NÚMERO repetido que un revisor aún
-- no resolvió (pendiente o «rechazado»: un rechazo mantiene el bloqueo; «aprobado» y «misma persona» lo quitan).
-- Solo corta la transición fuera de línea -> en línea hecha por el propio conductor. Quedan fuera:
-- service role, cron, panel admin (auth.uid() nulo o de otra cuenta) y conductores simulados.
-- El mensaje es neutro: no dice que es un duplicado ni revela datos de otra cuenta.
create or replace function public.guard_driver_document_review_online()
returns trigger
language plpgsql security definer set search_path to '' as $$
begin
  if new.online_status = 'online'
     and coalesce(old.online_status, 'offline') not in ('online', 'busy')
     and auth.uid() is not distinct from new.id
     and not exists (select 1 from auth.users a where a.id = new.id and a.email like 'sim-%@example.invalid')
     and public.doc_review_enforced_v1(new.id)
     and exists (select 1 from public.document_review_cases c
                 where c.driver_id = new.id and c.status in ('pending', 'rejected') and c.blocks_online) then
    raise exception 'Estamos revisando tus documentos. Te avisaremos cuando termine.'
      using errcode = 'P0001', hint = 'document_review_pending', detail = 'document_review_pending';
  end if;
  return new;
end $$;
revoke all on function public.guard_driver_document_review_online() from public, anon, authenticated;
-- zz_ la deja después de los guardas que reescriben online_status (cobertura, suspensión, suscripción...).
drop trigger if exists zz_document_review_online_guard on public.driver_profiles;
create trigger zz_document_review_online_guard
  before update of online_status on public.driver_profiles
  for each row execute function public.guard_driver_document_review_online();

-- ───────────── conductor: estado neutral y aviso de lectura ─────────────
create or replace function public.my_document_review_status_v1()
returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare v_uid uuid := auth.uid(); v_on boolean; v_enf boolean;
begin
  if v_uid is null then raise exception 'No autorizado'; end if;
  v_on := public.doc_review_access_v1(v_uid) is null;
  v_enf := v_on and public.doc_review_enforced_v1(v_uid);
  return jsonb_build_object(
    'enabled', v_on,
    'under_review', v_enf and exists (select 1 from public.document_review_cases c
                                      where c.driver_id = v_uid and c.status = 'pending'),
    'blocks_online', v_enf and exists (select 1 from public.document_review_cases c
                                       where c.driver_id = v_uid and c.status in ('pending', 'rejected') and c.blocks_online));
end $$;
revoke all on function public.my_document_review_status_v1() from public, anon;
grant execute on function public.my_document_review_status_v1() to authenticated;

-- ───────────── panel ─────────────
create or replace function public.document_review_admin_ok_v1(p_write boolean default false)
returns boolean
language plpgsql stable security definer set search_path to 'public' as $$
declare v_ctx jsonb; v_role text;
begin
  if auth.uid() is null or not public.is_admin() then return false; end if;
  v_ctx := public.admin_access_context();
  v_role := coalesce(v_ctx->>'role', '');
  if p_write then
    return v_role = 'super_admin' and coalesce((v_ctx->>'allow_preview')::boolean, false);
  end if;
  return v_role in ('super_admin', 'zone_monitor');
end $$;
revoke all on function public.document_review_admin_ok_v1(boolean) from public, anon;
grant execute on function public.document_review_admin_ok_v1(boolean) to authenticated;

create or replace function public.admin_document_review_overview_v1(p_status text default 'pending', p_limit integer default 100)
returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare
  v_ctx jsonb; s record; v_env text; v_enf boolean; v_used integer; v_cost numeric; v_pending integer;
  v_zone uuid; v_allow_prev boolean; v_allow_prod boolean;
begin
  if not public.document_review_admin_ok_v1(false) then raise exception 'No autorizado'; end if;
  v_ctx := public.admin_access_context();
  v_env := public.admin_current_runtime_environment();
  v_zone := nullif(v_ctx->>'zone_id', '')::uuid;
  v_allow_prev := coalesce((v_ctx->>'allow_preview')::boolean, false);
  v_allow_prod := coalesce((v_ctx->>'allow_production')::boolean, false);
  select * into s from public.app_settings where id = true;
  v_enf := coalesce(s.doc_review_shadow_enabled, false) and coalesce(s.doc_review_enforce_enabled, false);
  select coalesce(sum(case when status = 'running' then 1 else calls_spent end), 0), coalesce(sum(estimated_cost_usd), 0)
    into v_used, v_cost from public.document_review_jobs
    where created_at >= date_trunc('month', now()) or started_at >= date_trunc('month', now());
  select count(*) into v_pending from public.document_review_jobs j
    join public.account_runtime_bindings b on b.user_id = j.driver_id and b.environment = v_env
    where j.status = 'pending' and j.attempts < coalesce(s.doc_review_max_attempts, 3);
  return jsonb_build_object(
    'shadow_enabled', coalesce(s.doc_review_shadow_enabled, false),
    'enforce_enabled', v_enf,
    'monthly_cap', s.doc_review_monthly_cap,
    'reads_this_month', v_used,
    'cost_this_month_usd', v_cost,
    'pending_reads', v_pending,
    'counts', coalesce((
      select jsonb_object_agg(st, n) from (
        select c.status st, count(*) n from public.document_review_cases c
        join public.account_runtime_bindings b on b.user_id = c.driver_id and b.environment = v_env
        group by c.status) q), '{}'::jsonb),
    'cases', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
        select c.id, c.created_at, c.status, c.kind, c.reasons, c.blocks_online, c.country,
               c.min_confidence, c.linked_count,
               upper(left(replace(c.driver_id::text, '-', ''), 6)) as account_code,
               -- Terminación del número tecleado, solo para distinguir casos (nunca completo).
               nullif(right(regexp_replace(coalesce(d.document_number, ''), '[^0-9A-Za-z]', '', 'g'), 3), '') as number_tail,
               (c.blocks_online and c.status in ('pending', 'rejected') and v_enf) as is_blocking,
               case
                 when c.linked_driver_id is null then null
                 when lb.environment = 'preview' and v_allow_prev then
                   jsonb_build_object('code', upper(left(replace(c.linked_driver_id::text, '-', ''), 6)), 'environment', 'preview')
                 when lb.environment = 'production' and v_allow_prod then
                   jsonb_build_object('code', upper(left(replace(c.linked_driver_id::text, '-', ''), 6)), 'environment', 'production')
                 else jsonb_build_object('code', null, 'environment', coalesce(lb.environment, 'unknown'))
               end as linked
        from public.document_review_cases c
        join public.account_runtime_bindings b on b.user_id = c.driver_id and b.environment = v_env
        left join public.driver_profiles dp on dp.id = c.driver_id
        left join public.driver_documents d on d.id = c.document_id
        left join public.account_runtime_bindings lb on lb.user_id = c.linked_driver_id
        where (p_status is null or p_status = 'all' or c.status = p_status)
          and (v_zone is null or dp.zone_id = v_zone)
        order by c.created_at desc
        limit greatest(1, least(coalesce(p_limit, 100), 300))) x), '[]'::jsonb));
end $$;
revoke all on function public.admin_document_review_overview_v1(text, integer) from public, anon;
grant execute on function public.admin_document_review_overview_v1(text, integer) to authenticated;

create or replace function public.admin_document_review_resolve_v1(p_case uuid, p_status text)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare c public.document_review_cases%rowtype; v_env text;
begin
  if not public.document_review_admin_ok_v1(true) then raise exception 'No autorizado'; end if;
  if p_status not in ('approved', 'rejected', 'same_person') then raise exception 'Estado no válido'; end if;
  select * into c from public.document_review_cases where id = p_case for update;
  if not found then raise exception 'Caso no encontrado'; end if;
  select environment into v_env from public.account_runtime_bindings where user_id = c.driver_id;
  if v_env is distinct from public.admin_current_runtime_environment() then
    raise exception 'Caso fuera de tu entorno';
  end if;
  if c.status in ('approved', 'same_person') then raise exception 'Este caso ya fue resuelto'; end if;
  update public.document_review_cases
    set status = p_status, resolved_by = auth.uid(), resolved_at = now(), updated_at = now()
    where id = p_case;
  insert into public.admin_audit_log(admin_user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'document_review_resolve', 'document_review_cases', p_case::text,
          jsonb_build_object('status', p_status, 'kind', c.kind, 'reasons', to_jsonb(c.reasons),
                             'blocked_online', c.blocks_online));
  return jsonb_build_object('ok', true, 'status', p_status);
end $$;
revoke all on function public.admin_document_review_resolve_v1(uuid, text) from public, anon;
grant execute on function public.admin_document_review_resolve_v1(uuid, text) to authenticated;

-- Relectura de los carnets ya guardados (modo sombra). Solo conductores de Prueba. Producción queda
-- protegida: exige p_include_production = true Y app_settings.doc_review_production_enabled Y que quien
-- llama tenga acceso a Producción. Hoy ese interruptor está apagado, así que NO lee Producción.
create or replace function public.admin_document_review_backfill_v1(p_include_production boolean default false)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare
  v_ctx jsonb; s record; d record; v_new integer := 0; v_skipped_prod integer := 0; v_ok boolean;
  v_prod_ok boolean;
begin
  if not public.document_review_admin_ok_v1(true) then raise exception 'No autorizado'; end if;
  v_ctx := public.admin_access_context();
  select * into s from public.app_settings where id = true;
  if not coalesce(s.doc_review_shadow_enabled, false) then
    return jsonb_build_object('ok', false, 'error', 'disabled');
  end if;
  v_prod_ok := coalesce(p_include_production, false)
    and coalesce(s.doc_review_production_enabled, false)
    and coalesce((v_ctx->>'allow_production')::boolean, false);
  for d in
    select doc.id, b.environment
    from public.driver_documents doc
    join public.account_runtime_bindings b on b.user_id = doc.driver_id
    where doc.document_type in ('identity_card', 'driver_license') and doc.front_object_path is not null
      and b.environment in ('preview', 'production')
  loop
    if d.environment = 'production' and not v_prod_ok then
      v_skipped_prod := v_skipped_prod + 1;
      continue;
    end if;
    v_ok := public.document_review_enqueue_v1(d.id, 'backfill', auth.uid());
    if v_ok then v_new := v_new + 1; end if;
  end loop;
  insert into public.admin_audit_log(admin_user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'document_review_backfill', 'document_review_jobs', null,
          jsonb_build_object('queued', v_new, 'production_included', v_prod_ok));
  return jsonb_build_object('ok', true, 'queued', v_new, 'production_skipped', v_skipped_prod,
                            'production_included', v_prod_ok);
end $$;
revoke all on function public.admin_document_review_backfill_v1(boolean) from public, anon;
grant execute on function public.admin_document_review_backfill_v1(boolean) to authenticated;

-- Duplicados que ya existen entre números TECLEADOS, usando solo SQL (no se envía ninguna foto a nadie).
-- Crea casos solo para conductores de Prueba; el otro lado puede ser cualquier cuenta (solo se cuenta).
create or replace function public.admin_document_review_scan_typed_v1()
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare d record; v_linked uuid; v_count integer; v_made integer := 0; v_sig text; v_n integer;
begin
  if not public.document_review_admin_ok_v1(true) then raise exception 'No autorizado'; end if;
  if not exists (select 1 from public.app_settings where id = true and doc_review_shadow_enabled) then
    return jsonb_build_object('ok', false, 'error', 'disabled');
  end if;
  for d in
    select doc.id, doc.driver_id, doc.document_type, doc.document_number, doc.front_object_path, doc.expires_at,
           coalesce(dp.country_code, 'OTHER') as country
    from public.driver_documents doc
    join public.account_runtime_bindings b on b.user_id = doc.driver_id and b.environment = 'preview'
    left join public.driver_profiles dp on dp.id = doc.driver_id
    where doc.document_type in ('identity_card', 'driver_license')
      and doc.document_number is not null and doc.front_object_path is not null
  loop
    select (array_agg(o.driver_id order by o.updated_at desc))[1], count(distinct o.driver_id)
      into v_linked, v_count
      from public.driver_documents o
      left join public.driver_profiles op on op.id = o.driver_id
      where o.driver_id <> d.driver_id and o.document_type = d.document_type and o.document_number is not null
        and (op.country_code is null or d.country not in ('BO', 'CL') or op.country_code = d.country)
        and (public.document_number_keys_v1(d.document_number, d.country))[1]
            = any(public.document_number_keys_v1(o.document_number, d.country))
        and not exists (
          select 1 from public.document_review_cases r
          where r.driver_id = d.driver_id and r.kind = d.document_type
            and r.status in ('approved', 'same_person') and r.linked_driver_id = o.driver_id);
    if coalesce(v_count, 0) = 0 then continue; end if;
    v_sig := public.doc_review_signature_v1(d.front_object_path, d.document_number, d.expires_at);
    insert into public.document_review_cases(
      driver_id, document_id, kind, signature, reasons, blocks_online, linked_driver_id, linked_count, country)
    values (d.driver_id, d.id, d.document_type, v_sig, array['number_duplicate'], true, v_linked, v_count, d.country)
    on conflict (document_id, signature) do nothing;
    get diagnostics v_n = row_count;
    v_made := v_made + v_n;
  end loop;
  insert into public.admin_audit_log(admin_user_id, action, entity_type, entity_id, details)
  values (auth.uid(), 'document_review_scan_typed', 'document_review_cases', null, jsonb_build_object('created', v_made));
  return jsonb_build_object('ok', true, 'created', v_made);
end $$;
revoke all on function public.admin_document_review_scan_typed_v1() from public, anon;
grant execute on function public.admin_document_review_scan_typed_v1() to authenticated;
