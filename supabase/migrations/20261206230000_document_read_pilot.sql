-- Piloto «lectura del carnet» (Fase 1, solo medición). Es parte del piloto facial que ya existe:
-- NO crea interruptor nuevo; usa app_settings.luxand_face_pilot_enabled. Solo cuentas de Prueba.
-- No cambia ningún registro real: no escribe en driver_documents ni toca aprobaciones o estados.
-- El número del carnet solo se guarda como huella HMAC-SHA256 con secreto de servidor
-- (DOCUMENT_HASH_PEPPER); sin secreto la huella queda en null. Los datos leídos legibles se
-- devuelven solo a quien probó y no se guardan en claro.

-- Límites propios (siguen el patrón luxand_pilot_*; no cambian los del piloto facial).
alter table public.app_settings
  add column if not exists luxand_pilot_doc_read_max_per_user_day integer not null default 10,
  add column if not exists luxand_pilot_doc_read_monthly_cap integer not null default 150,
  add column if not exists luxand_pilot_doc_read_min_gap_seconds integer not null default 10;

create table if not exists public.document_read_pilot_results (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete cascade,
  requested_by uuid,
  source text not null check (source in ('upload', 'stored')),
  created_at timestamptz not null default now(),
  finished_at timestamptz,
  status text not null default 'pending' check (status in ('pending', 'done', 'error')),
  error text,
  country text,
  document_type text,
  field_confidence jsonb,
  rut_valid boolean,
  matches_typed text check (matches_typed in ('coincide', 'revisar', 'no_coincide', 'sin_tecleado')),
  name_matches boolean,
  expiry_matches boolean,
  number_exists_elsewhere boolean,
  other_accounts_count integer,
  number_hmac text,
  model text,
  estimated_cost_usd numeric,
  latency_ms integer,
  input_tokens integer,
  output_tokens integer,
  calls_reserved integer not null default 1,
  calls_spent integer not null default 0
);
create index if not exists document_read_pilot_results_user_idx
  on public.document_read_pilot_results(user_id, created_at desc);
create index if not exists document_read_pilot_results_created_idx
  on public.document_read_pilot_results(created_at desc);
alter table public.document_read_pilot_results enable row level security;
revoke all on public.document_read_pilot_results from public, anon, authenticated;
grant all on public.document_read_pilot_results to service_role;

-- Formas «núcleo» de un número guardado para compararlo con uno leído, sin exponerlo.
-- Misma regla que documentKeys() en supabase/functions/document-read-pilot/document_logic.mjs
-- (los dos se prueban con test/fixtures/document_number_vectors.json).
create or replace function public.document_number_keys_v1(p_raw text, p_country text)
returns text[]
language plpgsql immutable set search_path to 'public' as $$
declare s text; n text; run text; st text; keys text[] := '{}'; k text; out text[] := '{}';
begin
  s := btrim(upper(regexp_replace(coalesce(p_raw, ''), '[.,]', '', 'g')));
  n := regexp_replace(s, '[^0-9A-Z]', '', 'g');
  if n = '' then return '{}'; end if;
  run := (regexp_match(s, '^[^0-9A-Z]*(?:E[^0-9A-Z]*)?([0-9]+)'))[1];
  if run is not null then keys := keys || run; end if;
  keys := keys || n;
  if p_country is distinct from 'CL' then
    st := regexp_replace(n, '[0-9][A-Z]$', '');
    if st <> n and st ~ '^[0-9]+$' then keys := keys || st; end if;
    st := regexp_replace(n, '(LP|CB|SC|OR|PT|CH|TJ|BE|PD)$', '');
    if st <> n and st ~ '^[0-9]+$' then keys := keys || st; end if;
  end if;
  if p_country = 'CL' and length(n) > 1 then keys := keys || left(n, length(n) - 1); end if;
  foreach k in array keys loop
    if length(k) >= 5 and not (k = any(out)) then out := out || k; end if;
  end loop;
  return out;
end $$;
revoke all on function public.document_number_keys_v1(text, text) from public, anon, authenticated;
grant execute on function public.document_number_keys_v1(text, text) to service_role;

-- Reserva atómica de 1 lectura. Aplica interruptor del piloto, cuenta de Prueba, tope mensual,
-- tope diario por conductor y separación entre intentos. Devuelve lo tecleado SOLO al servidor.
create or replace function public.document_read_reserve_v1(p_driver uuid, p_requested_by uuid, p_source text)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare
  s record; v_err text; v_used integer; v_day integer; v_last timestamptz; v_id uuid;
  v_front text; v_doc_id uuid; v_name text; v_typed jsonb;
begin
  if p_source not in ('upload', 'stored') then
    return jsonb_build_object('ok', false, 'error', 'bad_request');
  end if;
  v_err := public.face_pilot_access_v1(p_driver);
  if v_err is not null then return jsonb_build_object('ok', false, 'error', v_err); end if;

  if p_source = 'stored' then
    select id, front_object_path into v_doc_id, v_front
      from public.driver_documents
      where driver_id = p_driver and document_type = 'identity_card' and front_object_path is not null
      order by updated_at desc nulls last limit 1;
    if v_front is null then return jsonb_build_object('ok', false, 'error', 'missing_photos'); end if;
  end if;

  perform pg_advisory_xact_lock(hashtext('document_read_pilot_reserve'));
  select * into s from public.app_settings where id = true;

  select coalesce(sum(case when status = 'pending' then calls_reserved else calls_spent end), 0)
    into v_used from public.document_read_pilot_results where created_at >= date_trunc('month', now());
  if v_used + 1 > coalesce(s.luxand_pilot_doc_read_monthly_cap, 150) then
    return jsonb_build_object('ok', false, 'error', 'monthly_cap', 'used', v_used);
  end if;
  select count(*), max(created_at) into v_day, v_last
    from public.document_read_pilot_results
    where user_id = p_driver and created_at >= now() - interval '24 hours';
  if v_day >= coalesce(s.luxand_pilot_doc_read_max_per_user_day, 10) then
    return jsonb_build_object('ok', false, 'error', 'daily_limit');
  end if;
  if v_last is not null
     and now() - v_last < make_interval(secs => coalesce(s.luxand_pilot_doc_read_min_gap_seconds, 10)) then
    return jsonb_build_object('ok', false, 'error', 'too_soon');
  end if;

  select nullif(trim(full_name), '') into v_name from public.users where id = p_driver;
  select coalesce(jsonb_object_agg(t.document_type, jsonb_build_object(
           'number', t.document_number, 'expires_at', t.expires_at)), '{}'::jsonb)
    into v_typed from (
      select distinct on (document_type) document_type, document_number, expires_at
      from public.driver_documents
      where driver_id = p_driver and document_type in ('identity_card', 'driver_license')
      order by document_type, updated_at desc nulls last) t;

  insert into public.document_read_pilot_results(user_id, requested_by, source, calls_reserved)
  values (p_driver, p_requested_by, p_source, 1)
  returning id into v_id;
  return jsonb_build_object('ok', true, 'id', v_id, 'front_path', v_front,
    'typed', v_typed, 'full_name', v_name);
end $$;
revoke all on function public.document_read_reserve_v1(uuid, uuid, text) from public, anon, authenticated;
grant execute on function public.document_read_reserve_v1(uuid, uuid, text) to service_role;

-- Cierra la lectura: cuenta en cuántas OTRAS cuentas ya existe el número (solo el conteo) y guarda
-- el resultado sin datos legibles. p_result trae solo valores normalizados y banderas.
create or replace function public.document_read_finish_v1(p_id uuid, p_result jsonb)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare
  v_driver uuid; v_core text := nullif(p_result->>'core', ''); v_country text := p_result->>'country';
  v_count integer := null; v_exists boolean := null; v_status text;
begin
  select user_id into v_driver from public.document_read_pilot_results where id = p_id and status = 'pending';
  if v_driver is null then return jsonb_build_object('ok', false); end if;
  if v_core is not null and length(v_core) >= 5 then
    select count(distinct d.driver_id) into v_count
      from public.driver_documents d
      where d.driver_id <> v_driver
        and d.document_type in ('identity_card', 'driver_license')
        and d.document_number is not null
        and v_core = any(public.document_number_keys_v1(d.document_number, v_country));
    v_exists := v_count > 0;
  end if;
  v_status := case when p_result->>'status' = 'done' then 'done' else 'error' end;
  update public.document_read_pilot_results set
    finished_at = now(),
    status = v_status,
    error = left(p_result->>'error', 60),
    country = left(p_result->>'country', 10),
    document_type = left(p_result->>'document_type', 30),
    field_confidence = case when jsonb_typeof(p_result->'confidence') = 'object' then p_result->'confidence' end,
    rut_valid = (p_result->>'rut_valid')::boolean,
    matches_typed = case when p_result->>'matches_typed' in ('coincide', 'revisar', 'no_coincide', 'sin_tecleado')
                         then p_result->>'matches_typed' end,
    name_matches = (p_result->>'name_matches')::boolean,
    expiry_matches = (p_result->>'expiry_matches')::boolean,
    number_exists_elsewhere = v_exists,
    other_accounts_count = v_count,
    number_hmac = nullif(left(p_result->>'number_hmac', 64), ''),
    model = left(p_result->>'model', 60),
    estimated_cost_usd = (p_result->>'estimated_cost_usd')::numeric,
    latency_ms = (p_result->>'latency_ms')::integer,
    input_tokens = (p_result->>'input_tokens')::integer,
    output_tokens = (p_result->>'output_tokens')::integer,
    calls_spent = coalesce((p_result->>'calls_spent')::integer, 0)
  where id = p_id;
  return jsonb_build_object('ok', true, 'exists_elsewhere', v_exists, 'other_accounts', v_count);
end $$;
revoke all on function public.document_read_finish_v1(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.document_read_finish_v1(uuid, jsonb) to service_role;

-- Panel: conductores de Prueba con carnet guardado (sin fotos ni rutas).
create or replace function public.admin_document_read_candidates_v1()
returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
begin
  if not public.face_pilot_stored_admin_ok_v1() then raise exception 'No autorizado'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'driver_id', dp.id,
      'who', coalesce(nullif(trim(u.full_name), ''), 'Cuenta de Prueba')) order by u.full_name)
    from public.driver_profiles dp
    join public.account_runtime_bindings b on b.user_id = dp.id and b.environment = 'preview'
    left join public.users u on u.id = dp.id
    where exists (
      select 1 from public.driver_documents d
      where d.driver_id = dp.id and d.document_type = 'identity_card' and d.front_object_path is not null)
  ), '[]'::jsonb);
end $$;
revoke all on function public.admin_document_read_candidates_v1() from public, anon;
grant execute on function public.admin_document_read_candidates_v1() to authenticated;

-- Panel: resultados de lectura y gasto del mes. Sin huellas, números ni nombres leídos.
create or replace function public.admin_document_read_results_v1(p_limit integer default 50)
returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare v_context jsonb; s record; v_used integer; v_cost numeric;
begin
  if auth.uid() is null or not public.is_admin() then raise exception 'No autorizado'; end if;
  v_context := public.admin_access_context();
  if coalesce(v_context->>'role', '') not in ('super_admin', 'zone_monitor') then
    raise exception 'Requiere rol administrativo central';
  end if;
  select * into s from public.app_settings where id = true;
  select coalesce(sum(case when status = 'pending' then calls_reserved else calls_spent end), 0),
         coalesce(sum(estimated_cost_usd), 0)
    into v_used, v_cost from public.document_read_pilot_results
    where created_at >= date_trunc('month', now());
  return jsonb_build_object(
    'enabled', coalesce(s.luxand_face_pilot_enabled, false),
    'monthly_cap', s.luxand_pilot_doc_read_monthly_cap,
    'reads_this_month', v_used,
    'cost_this_month_usd', v_cost,
    'results', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
        select r.id, r.created_at, r.status, r.error, r.source, r.country, r.document_type,
               r.field_confidence, r.rut_valid, r.matches_typed, r.name_matches, r.expiry_matches,
               r.number_exists_elsewhere, r.other_accounts_count, r.model, r.estimated_cost_usd,
               r.latency_ms,
               coalesce(nullif(trim(u.full_name), ''), 'Cuenta de Prueba') as who
        from public.document_read_pilot_results r left join public.users u on u.id = r.user_id
        order by r.created_at desc
        limit greatest(1, least(coalesce(p_limit, 50), 200))) x), '[]'::jsonb));
end $$;
revoke all on function public.admin_document_read_results_v1(integer) from public, anon;
grant execute on function public.admin_document_read_results_v1(integer) to authenticated;
