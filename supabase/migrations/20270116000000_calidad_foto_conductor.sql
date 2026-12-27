-- Foto de perfil del conductor bien sacada (con polera, con luz, nítida, de frente). Gemini la revisa al tomarla y, si no
-- sirve, la app pide otra. A la tercera pasa, pero la mira una persona. La selfie de Socure queda como foto de perfil si
-- cumple; si no, se pide solo la de perfil. Solo cuentas de Prueba y fotos nuevas: sin revisión, todo sigue como antes.
create table if not exists public.driver_photo_checks (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  path text not null,
  etag text,
  status text not null check (status in ('accepted', 'rejected', 'error')),
  reasons text[] not null default '{}',
  created_at timestamptz not null default clock_timestamp()
);
create index if not exists driver_photo_checks_user_idx on public.driver_photo_checks(user_id, created_at desc);
alter table public.driver_photo_checks enable row level security;
revoke all on public.driver_photo_checks from public, anon, authenticated;
grant select, insert on public.driver_photo_checks to service_role;

create or replace function public.driver_photo_quality_enabled_v1(p_user uuid) returns boolean
language sql stable security definer set search_path to 'public' as $$
  select coalesce(public.feature_switch_env_v1(p_user) = 'preview', false)
$$;

-- Última revisión de una foto: por su ruta o por ser la misma imagen copiada a otra carpeta.
create or replace function public.driver_photo_check_status_v1(p_user uuid, p_path text) returns text
language sql stable security definer set search_path to 'public' as $$
  select c.status from public.driver_photo_checks c
   where c.user_id = p_user and c.status <> 'error'
     and (c.path = p_path or c.etag = (select o.metadata->>'eTag' from storage.objects o
                                        where o.bucket_id = 'driver-onboarding' and o.name = p_path))
   order by c.created_at desc limit 1
$$;

-- ¿Se revisa esta foto? Tope de 20 por día: después no se llama a Gemini y la mira una persona.
create or replace function public.driver_photo_check_begin_v1(p_user uuid, p_path text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
begin
  if not public.driver_photo_quality_enabled_v1(p_user) then return jsonb_build_object('run', false, 'reason', 'disabled'); end if;
  if split_part(coalesce(p_path, ''), '/', 1) <> p_user::text or p_path like '%..%' or not exists (
       select 1 from storage.objects o where o.bucket_id = 'driver-onboarding' and o.name = p_path) then
    return jsonb_build_object('run', false, 'reason', 'bad_path');
  end if;
  if (select count(*) from public.driver_photo_checks where user_id = p_user and created_at > now() - interval '24 hours') >= 20 then
    return jsonb_build_object('run', false, 'reason', 'too_many');
  end if;
  return jsonb_build_object('run', true);
end $$;

-- Guarda el resultado. `last`: tercera foto rechazada seguida (sin contar la selfie de Socure): sigue, a revisión.
create or replace function public.driver_photo_check_save_v1(p_user uuid, p_path text, p_status text, p_reasons text[])
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare v_count integer;
begin
  insert into public.driver_photo_checks(user_id, path, etag, status, reasons)
  values (p_user, p_path, (select o.metadata->>'eTag' from storage.objects o
    where o.bucket_id = 'driver-onboarding' and o.name = p_path), p_status, coalesce(p_reasons, '{}'));
  select count(distinct c.path) into v_count from public.driver_photo_checks c
   where c.user_id = p_user and c.status = 'rejected' and c.path not like '%/socure-%'
     and c.created_at > now() - interval '24 hours'
     and c.created_at > coalesce((select max(a.created_at) from public.driver_photo_checks a
                                   where a.user_id = p_user and a.status = 'accepted'), '-infinity'::timestamptz);
  return jsonb_build_object('accepted', p_status <> 'rejected', 'last', p_status = 'rejected' and v_count >= 3);
end $$;

-- Selfie de Socure revisada: con `p_profile_path` (la copia buena) queda como foto de perfil; sin ella se pide otra,
-- salvo que la que ya tiene esté bien.
create or replace function public.socure_selfie_profile_v1(p_check uuid, p_profile_path text, p_reason text)
returns text
language plpgsql security definer set search_path to 'public' as $$
declare v_user uuid; p public.driver_profiles%rowtype;
begin
  select user_id into v_user from public.socure_docv_checks where id = p_check;
  if v_user is null or not public.driver_photo_quality_enabled_v1(v_user) then return 'disabled'; end if;
  select * into p from public.driver_profiles where id = v_user for update;
  if p.id is null or p.approval_status = 'approved' then return 'not_needed'; end if;
  if p_profile_path is not null then
    if split_part(p_profile_path, '/', 1) <> v_user::text then return 'bad_path'; end if;
    update public.driver_profiles set profile_photo_path = p_profile_path, updated_at = now() where id = v_user;
    return 'used';
  end if;
  if public.driver_photo_check_status_v1(v_user, p.profile_photo_path) = 'accepted' then return 'kept'; end if;
  update public.driver_profiles set profile_photo_reupload_required = true,
      profile_photo_reupload_reason = left(p_reason, 250), updated_at = now() where id = v_user;
  insert into public.notifications(user_id, title, body, type, channel, metadata)
  values (v_user, 'Necesitamos otra foto de perfil', left(p_reason, 250), 'driver_document_review',
    public.feature_switch_env_v1(v_user), jsonb_build_object('route', 'driver_documents', 'slot', 'profile',
      'status', 'rejected', 'channel', public.feature_switch_env_v1(v_user), 'deep_link', 'express://driver-documents/profile'));
  return 'requested';
end $$;

-- También se espera la foto de perfil pedida, igual que un documento rechazado.
create or replace function public.driver_has_open_rejection_v1(p_driver uuid)
returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (
      select 1 from public.driver_documents d
      join public.driver_document_requirements r on r.id = d.requirement_id and r.active
      join public.driver_profiles p on p.id = d.driver_id
      where d.driver_id = p_driver and d.status = 'rejected'
        and (r.country_code is null or upper(r.country_code) = upper(coalesce(p.country_code, '')))
        and (r.zone_id is null or r.zone_id = p.zone_id))
    or exists (
      select 1 from public.driver_vehicle_photo_reviews v
      where v.driver_id = p_driver and v.status in ('rejected', 'requested') and v.resolved_at is null)
    or exists (
      select 1 from public.driver_profiles p
      where p.id = p_driver and p.profile_photo_reupload_required and public.driver_photo_quality_enabled_v1(p_driver))
$$;

do $do$
declare f text;
begin
  foreach f in array array['driver_photo_quality_enabled_v1(uuid)', 'driver_photo_check_status_v1(uuid, text)',
    'driver_photo_check_begin_v1(uuid, text)', 'driver_photo_check_save_v1(uuid, text, text, text[])',
    'socure_selfie_profile_v1(uuid, text, text)', 'driver_has_open_rejection_v1(uuid)'] loop
    execute 'revoke all on function public.' || f || ' from public, anon, authenticated';
    execute 'grant execute on function public.' || f || ' to service_role';
  end loop;
end $do$;

-- Una foto que no cumplió nunca se aprueba sola: motivo «photo_quality», a revisión de una persona.
do $do$
declare
  f text := pg_get_functiondef('public.driver_auto_approval_evaluate_core_v1(uuid, boolean)'::regprocedure);
  a text := $a$  if v_ph->>'profile_path' is null then v_missing := array_append(v_missing, 'profile_photo'); end if;$a$;
  b text := $b$('open_blocking_case', 'duplicate_image', 'face_same_image', 'approval_failed', 'country_missing')$b$;
begin
  if position('photo_quality' in f) > 0 then return; end if;
  if length(f) - length(replace(f, a, '')) <> length(a) or length(f) - length(replace(f, b, '')) <> length(b) then
    raise exception 'driver_auto_approval_evaluate_core_v1 cambió: revisar esta migración';
  end if;
  f := replace(f, a, a || $n$
  if public.driver_photo_quality_enabled_v1(p_driver)
     and public.driver_photo_check_status_v1(p_driver, v_ph->>'profile_path') = 'rejected' then
    v_reasons := array_append(v_reasons, 'photo_quality');
  end if;$n$);
  execute replace(f, b, $n$('open_blocking_case', 'duplicate_image', 'face_same_image', 'approval_failed', 'country_missing', 'photo_quality')$n$);
end $do$;
