-- Verificación de identidad del pasajero: carnet (frente y reverso) la primera vez y selfie una vez al día.
-- Mismo lector (Gemini) y misma comparación de cara (Luxand) que el conductor, con tablas propias del pasajero.
-- Interruptor `passenger_identity_verification_enabled`: APAGADO por defecto. Apagado = no se pide ni cambia nada.
-- Nunca bloquea al pasajero: ante cualquier duda queda en revisión manual o se le vuelve a pedir.
-- Aditiva. No modifica tablas ni funciones existentes salvo añadir dos claves a la oferta del conductor.

alter table public.app_settings
  add column if not exists passenger_identity_verification_enabled boolean not null default false,
  add column if not exists passenger_identity_max_selfies_day integer not null default 6;

-- El interruptor aparece en el panel (lista de interruptores permitidos).
do $$
declare v_keys text[]; v_sql text;
begin
  v_keys := public.app_feature_switch_keys_v1();
  select array(select distinct k from unnest(v_keys || array['passenger_identity_verification_enabled']) k order by k)
    into v_keys;
  v_sql := 'create or replace function public.app_feature_switch_keys_v1() returns text[] '
        || 'language sql immutable as $f$ select ' || quote_literal(v_keys::text) || '::text[] $f$';
  execute v_sql;
end $$;

create table if not exists public.passenger_identity (
  user_id uuid primary key references public.users(id) on delete cascade,
  status text not null default 'none'
    check (status in ('none', 'pending', 'approved', 'manual_review', 'retry')),
  consent_at timestamptz,
  consent_version text,
  front_path text,
  back_path text,
  selfie_path text,
  reference_path text,
  read_full_name text,
  document_type text,
  document_number text,
  birth_date date,
  issue_date date,
  expiry_date date,
  is_identity_document boolean,
  similarity numeric,
  liveness numeric,
  reasons text[] not null default '{}',
  verified_at timestamptz,
  last_selfie_on date,
  last_check_kind text,
  attempts integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.passenger_identity_checks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete cascade,
  kind text not null check (kind in ('identity', 'selfie')),
  status text not null default 'pending' check (status in ('pending', 'done', 'error')),
  calls_reserved integer not null default 0,
  calls_spent integer not null default 0,
  similarity numeric,
  liveness numeric,
  error text,
  created_at timestamptz not null default now(),
  finished_at timestamptz
);
create index if not exists passenger_identity_checks_user_idx
  on public.passenger_identity_checks (user_id, created_at desc);

alter table public.passenger_identity enable row level security;
alter table public.passenger_identity_checks enable row level security;
revoke all on public.passenger_identity from anon, authenticated;
revoke all on public.passenger_identity_checks from anon, authenticated;

create or replace function public.passenger_identity_enabled_v1()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select coalesce((select s.passenger_identity_verification_enabled from public.app_settings s where s.id = true), false);
$$;

create or replace function public.passenger_identity_today_v1()
returns date
language sql
stable
set search_path = public
as $$
  select (now() at time zone 'America/La_Paz')::date;
$$;

-- Estado para la app. Sin datos del documento.
create or replace function public.passenger_identity_state_v1()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.passenger_identity_today_v1();
  r public.passenger_identity%rowtype;
  v_found boolean;
  v_expired boolean;
  v_needs_identity boolean;
  v_needs_selfie boolean;
begin
  if v_uid is null then
    raise exception 'No autenticado';
  end if;
  if not public.passenger_identity_enabled_v1() then
    return jsonb_build_object('enabled', false, 'needs_identity', false, 'needs_selfie', false);
  end if;
  select * into r from public.passenger_identity where user_id = v_uid;
  v_found := found;
  v_expired := v_found and r.expiry_date is not null and r.expiry_date < v_today;
  v_needs_identity := (not v_found) or r.status in ('none', 'retry') or v_expired;
  v_needs_selfie := (not v_needs_identity)
    and r.status = 'approved'
    and r.reference_path is not null
    and r.last_selfie_on is distinct from v_today;
  return jsonb_build_object(
    'enabled', true,
    'status', coalesce(r.status, 'none'),
    'needs_identity', v_needs_identity,
    'needs_selfie', v_needs_selfie,
    'verified', v_found and r.status = 'approved' and not v_expired
  );
end;
$$;

-- Primera vez (o cuando se vuelve a pedir): carnet frente, reverso y selfie, con la aceptación.
create or replace function public.passenger_identity_submit_v1(
  p_front text,
  p_back text,
  p_selfie text,
  p_consent_version text
)
returns jsonb
language plpgsql
security definer
set search_path = public, storage
as $$
declare
  v_uid uuid := auth.uid();
  v_path text;
begin
  if v_uid is null then
    raise exception 'No autenticado';
  end if;
  if not public.passenger_identity_enabled_v1() then
    return jsonb_build_object('ok', false, 'error', 'disabled');
  end if;
  if nullif(btrim(coalesce(p_consent_version, '')), '') is null then
    raise exception 'Falta la aceptación';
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
    reasons, attempts, last_check_kind
  ) values (
    v_uid, 'pending', now(), left(btrim(p_consent_version), 40), p_front, p_back, p_selfie,
    '{}', 1, 'identity'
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
    updated_at = now();

  insert into public.passenger_identity_checks (user_id, kind) values (v_uid, 'identity');
  return jsonb_build_object('ok', true);
end;
$$;

-- Días siguientes: solo la selfie de hoy.
create or replace function public.passenger_identity_selfie_v1(p_selfie text)
returns jsonb
language plpgsql
security definer
set search_path = public, storage
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.passenger_identity_today_v1();
  r public.passenger_identity%rowtype;
  v_max integer;
begin
  if v_uid is null then
    raise exception 'No autenticado';
  end if;
  if not public.passenger_identity_enabled_v1() then
    return jsonb_build_object('ok', false, 'error', 'disabled');
  end if;
  select * into r from public.passenger_identity where user_id = v_uid;
  if not found or r.status <> 'approved' or r.reference_path is null then
    return jsonb_build_object('ok', false, 'error', 'identity_required');
  end if;
  if p_selfie is null or split_part(p_selfie, '/', 1) <> v_uid::text or p_selfie like '%..%' then
    raise exception 'Ruta de foto inválida';
  end if;
  if not exists (
    select 1 from storage.objects o where o.bucket_id = 'passenger-verification' and o.name = p_selfie
  ) then
    raise exception 'La foto no se encontró';
  end if;
  select coalesce(s.passenger_identity_max_selfies_day, 6) into v_max from public.app_settings s where s.id = true;
  if (
    select count(*) from public.passenger_identity_checks c
    where c.user_id = v_uid and c.kind = 'selfie' and c.created_at >= now() - interval '24 hours'
  ) >= coalesce(v_max, 6) then
    return jsonb_build_object('ok', false, 'error', 'daily_limit');
  end if;

  update public.passenger_identity
     set selfie_path = p_selfie, last_check_kind = 'selfie', last_selfie_on = v_today, updated_at = now()
   where user_id = v_uid;
  insert into public.passenger_identity_checks (user_id, kind) values (v_uid, 'selfie');
  return jsonb_build_object('ok', true);
end;
$$;

-- Solo servidor (Edge): rutas, umbrales y reserva de llamadas a Luxand.
create or replace function public.passenger_identity_job_v1(p_user uuid, p_kind text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  s record;
  r public.passenger_identity%rowtype;
  v_check uuid;
  v_used integer;
begin
  if p_kind not in ('identity', 'selfie') then
    return jsonb_build_object('ok', false, 'error', 'bad_kind');
  end if;
  select * into s from public.app_settings where id = true;
  if not coalesce(s.passenger_identity_verification_enabled, false) then
    return jsonb_build_object('ok', false, 'error', 'disabled');
  end if;
  select * into r from public.passenger_identity where user_id = p_user;
  if not found or r.selfie_path is null then
    return jsonb_build_object('ok', false, 'error', 'missing_photos');
  end if;
  select c.id into v_check from public.passenger_identity_checks c
   where c.user_id = p_user and c.kind = p_kind and c.status = 'pending'
   order by c.created_at desc limit 1;
  if v_check is null then
    return jsonb_build_object('ok', false, 'error', 'no_pending_check');
  end if;
  select coalesce(sum(case when c.status = 'pending' then c.calls_reserved else c.calls_spent end), 0)
    into v_used from public.passenger_identity_checks c where c.created_at >= date_trunc('month', now());
  -- La verificación facial usa dos llamadas; la lectura del carnet no cuenta aquí.
  update public.passenger_identity_checks set calls_reserved = 2 where id = v_check;
  return jsonb_build_object(
    'ok', true,
    'check_id', v_check,
    'front_path', r.front_path,
    'back_path', r.back_path,
    'selfie_path', r.selfie_path,
    'reference_path', r.reference_path,
    'similarity_min', s.auto_approval_face_similarity_min,
    'liveness_min', s.auto_approval_face_liveness_min,
    'face_allowed', v_used + 2 <= coalesce(s.auto_approval_luxand_monthly_call_cap, 120)
  );
end;
$$;

-- Solo servidor (Edge): guarda lo leído y decide. Nunca rechaza: aprueba, deja en revisión o vuelve a pedir.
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
  elsif v_expiry is not null and v_expiry < v_today then
    v_status := 'retry'; v_reasons := array['expired'];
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

-- Solo servidor: deja la selfie aprobada como foto de perfil (la copia la hace la función Edge).
create or replace function public.passenger_identity_set_photo_v1(p_user uuid, p_path text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
begin
  if split_part(coalesce(p_path, ''), '/', 1) <> p_user::text or p_path like '%..%' then
    return false;
  end if;
  update public.users set profile_photo_path = p_path, updated_at = now() where id = p_user;
  return true;
end;
$$;

-- Panel: ficha del pasajero.
create or replace function public.admin_passenger_identity_get_v1(p_user uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  r public.passenger_identity%rowtype;
begin
  if not public.is_admin() then
    raise exception 'No autorizado';
  end if;
  select * into r from public.passenger_identity where user_id = p_user;
  if not found then
    return jsonb_build_object('exists', false, 'enabled', public.passenger_identity_enabled_v1());
  end if;
  return jsonb_build_object(
    'exists', true,
    'enabled', public.passenger_identity_enabled_v1(),
    'status', r.status,
    'reasons', to_jsonb(r.reasons),
    'read_full_name', r.read_full_name,
    'document_type', r.document_type,
    'document_number', r.document_number,
    'birth_date', r.birth_date,
    'issue_date', r.issue_date,
    'expiry_date', r.expiry_date,
    'expired', r.expiry_date is not null and r.expiry_date < public.passenger_identity_today_v1(),
    'similarity', r.similarity,
    'liveness', r.liveness,
    'front_path', r.front_path,
    'back_path', r.back_path,
    'selfie_path', r.selfie_path,
    'reference_path', r.reference_path,
    'consent_at', r.consent_at,
    'consent_version', r.consent_version,
    'verified_at', r.verified_at,
    'last_selfie_on', r.last_selfie_on,
    'updated_at', r.updated_at
  );
end;
$$;

-- Panel: aprobar a mano o volver a pedir los documentos. No bloquea al pasajero.
create or replace function public.admin_passenger_identity_set_v1(p_user uuid, p_action text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  r public.passenger_identity%rowtype;
begin
  if not public.is_admin() then
    raise exception 'No autorizado';
  end if;
  select * into r from public.passenger_identity where user_id = p_user;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'not_found');
  end if;
  if p_action = 'approve' then
    if r.selfie_path is null then
      return jsonb_build_object('ok', false, 'error', 'missing_photos');
    end if;
    update public.passenger_identity
       set status = 'approved', reasons = '{}', reference_path = coalesce(selfie_path, reference_path),
           verified_at = now(), last_selfie_on = public.passenger_identity_today_v1(), updated_at = now()
     where user_id = p_user;
    if r.read_full_name is not null then
      update public.users set full_name = r.read_full_name, updated_at = now() where id = p_user;
    end if;
    return jsonb_build_object('ok', true, 'status', 'approved');
  elsif p_action = 'retry' then
    update public.passenger_identity
       set status = 'retry', reasons = array['admin_requested_again'], verified_at = null, updated_at = now()
     where user_id = p_user;
    return jsonb_build_object('ok', true, 'status', 'retry');
  end if;
  return jsonb_build_object('ok', false, 'error', 'bad_action');
end;
$$;

-- Marca para el conductor: la oferta lleva si el pasajero está verificado y su foto de perfil.
create or replace function public.available_ride_requests_for_driver_v4(
  p_channel text default 'production'::text
)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_raw jsonb;
  v_result jsonb;
begin
  if auth.uid() is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;
  v_raw := public.available_ride_requests_for_driver_v3(p_channel);
  if v_raw is null or jsonb_typeof(v_raw) <> 'array' then
    return '[]'::jsonb;
  end if;
  select coalesce(jsonb_agg(
    e
    || jsonb_build_object('quick_offer_steps',
         public.driver_quick_offer_steps(
           coalesce(
             nullif(e->>'zone_id','')::uuid,
             public.service_zone_id_for_point(
               nullif(e->>'pickup_latitude','')::numeric,
               nullif(e->>'pickup_longitude','')::numeric
             )
           ),
           e->>'category', e->>'channel', e->>'currency'
         ))
    || jsonb_build_object(
         'passenger_first_name', pu.first_name,
         'passenger_avatar_url', pu.avatar_url,
         'passenger_rating', pr.rating,
         'passenger_rating_count', coalesce(pr.rating_count, 0),
         'passenger_verified', coalesce(pv.verified, false),
         'passenger_profile_photo_path', case when coalesce(pv.verified, false) then pu.profile_photo_path else null end
       )
    order by ord), '[]'::jsonb)
  into v_result
  from jsonb_array_elements(v_raw) with ordinality as data(e, ord)
  left join lateral (
    select
      nullif(split_part(btrim(coalesce(u.full_name, '')), ' ', 1), '') as first_name,
      nullif(btrim(coalesce(u.avatar_url, '')), '') as avatar_url,
      nullif(btrim(coalesce(u.profile_photo_path, '')), '') as profile_photo_path
    from public.users u
    where u.id = nullif(data.e->>'passenger_id', '')::uuid
  ) pu on true
  left join lateral (
    select
      round(avg(x.score)::numeric, 2) as rating,
      count(*)::int as rating_count
    from public.ratings x
    where x.to_user_id = nullif(data.e->>'passenger_id', '')::uuid
      and x.rated_role = 'passenger'
  ) pr on true
  left join lateral (
    select (i.status = 'approved'
            and (i.expiry_date is null or i.expiry_date >= public.passenger_identity_today_v1())) as verified
    from public.passenger_identity i
    where i.user_id = nullif(data.e->>'passenger_id', '')::uuid
      and public.passenger_identity_enabled_v1()
  ) pv on true;
  return v_result;
end
$function$;

-- Storage: el pasajero sube carnet y selfie a su carpeta mientras el interruptor esté encendido.
drop policy if exists passenger_identity_insert_self on storage.objects;
create policy passenger_identity_insert_self
on storage.objects
for insert to authenticated
with check (
  bucket_id = 'passenger-verification'
  and (storage.foldername(name))[1] = auth.uid()::text
  and public.passenger_identity_enabled_v1()
);

revoke all on function public.passenger_identity_enabled_v1() from public, anon;
revoke all on function public.passenger_identity_state_v1() from public, anon;
revoke all on function public.passenger_identity_submit_v1(text, text, text, text) from public, anon;
revoke all on function public.passenger_identity_selfie_v1(text) from public, anon;
revoke all on function public.passenger_identity_job_v1(uuid, text) from public, anon, authenticated;
revoke all on function public.passenger_identity_apply_v1(uuid, uuid, text, jsonb) from public, anon, authenticated;
revoke all on function public.passenger_identity_set_photo_v1(uuid, text) from public, anon, authenticated;
revoke all on function public.admin_passenger_identity_get_v1(uuid) from public, anon;
revoke all on function public.admin_passenger_identity_set_v1(uuid, text) from public, anon;
grant execute on function public.passenger_identity_enabled_v1() to authenticated, service_role;
grant execute on function public.passenger_identity_state_v1() to authenticated;
grant execute on function public.passenger_identity_submit_v1(text, text, text, text) to authenticated;
grant execute on function public.passenger_identity_selfie_v1(text) to authenticated;
grant execute on function public.passenger_identity_job_v1(uuid, text) to service_role;
grant execute on function public.passenger_identity_apply_v1(uuid, uuid, text, jsonb) to service_role;
grant execute on function public.passenger_identity_set_photo_v1(uuid, text) to service_role;
grant execute on function public.admin_passenger_identity_get_v1(uuid) to authenticated;
grant execute on function public.admin_passenger_identity_set_v1(uuid, text) to authenticated;
