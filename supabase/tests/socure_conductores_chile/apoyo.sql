-- Esquema mínimo para probar la migración. No es la base real.
create role anon; create role authenticated; create role service_role;
create schema auth; create table auth.users(id uuid primary key);
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
create schema storage; create table storage.objects(bucket_id text, name text, metadata jsonb);
create schema t;
create function t.ok(p boolean, p_msg text) returns text language plpgsql as $$
begin if p is not true then raise exception 'FALLA: %', p_msg; end if; return 'ok ' || p_msg; end $$;

create table public.users(id uuid primary key, full_name text, last_zone_id uuid);
create table public.account_runtime_bindings(user_id uuid primary key, environment text);
create table public.service_zones(id uuid primary key, country_code text, active boolean default true);
create table public.feature_switch_scopes(switch_key text, environment text, zone_id uuid, country_code text, enabled boolean);
create table public.app_settings(id boolean primary key default true,
  auto_approval_name_min_common integer default 3, auto_approval_name_min_ratio numeric default 0.8,
  auto_approval_min_confidence numeric default 0.8, auto_approval_face_liveness_min numeric default 0.6,
  auto_approval_face_similarity_min numeric default 0.85);
insert into public.app_settings default values;
create table public.driver_profiles(id uuid primary key, approval_status text default 'pending', zone_id uuid,
  country_code text, profile_photo_path text, manual_review_required boolean default false,
  profile_photo_reupload_required boolean default false, profile_photo_reupload_reason text,
  renewal_requested_at timestamptz, updated_at timestamptz default now());
create table public.driver_document_requirements(id uuid primary key, code text, active boolean default true,
  required boolean default true, country_code text, zone_id uuid, require_number boolean default true,
  require_front boolean default true, require_back boolean default false, require_selfie boolean default false);
create table public.driver_documents(id uuid primary key default gen_random_uuid(), driver_id uuid, requirement_id uuid,
  document_type text, document_number text, front_object_path text, back_object_path text, selfie_object_path text,
  expires_at timestamptz, status text default 'pending', updated_at timestamptz default now());
create table public.document_review_jobs(id uuid primary key default gen_random_uuid(), driver_id uuid, document_id uuid,
  kind text, signature text, source text, created_by uuid, status text default 'pending', calls_spent integer default 0,
  attempts integer default 0, next_attempt_at timestamptz default now(), finished_at timestamptz, error text,
  is_identity_document boolean, name_token_hashes text[], read_document_type text, matches_typed text, expired boolean,
  rut_valid boolean, confidence jsonb, country text, number_hmac text, created_at timestamptz default now(),
  unique (document_id, signature));
create table public.document_review_cases(id uuid primary key default gen_random_uuid(), driver_id uuid, kind text,
  status text, blocks_online boolean default false, number_hmac text, linked_driver_id uuid);
create table public.driver_auto_approval_face_checks(id uuid primary key default gen_random_uuid(), driver_id uuid,
  photos_signature text, status text default 'done', liveness_live boolean, liveness_score numeric,
  similarity_score numeric, document_face_found boolean, created_at timestamptz default now());
create table public.driver_auto_approval_decisions(id uuid primary key default gen_random_uuid(), driver_id uuid,
  mode text, decision text, reasons text[] default '{}', scores jsonb default '{}', evidence_signature text,
  identity_job_id uuid, license_job_id uuid, face_check_id uuid, case_ids uuid[] default '{}',
  revisions integer default 1, human_outcome text, created_at timestamptz default now(), updated_at timestamptz default now(),
  unique (driver_id, evidence_signature, mode));
create table public.notifications(id uuid default gen_random_uuid(), user_id uuid, title text, body text, type text,
  channel text, metadata jsonb);
create table public.driver_renewals(id uuid primary key default gen_random_uuid(), driver_id uuid, status text,
  photo_path text, created_at timestamptz default now());

create function public.feature_switch_scoped_keys_v1() returns text[] language sql immutable as $$
  select array['socure_docv_enabled','auto_approval_shadow_enabled','auto_approval_real_enabled','doc_review_shadow_enabled'] $$;
create function public.driver_auto_approval_apply_v1(p_driver uuid, p_decision uuid) returns void language sql as $$
  update public.driver_profiles set approval_status = 'approved' where id = p_driver $$;
create function public.driver_renewal_apply_v1(p uuid, d uuid) returns void language sql as $$ select $$;
create function public.driver_renewal_retry_v1(p uuid) returns void language sql as $$ select $$;
create function public.driver_renewal_manual_v1(p uuid) returns void language sql as $$ select $$;
create function public.document_review_upsert_case_v1() returns void language sql as $$ select $$;
create table public.driver_vehicle_photo_reviews(id uuid primary key default gen_random_uuid(), driver_id uuid,
  path text, status text, resolved_at timestamptz);
-- Envío de documentos de la app, reducido: guarda como el conductor de la sesión.
create function public.update_my_driver_documents_for_review(p_documents jsonb) returns jsonb language plpgsql as $$
declare v uuid := (current_setting('request.jwt.claims', true)::jsonb->>'sub')::uuid; d jsonb := p_documents->0;
begin
  if d->>'document_number' = 'falla' then raise exception 'No autorizado'; end if;
  delete from public.driver_documents where driver_id = v and requirement_id = (d->>'requirement_id')::uuid;
  insert into public.driver_documents(driver_id, requirement_id, document_type, document_number, front_object_path,
      back_object_path, selfie_object_path, expires_at)
    values (v, (d->>'requirement_id')::uuid, d->>'document_type', d->>'document_number', d->>'front_object_path',
      d->>'back_object_path', d->>'selfie_object_path', (d->>'expires_at')::timestamptz);
  return '{"submitted": true}';
end $$;
