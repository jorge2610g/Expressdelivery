-- Fotos del conductor que se vuelven a pedir (propietario, 2026-12-24).
-- 1) El panel puede ver, actualizar, aprobar, rechazar, cargar o pedir de nuevo la FOTO del vehículo.
--    Nunca cambia marca, modelo, color, placa, año ni servicios. Las fotos siguen aplicándose solas
--    (20261221233000): sin fila de revisión = «Por revisar», no es pendiente.
-- 2) Pedir otra vez CUALQUIER foto (perfil, documento o vehículo) desconecta al conductor y no lo deja
--    conectarse hasta que la mande. Si está en un servicio, lo termina primero. No cambia approval_status.
-- 3) El aviso «Documento por revisar» del panel sale solo por fotos subidas por el conductor.

create table if not exists public.driver_vehicle_photo_reviews (
  id uuid primary key default gen_random_uuid(),
  driver_id uuid not null references public.driver_profiles(id) on delete cascade,
  vehicle_id uuid references public.driver_vehicles(id) on delete set null,
  path text,
  status text not null check (status in ('approved','rejected','requested')),
  reason text,
  reviewed_by uuid,
  created_at timestamptz not null default clock_timestamp(),
  resolved_at timestamptz,
  -- Foto que mandó el conductor porque se le pidió (para avisar al panel una vez).
  answered_path text,
  check ((status = 'requested') = (path is null))
);
create unique index if not exists driver_vehicle_photo_reviews_path_uq
  on public.driver_vehicle_photo_reviews(driver_id, path) where path is not null;
create unique index if not exists driver_vehicle_photo_reviews_request_uq
  on public.driver_vehicle_photo_reviews(driver_id) where status = 'requested' and resolved_at is null;
alter table public.driver_vehicle_photo_reviews enable row level security;
revoke all on table public.driver_vehicle_photo_reviews from public, anon, authenticated;

-- Una ruta rechazada no vuelve a photo_paths (una app vieja puede reenviarla). Una foto subida
-- después del rechazo o del pedido, y todavía sin revisar, los cierra.
create or replace function public.driver_vehicle_photos_guard_v1()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare
  v_old text[] := '{}';
begin
  if tg_op = 'UPDATE' then v_old := coalesce(old.photo_paths, '{}'); end if;

  new.photo_paths := coalesce((
    select array_agg(t.p order by t.n)
    from unnest(new.photo_paths) with ordinality t(p, n)
    where not exists (
      select 1 from public.driver_vehicle_photo_reviews r
      where r.driver_id = new.driver_id and r.path = t.p and r.status = 'rejected')
  ), '{}'::text[]);

  update public.driver_vehicle_photo_reviews r set resolved_at = clock_timestamp(), answered_path = n.path
  from (
    select p.path, o.created_at
    from unnest(new.photo_paths) p(path)
    join storage.objects o on o.bucket_id = 'driver-onboarding' and o.name = p.path
    where p.path like new.driver_id::text || '/vehicle/%'
      and not (p.path = any (v_old))
      and not exists (
        select 1 from public.driver_vehicle_photo_reviews k
        where k.driver_id = new.driver_id and k.path = p.path)
  ) n
  where r.driver_id = new.driver_id and r.resolved_at is null and r.status in ('rejected','requested')
    and n.created_at > r.created_at;
  return new;
end $$;
revoke all on function public.driver_vehicle_photos_guard_v1() from public, anon, authenticated;

drop trigger if exists trg_driver_vehicle_photos_guard on public.driver_vehicles;
create trigger trg_driver_vehicle_photos_guard
  before insert or update of photo_paths on public.driver_vehicles
  for each row execute function public.driver_vehicle_photos_guard_v1();

-- ───────────── ayudas internas ─────────────
-- Permiso, ciudad (admin_can) y entorno del conductor, igual que en los documentos.
create or replace function public.driver_vehicle_photo_admin_check_v1(p_driver uuid, p_perm text, p_channel text)
returns void language plpgsql stable security definer set search_path to 'public' as $$
begin
  if auth.uid() is null or not coalesce(public.admin_can(p_perm, public.admin_zone_of_user(p_driver)), false) then
    raise exception 'No autorizado';
  end if;
  perform public.admin_assert_target_environment(p_driver, p_channel);
end $$;
revoke all on function public.driver_vehicle_photo_admin_check_v1(uuid, text, text) from public, anon, authenticated;

-- Vehículo vigente del conductor, bloqueado para evitar carreras.
create or replace function public.driver_vehicle_photo_lock_v1(p_driver uuid)
returns public.driver_vehicles language plpgsql security definer set search_path to 'public' as $$
declare v public.driver_vehicles%rowtype;
begin
  select * into v from public.driver_vehicles
  where driver_id = p_driver
  order by is_active desc, updated_at desc
  limit 1
  for update;
  if v.id is null then raise exception 'El conductor no tiene vehículo registrado'; end if;
  return v;
end $$;
revoke all on function public.driver_vehicle_photo_lock_v1(uuid) from public, anon, authenticated;

create or replace function public.driver_vehicle_photo_check_path_v1(p_driver uuid, p_path text)
returns void language plpgsql stable security definer set search_path to 'public' as $$
begin
  if p_path is null
     or p_path not like p_driver::text || '/vehicle/_%'
     or p_path like '%..%' then
    raise exception 'Ruta de foto inválida';
  end if;
  if not exists (
    select 1 from storage.objects o where o.bucket_id = 'driver-onboarding' and o.name = p_path
  ) then
    raise exception 'La foto no se encontró';
  end if;
end $$;
revoke all on function public.driver_vehicle_photo_check_path_v1(uuid, text) from public, anon, authenticated;

-- Mismo aviso que un documento rechazado: fila en notifications (dispara el aviso al teléfono).
create or replace function public.driver_vehicle_photo_notify_v1(p_driver uuid, p_reason text, p_channel text)
returns void language plpgsql security definer set search_path to 'public' as $$
begin
  insert into public.notifications(user_id, title, body, type, channel, metadata)
  values (
    p_driver,
    'Necesitamos otra foto de tu vehículo',
    coalesce(left(p_reason, 250) || '. ', '') || 'Los datos de tu vehículo no cambian. Hasta que la mandes no puedes recibir solicitudes.',
    'driver_document_review',
    lower(trim(p_channel)),
    jsonb_build_object('route', 'driver_documents', 'slot', 'vehicle', 'status', 'rejected',
      'channel', lower(trim(p_channel)), 'deep_link', 'express://driver-documents/vehicle'));
end $$;
revoke all on function public.driver_vehicle_photo_notify_v1(uuid, text, text) from public, anon, authenticated;

-- ───────────── panel ─────────────
create or replace function public.admin_driver_vehicle_photos_v1(p_driver_id uuid, p_channel text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare
  v public.driver_vehicles%rowtype;
  v_photos jsonb;
  v_waiting boolean;
begin
  perform public.driver_vehicle_photo_admin_check_v1(p_driver_id, 'drivers.view_documents', p_channel);
  select * into v from public.driver_vehicles
  where driver_id = p_driver_id order by is_active desc, updated_at desc limit 1;

  select coalesce(jsonb_agg(x.photo order by x.grupo, x.orden), '[]'::jsonb) into v_photos
  from (
    select 0 as grupo, t.n as orden, jsonb_build_object(
        'path', t.p,
        'status', case when r.status = 'approved' then 'approved' else 'pending' end,
        'reason', null) as photo
    from unnest(v.photo_paths) with ordinality t(p, n)
    left join public.driver_vehicle_photo_reviews r on r.driver_id = p_driver_id and r.path = t.p
    where t.p like p_driver_id::text || '/vehicle/%'
    union all
    select 1, row_number() over (order by r.created_at),
      jsonb_build_object('path', r.path, 'status', 'rejected', 'reason', r.reason)
    from public.driver_vehicle_photo_reviews r
    where r.driver_id = p_driver_id and r.status = 'rejected' and r.resolved_at is null
  ) x;

  v_waiting := exists (
    select 1 from public.driver_vehicle_photo_reviews r
    where r.driver_id = p_driver_id and r.status in ('rejected','requested') and r.resolved_at is null);

  return jsonb_build_object('vehicle_id', v.id, 'photos', v_photos, 'waiting', v_waiting);
end $$;

create or replace function public.admin_driver_vehicle_photos_review_v1(
  p_driver_id uuid, p_path text, p_status text, p_reason text default null, p_channel text default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  v public.driver_vehicles%rowtype;
  v_status text := lower(trim(coalesce(p_status, '')));
  v_reason text := nullif(trim(coalesce(p_reason, '')), '');
  v_paths text[];
  v_in boolean;
  v_rejected boolean;
begin
  perform public.driver_vehicle_photo_admin_check_v1(p_driver_id, 'drivers.review_documents', p_channel);
  if v_status not in ('approved','rejected') then raise exception 'Estado inválido'; end if;
  if v_status = 'rejected' and length(coalesce(v_reason, '')) < 5 then raise exception 'Indica el motivo'; end if;
  perform public.driver_vehicle_photo_check_path_v1(p_driver_id, p_path);

  v := public.driver_vehicle_photo_lock_v1(p_driver_id);
  v_paths := coalesce(v.photo_paths, '{}');
  v_in := p_path = any (v_paths);
  v_rejected := exists (
    select 1 from public.driver_vehicle_photo_reviews r
    where r.driver_id = p_driver_id and r.path = p_path and r.status = 'rejected' and r.resolved_at is null);
  if not v_in and not v_rejected then raise exception 'La foto ya no está en el vehículo. Vuelve a abrir la ficha.'; end if;
  if v_status = 'rejected' and v_rejected then
    return jsonb_build_object('ok', true, 'status', 'rejected'); -- ya estaba: no se repite el aviso
  end if;
  if v_status = 'approved' and not v_in and cardinality(v_paths) >= 4 then
    raise exception 'Ya hay 4 fotos del vehículo';
  end if;

  insert into public.driver_vehicle_photo_reviews as r
    (driver_id, vehicle_id, path, status, reason, reviewed_by, created_at, resolved_at)
  values (p_driver_id, v.id, p_path, v_status,
    case when v_status = 'rejected' then v_reason end, auth.uid(), clock_timestamp(),
    case when v_status = 'approved' then clock_timestamp() end)
  on conflict (driver_id, path) where path is not null do update
    set vehicle_id = excluded.vehicle_id, status = excluded.status, reason = excluded.reason,
        reviewed_by = excluded.reviewed_by, created_at = excluded.created_at, resolved_at = excluded.resolved_at;

  if v_status = 'rejected' then
    update public.driver_vehicles set photo_paths = array_remove(v_paths, p_path), updated_at = now()
    where id = v.id;
    perform public.driver_vehicle_photo_notify_v1(p_driver_id, v_reason, p_channel);
  elsif not v_in then
    update public.driver_vehicles set photo_paths = array_append(v_paths, p_path), updated_at = now()
    where id = v.id;
    update public.driver_vehicle_photo_reviews set resolved_at = clock_timestamp()
    where driver_id = p_driver_id and status = 'requested' and resolved_at is null;
  end if;

  perform public.admin_log_action('driver_vehicle_photo_review', 'driver_profile', p_driver_id::text,
    jsonb_build_object('environment', lower(trim(p_channel)), 'path', p_path, 'status', v_status, 'reason', v_reason));
  return jsonb_build_object('ok', true, 'status', v_status);
end $$;

-- Con p_old_path reemplaza esa foto; sin él, carga una. La foto del administrador queda aprobada.
create or replace function public.admin_driver_vehicle_photos_replace_v1(
  p_driver_id uuid, p_old_path text, p_new_path text, p_channel text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  v public.driver_vehicles%rowtype;
  v_paths text[];
begin
  perform public.driver_vehicle_photo_admin_check_v1(p_driver_id, 'drivers.review_documents', p_channel);
  perform public.driver_vehicle_photo_check_path_v1(p_driver_id, p_new_path);
  v := public.driver_vehicle_photo_lock_v1(p_driver_id);
  v_paths := coalesce(v.photo_paths, '{}');
  if p_new_path = any (v_paths) or exists (
    select 1 from public.driver_vehicle_photo_reviews r where r.driver_id = p_driver_id and r.path = p_new_path) then
    raise exception 'Esa foto ya se usó. Sube otra.';
  end if;

  if p_old_path is not null and p_old_path = any (v_paths) then
    v_paths := array_replace(v_paths, p_old_path, p_new_path);
  else
    if p_old_path is not null and not exists (
      select 1 from public.driver_vehicle_photo_reviews r
      where r.driver_id = p_driver_id and r.path = p_old_path and r.status = 'rejected' and r.resolved_at is null) then
      raise exception 'La foto ya no está en el vehículo. Vuelve a abrir la ficha.';
    end if;
    if cardinality(v_paths) >= 4 then raise exception 'Ya hay 4 fotos del vehículo'; end if;
    v_paths := array_append(v_paths, p_new_path);
  end if;

  -- Primero la revisión, para que el disparador no la tome como una foto nueva del conductor.
  insert into public.driver_vehicle_photo_reviews(driver_id, vehicle_id, path, status, reviewed_by, resolved_at)
  values (p_driver_id, v.id, p_new_path, 'approved', auth.uid(), clock_timestamp());
  update public.driver_vehicles set photo_paths = v_paths, updated_at = now() where id = v.id;

  -- Se cierra el pedido y el rechazo de la foto reemplazada (todos, si se cargó sin reemplazar).
  update public.driver_vehicle_photo_reviews set resolved_at = clock_timestamp()
  where driver_id = p_driver_id and resolved_at is null
    and (status = 'requested' or (status = 'rejected' and (p_old_path is null or path = p_old_path)));

  perform public.admin_log_action('driver_vehicle_photo_replaced', 'driver_profile', p_driver_id::text,
    jsonb_build_object('environment', lower(trim(p_channel)), 'before', p_old_path, 'after', p_new_path));
  return jsonb_build_object('ok', true, 'path', p_new_path, 'status', 'approved');
end $$;

-- Pedir una foto cuando el vehículo no tiene ninguna.
create or replace function public.admin_driver_vehicle_photos_request_v1(
  p_driver_id uuid, p_channel text, p_reason text default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  v public.driver_vehicles%rowtype;
  v_reason text := nullif(trim(coalesce(p_reason, '')), '');
begin
  perform public.driver_vehicle_photo_admin_check_v1(p_driver_id, 'drivers.review_documents', p_channel);
  v := public.driver_vehicle_photo_lock_v1(p_driver_id);
  if exists (select 1 from unnest(v.photo_paths) p(path) where p.path like p_driver_id::text || '/vehicle/%') then
    raise exception 'El vehículo ya tiene foto. Recházala para pedir otra.';
  end if;
  if exists (
    select 1 from public.driver_vehicle_photo_reviews r
    where r.driver_id = p_driver_id and r.status in ('rejected','requested') and r.resolved_at is null) then
    return jsonb_build_object('ok', true, 'already', true);
  end if;

  insert into public.driver_vehicle_photo_reviews(driver_id, vehicle_id, status, reason, reviewed_by)
  values (p_driver_id, v.id, 'requested', v_reason, auth.uid());
  perform public.driver_vehicle_photo_notify_v1(p_driver_id, v_reason, p_channel);
  perform public.admin_log_action('driver_vehicle_photo_requested', 'driver_profile', p_driver_id::text,
    jsonb_build_object('environment', lower(trim(p_channel)), 'reason', v_reason));
  return jsonb_build_object('ok', true);
end $$;

-- ───────────── conductor ─────────────
create or replace function public.submit_my_vehicle_photo_v1(p_path text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  v_uid uuid := auth.uid();
  v public.driver_vehicles%rowtype;
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  if not coalesce(public.driver_owns_onboarding_object(p_path), false) then raise exception 'Foto de vehículo inválida'; end if;
  perform public.driver_vehicle_photo_check_path_v1(v_uid, p_path);
  v := public.driver_vehicle_photo_lock_v1(v_uid);
  if exists (select 1 from public.driver_vehicle_photo_reviews r where r.driver_id = v_uid and r.path = p_path) then
    raise exception 'Toma una foto nueva';
  end if;
  if not (p_path = any (coalesce(v.photo_paths, '{}'))) then
    if cardinality(coalesce(v.photo_paths, '{}')) >= 4 then raise exception 'Ya tienes 4 fotos del vehículo'; end if;
    update public.driver_vehicles
    set photo_paths = array_append(coalesce(photo_paths, '{}'), p_path), updated_at = now()
    where id = v.id;
  end if;
  update public.driver_vehicle_photo_reviews set resolved_at = clock_timestamp(), answered_path = p_path
  where driver_id = v_uid and status in ('rejected','requested') and resolved_at is null;
  return jsonb_build_object('ok', true);
end $$;

revoke all on function public.admin_driver_vehicle_photos_v1(uuid, text) from public, anon;
revoke all on function public.admin_driver_vehicle_photos_review_v1(uuid, text, text, text, text) from public, anon;
revoke all on function public.admin_driver_vehicle_photos_replace_v1(uuid, text, text, text) from public, anon;
revoke all on function public.admin_driver_vehicle_photos_request_v1(uuid, text, text) from public, anon;
revoke all on function public.submit_my_vehicle_photo_v1(text) from public, anon;
grant execute on function public.admin_driver_vehicle_photos_v1(uuid, text) to authenticated;
grant execute on function public.admin_driver_vehicle_photos_review_v1(uuid, text, text, text, text) to authenticated;
grant execute on function public.admin_driver_vehicle_photos_replace_v1(uuid, text, text, text) to authenticated;
grant execute on function public.admin_driver_vehicle_photos_request_v1(uuid, text, text) to authenticated;
grant execute on function public.submit_my_vehicle_photo_v1(text) to authenticated;

-- ───────────── archivos ─────────────
-- Parte de 20261225164000: se añade la carpeta vehicle con el permiso de revisar documentos.
create or replace function public.admin_operator_can_upload_driver_file(p_name text)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select case
    when split_part(coalesce(p_name, ''), '/', 1) ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      and split_part(p_name, '/', 2) in ('profile', 'documents', 'vehicle')
    then coalesce(public.admin_can(
      case split_part(p_name, '/', 2) when 'profile' then 'drivers.edit' else 'drivers.review_documents' end,
      public.admin_zone_of_user(split_part(p_name, '/', 1)::uuid)), false)
    else false
  end;
$$;
revoke all on function public.admin_operator_can_upload_driver_file(text) from public, anon;
grant execute on function public.admin_operator_can_upload_driver_file(text) to authenticated;

-- ───────────── pedir otra foto de perfil (sin documento de identidad que la revise) ─────────────
alter table public.driver_profiles
  add column if not exists profile_photo_reupload_reason text,
  add column if not exists profile_photo_answered_path text,
  add column if not exists profile_photo_answered_at timestamptz;

create or replace function public.admin_driver_request_profile_photo_v1(
  p_driver_id uuid, p_reason text, p_channel text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_reason text := nullif(trim(coalesce(p_reason, '')), '');
begin
  perform public.driver_vehicle_photo_admin_check_v1(p_driver_id, 'drivers.review_documents', p_channel);
  if length(coalesce(v_reason, '')) < 5 then raise exception 'Indica el motivo'; end if;
  update public.driver_profiles
  set profile_photo_reupload_required = true, profile_photo_reupload_reason = v_reason, updated_at = now()
  where id = p_driver_id;
  if not found then raise exception 'Conductor no encontrado'; end if;
  insert into public.notifications(user_id, title, body, type, channel, metadata)
  values (p_driver_id, 'Necesitamos otra foto de perfil',
    left(v_reason, 250) || '. Hasta que la mandes no puedes recibir solicitudes.',
    'driver_document_review', lower(trim(p_channel)),
    jsonb_build_object('route', 'driver_documents', 'slot', 'profile', 'status', 'rejected',
      'channel', lower(trim(p_channel)), 'deep_link', 'express://driver-documents/profile'));
  perform public.admin_log_action('driver_profile_photo_requested', 'driver_profile', p_driver_id::text,
    jsonb_build_object('environment', lower(trim(p_channel)), 'reason', v_reason));
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.admin_driver_request_profile_photo_v1(uuid, text, text) from public, anon;
grant execute on function public.admin_driver_request_profile_photo_v1(uuid, text, text) to authenticated;

-- ───────────── qué se le pide al conductor (única fuente) ─────────────
-- Rechazado o pedido = pendiente. «pending» (ya la mandó y está en revisión) no cuenta.
-- Una parte rechazada cuya foto ya se cambió tampoco.
create or replace function public.driver_pending_photo_requests_v1(p_driver uuid)
returns jsonb language sql stable security definer set search_path to 'public' as $$
  with p as (
    select d.id, d.country_code, d.zone_id, d.profile_photo_path,
      d.profile_photo_reupload_required as flag, d.profile_photo_reupload_reason as flag_reason
    from public.driver_profiles d
    where d.id = p_driver
      and not exists (select 1 from auth.users a where a.id = d.id and a.email like 'sim-%@example.invalid')
  ), docs as (
    select x.id, x.requirement_id, x.status, x.front_object_path, x.back_object_path, x.selfie_object_path,
      case when jsonb_typeof(x.review_parts) = 'object' then x.review_parts else '{}'::jsonb end as parts,
      to_jsonb(x) as raw, r.label, r.code, r.sort_order, p.profile_photo_path
    from p
    join public.driver_documents x on x.driver_id = p.id
    join public.driver_document_requirements r on r.id = x.requirement_id and r.active
      and (r.zone_id is null or r.zone_id = p.zone_id)
      and (r.country_code is null or coalesce(p.country_code, '') = '' or upper(r.country_code) = upper(p.country_code))
  ), rejected as (
    select d.*, e.key as slot, nullif(trim(e.value->>'reason'), '') as reason
    from docs d cross join lateral jsonb_each(d.parts) e
    where e.key in ('front','back','selfie','profile') and e.value->>'status' = 'rejected'
      and (e.value->>'path' is null or e.value->>'path' is not distinct from case e.key
        when 'front' then d.front_object_path when 'back' then d.back_object_path
        when 'selfie' then d.selfie_object_path else d.profile_photo_path end)
  ), items as (
    select 1 as grupo, 0 as orden, 'profile' as kind, null::uuid as document_id, null::uuid as requirement_id,
      null::text as code, 'profile' as slot, 'Foto de perfil' as label,
      coalesce((select nullif(trim(flag_reason), '') from p where flag),
        (select reason from rejected where slot = 'profile' limit 1)) as reason
    where exists (select 1 from p where flag) or exists (select 1 from rejected where slot = 'profile')
    union all
    select 2, coalesce(sort_order, 100) * 10 + case slot when 'front' then 1 when 'back' then 2 else 3 end,
      'document', id, requirement_id, code, slot,
      label || case slot when 'front' then ', frente' when 'back' then ', reverso' else ', selfie' end, reason
    from rejected where slot <> 'profile'
    union all
    -- Documento rechazado entero (sin revisión por foto).
    select 2, coalesce(d.sort_order, 100) * 10, 'document', d.id, d.requirement_id, d.code, null, d.label,
      coalesce(nullif(trim(d.raw->>'rejection_reason'), ''),
        nullif(trim(substring(d.raw->>'notes' from '.*Motivo del rechazo: (.*)$')), ''))
    from docs d
    where d.status = 'rejected'
      and not exists (select 1 from jsonb_each(d.parts) e where e.value->>'status' = 'rejected')
    union all
    (select 3, 0, 'vehicle', null, null, null, 'vehicle', 'Foto del vehículo', nullif(trim(v.reason), '')
     from public.driver_vehicle_photo_reviews v join p on p.id = v.driver_id
     where v.status in ('rejected','requested') and v.resolved_at is null
     order by v.created_at desc limit 1)
  )
  select coalesce(jsonb_agg(jsonb_build_object('kind', kind, 'document_id', document_id,
      'requirement_id', requirement_id, 'requirement_code', code, 'slot', slot, 'label', label, 'reason', reason)
    order by grupo, orden), '[]'::jsonb)
  from items
$$;
revoke all on function public.driver_pending_photo_requests_v1(uuid) from public, anon, authenticated;
grant execute on function public.driver_pending_photo_requests_v1(uuid) to service_role;

create or replace function public.my_pending_photo_requests_v1()
returns jsonb language sql stable security definer set search_path to 'public' as $$
  select public.driver_pending_photo_requests_v1(auth.uid())
$$;
revoke all on function public.my_pending_photo_requests_v1() from public, anon;
grant execute on function public.my_pending_photo_requests_v1() to authenticated;

-- ───────────── sin fotos pendientes para estar en línea ─────────────
-- SECURITY INVOKER a propósito (como trg_driver_manual_review_guard): current_user distingue la app
-- conectándose (se le explica con un error) de una función, cron o fin de viaje (queda desconectado sin error).
create or replace function public.trg_driver_pending_photo_guard()
returns trigger language plpgsql set search_path to 'public' as $$
declare
  v_direct boolean := current_user in ('authenticated','anon');
  v_items jsonb;
  v_first text;
begin
  -- La app no puede quitarse sola el pedido de foto.
  if v_direct then
    new.profile_photo_reupload_required := old.profile_photo_reupload_required;
    new.profile_photo_reupload_reason := old.profile_photo_reupload_reason;
  end if;
  if coalesce(new.online_status, 'offline') = 'offline' then return new; end if;
  if v_direct then
    if new.id is distinct from auth.uid() then return new; end if;
    v_items := public.my_pending_photo_requests_v1();
  else
    -- Guardar otra cosa no desconecta aquí (puede haber un servicio en curso): lo hace driver_photo_disconnect_v1.
    if new.online_status <> 'online' or new.online_status is not distinct from old.online_status then return new; end if;
    v_items := public.driver_pending_photo_requests_v1(new.id);
  end if;
  if coalesce(v_items, '[]'::jsonb) = '[]'::jsonb then return new; end if;

  if v_direct and coalesce(old.online_status, 'offline') not in ('online','busy') then
    select nullif(trim(v_items->0->>'reason'), '') into v_first;
    raise exception 'Tienes algo pendiente: necesitamos que vuelvas a subir %.% Entra a Documentos para cargarla.',
      (select string_agg('«' || (e->>'label') || '»', ', ') from jsonb_array_elements(v_items) e),
      coalesce(' Motivo: ' || rtrim(v_first, '. ') || '.', '')
      using errcode = 'P0001', hint = 'driver_photo_requested', detail = 'driver_photo_requested';
  end if;
  new.online_status := 'offline';
  return new;
end $$;
revoke all on function public.trg_driver_pending_photo_guard() from public, anon, authenticated;
drop trigger if exists a3_driver_pending_photo_guard on public.driver_profiles;
create trigger a3_driver_pending_photo_guard
  before update of online_status, profile_photo_reupload_required, profile_photo_reupload_reason
  on public.driver_profiles
  for each row execute function public.trg_driver_pending_photo_guard();

-- Lo que el conductor mandó porque se le pidió, para avisar al panel.
create or replace function public.trg_driver_profile_photo_answered()
returns trigger language plpgsql set search_path to 'public' as $$
begin
  if old.profile_photo_reupload_required and new.profile_photo_path is distinct from old.profile_photo_path
     and auth.uid() = new.id then
    new.profile_photo_answered_path := new.profile_photo_path;
    new.profile_photo_answered_at := now();
  end if;
  return new;
end $$;
revoke all on function public.trg_driver_profile_photo_answered() from public, anon, authenticated;
drop trigger if exists trg_driver_profile_photo_answered on public.driver_profiles;
create trigger trg_driver_profile_photo_answered
  before update of profile_photo_path on public.driver_profiles
  for each row execute function public.trg_driver_profile_photo_answered();

-- Desconecta en el momento; con un servicio en curso se hace al terminarlo.
create or replace function public.driver_photo_disconnect_v1(p_driver uuid)
returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if p_driver is null or not exists (
    select 1 from public.driver_profiles d where d.id = p_driver and d.online_status in ('online','busy')) then
    return;
  end if;
  if public.driver_has_active_service_v1(p_driver)
     or public.driver_pending_photo_requests_v1(p_driver) = '[]'::jsonb then
    return;
  end if;
  update public.driver_profiles set online_status = 'offline', updated_at = now()
  where id = p_driver and online_status in ('online','busy');
end $$;
revoke all on function public.driver_photo_disconnect_v1(uuid) from public, anon, authenticated;

create or replace function public.trg_driver_photo_disconnect()
returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  if tg_table_name = 'driver_profiles' then
    perform public.driver_photo_disconnect_v1(new.id);
  else
    perform public.driver_photo_disconnect_v1(new.driver_id);
  end if;
  return null;
end $$;
revoke all on function public.trg_driver_photo_disconnect() from public, anon, authenticated;

drop trigger if exists zz_driver_photo_disconnect on public.driver_documents;
create trigger zz_driver_photo_disconnect after insert or update on public.driver_documents
  for each row execute function public.trg_driver_photo_disconnect();
drop trigger if exists zz_driver_photo_disconnect on public.driver_vehicle_photo_reviews;
create trigger zz_driver_photo_disconnect after insert or update on public.driver_vehicle_photo_reviews
  for each row execute function public.trg_driver_photo_disconnect();
drop trigger if exists zz_driver_photo_disconnect on public.driver_profiles;
create trigger zz_driver_photo_disconnect after update of profile_photo_reupload_required on public.driver_profiles
  for each row when (new.profile_photo_reupload_required)
  execute function public.trg_driver_photo_disconnect();

-- Fin de viaje o entrega: se comprueba al cerrar la transacción, para no estorbar a quien lo finaliza.
create or replace function public.trg_driver_photo_disconnect_after_service()
returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  begin
    if tg_table_name = 'trips' then
      perform public.driver_photo_disconnect_v1(new.driver_id);
    else
      perform public.driver_photo_disconnect_v1(new.courier_id);
    end if;
  exception when others then
    raise warning 'driver_photo_disconnect: %', sqlerrm; -- terminar un servicio nunca se bloquea
  end;
  return null;
end $$;
revoke all on function public.trg_driver_photo_disconnect_after_service() from public, anon, authenticated;
drop trigger if exists zz_driver_photo_after_service on public.trips;
create constraint trigger zz_driver_photo_after_service after update on public.trips
  deferrable initially deferred for each row
  when (new.status in ('completed','cancelled') and old.status is distinct from new.status)
  execute function public.trg_driver_photo_disconnect_after_service();
drop trigger if exists zz_driver_photo_after_service on public.delivery_requests;
create constraint trigger zz_driver_photo_after_service after update on public.delivery_requests
  deferrable initially deferred for each row
  when (new.status in ('delivered','cancelled') and old.status is distinct from new.status)
  execute function public.trg_driver_photo_disconnect_after_service();

-- ───────────── cambios puntuales en funciones que ya existen ─────────────
-- Si el texto esperado no está una sola vez, no se aplica nada.
do $mig$
declare
  x record; v_def text;
begin
  for x in select * from (values
    -- A quien tiene algo pendiente no se le encola un viaje siguiente.
    ('public.queued_dispatch_candidates_v1(public.ride_requests)',
     'and dp.online_status = ''busy''',
     'and dp.online_status = ''busy''
    and public.driver_pending_photo_requests_v1(dp.id) = ''[]''::jsonb'),
    -- La lista y la ficha del panel saben que falta una foto.
    ('public.admin_drivers_board_v1(text,uuid,text,text,integer,integer)',
     'select f.*, array_remove(case when f.approval_status = ''pending'' then array[',
     'select f.*, public.driver_pending_photo_requests_v1(f.user_id) as photo_requests,
      (case when public.driver_pending_photo_requests_v1(f.user_id) <> ''[]''::jsonb
        then array[''foto_pedida''] else array[]::text[] end) || array_remove(case when f.approval_status = ''pending'' then array[')
  ) t(fn, antes, despues) loop
    v_def := pg_get_functiondef(x.fn::regprocedure);
    if position(x.despues in v_def) > 0 then continue; end if;
    if length(v_def) - length(replace(v_def, x.antes, '')) <> length(x.antes) then
      raise exception 'Texto esperado no encontrado una sola vez en %', x.fn;
    end if;
    execute replace(v_def, x.antes, x.despues);
  end loop;
end $mig$;

-- ───────────── aviso «Documento por revisar» del panel ─────────────
-- Parte de la definición de 20261225100000; solo cambia el último bloque.
create or replace function public.admin_push_tick_v1()
returns void language plpgsql security definer set search_path to 'public' as $$
declare r record;
begin
  if not exists (select 1 from public.admin_push_tokens) then return; end if;
  delete from public.admin_push_sent where created_at < now() - interval '30 days' and key not like 'photo:%';

  -- Pedidos y envíos sin repartidor después de 5 minutos. Con ofertas por elegir, decide el cliente.
  for r in
    select d.id, d.channel, d.pickup_address, o.id as order_id, m.name as merchant,
           coalesce(o.zone_id, public.service_zone_id_for_point(d.pickup_latitude::numeric, d.pickup_longitude::numeric)) as zone_id
    from public.delivery_requests d
    left join public.marketplace_orders o on o.id = d.marketplace_order_id
    left join public.marketplace_merchants m on m.id = o.merchant_id
    where d.status = 'searching' and d.courier_id is null
      and d.created_at between now() - interval '3 hours' and now() - interval '5 minutes'
      and not exists (select 1 from public.admin_push_sent s where s.key = 'courier:' || d.id)
      and not exists (select 1 from public.delivery_driver_offers f
        where f.delivery_id = d.id and f.status = 'pending' and (f.expires_at is null or f.expires_at > now()))
  loop
    perform public.admin_push_send_v1('courier:' || r.id, r.channel, r.zone_id, 'delivery.view', 'courier', r.id::text,
      case when r.order_id is null then 'Envío' else 'Pedido' end || ' sin repartidor',
      '#' || upper(left(coalesce(r.order_id, r.id)::text, 6)) || ' · ' || coalesce(r.merchant, r.pickup_address, ''));
  end loop;

  -- Local que no acepta el pedido en 5 minutos.
  for r in
    select o.id, o.channel, o.zone_id, m.name as merchant
    from public.marketplace_orders o join public.marketplace_merchants m on m.id = o.merchant_id
    where o.accepted_at is null and o.status not in ('delivered', 'cancelled')
      and o.created_at > now() - interval '3 hours' and o.updated_at <= now() - interval '5 minutes'
      and public.merchant_order_needs_accept_v1(o)
      and not exists (select 1 from public.admin_push_sent s where s.key = 'merchant:' || o.id)
  loop
    perform public.admin_push_send_v1('merchant:' || r.id, r.channel, r.zone_id, 'delivery_orders.view', 'merchant', r.id::text,
      'El local no responde', r.merchant || ' no acepta el pedido #' || upper(left(r.id::text, 6)));
  end loop;

  -- Conductor nuevo: se espera 5 minutos por si la aprobación automática lo resuelve sola.
  for r in
    select d.id, d.zone_id, u.full_name, d.onboarding_completed_at as at
    from public.driver_profiles d join public.users u on u.id = d.id
    where d.approval_status = 'pending'
      and d.onboarding_completed_at between now() - interval '1 day' and now() - interval '5 minutes'
  loop
    perform public.admin_push_send_v1('driver:' || r.id || ':' || extract(epoch from r.at)::bigint,
      public.admin_user_runtime_environment(r.id), r.zone_id, 'drivers.approve', 'driver', r.id::text,
      'Conductor nuevo por revisar', coalesce(nullif(trim(r.full_name), ''), 'Conductor'));
  end loop;

  -- Fotos NUEVAS que subió el conductor (o un caso de duplicado por revisar). Cada foto se avisa una
  -- sola vez; aprobar, rechazar, pedir o reabrir desde el panel no avisa: esas partes llevan reviewed_by.
  for r in
    with docs as (
      select d.id, d.driver_id, d.status, d.updated_at, d.reviewed_by,
        d.front_object_path, d.back_object_path, d.selfie_object_path,
        case when jsonb_typeof(d.review_parts) = 'object' then d.review_parts else '{}'::jsonb end as parts,
        coalesce(q.label, 'Documento') as label
      from public.driver_documents d
      join public.driver_profiles p on p.id = d.driver_id
        -- En el alta ya avisa «Conductor nuevo»; aquí, lo que se sube después.
        and (p.approval_status <> 'pending' or p.onboarding_completed_at < d.updated_at - interval '1 hour')
      left join public.driver_document_requirements q on q.id = d.requirement_id
    ), items as (
      select d.driver_id, e.value->>'path' as ref, d.label, d.updated_at as at
      from docs d cross join lateral jsonb_each(d.parts) e
      where e.value->>'status' = 'pending' and e.value->>'reviewed_by' is null and e.value->>'path' is not null
      union all
      select d.driver_id, coalesce(d.front_object_path, d.back_object_path, d.selfie_object_path), d.label, d.updated_at
      from docs d where d.parts = '{}'::jsonb and d.status = 'pending' and d.reviewed_by is null
      union all
      select d.driver_id, 'case:' || c.id, d.label, c.created_at
      from docs d join public.document_review_cases c on c.document_id = d.id and c.status = 'pending'
      union all
      select v.driver_id, v.answered_path, 'Foto del vehículo', v.resolved_at
      from public.driver_vehicle_photo_reviews v
      where v.answered_path is not null and not exists (
        select 1 from public.driver_vehicle_photo_reviews k
        where k.driver_id = v.driver_id and k.path = v.answered_path)
      union all
      select p.id, p.profile_photo_answered_path, 'Foto de perfil', p.profile_photo_answered_at
      from public.driver_profiles p where p.profile_photo_answered_path is not null
    )
    select i.driver_id, p.zone_id, u.full_name,
           string_agg(distinct i.label, ', ') as labels, array_agg(distinct i.ref) as refs
    from items i
    join public.driver_profiles p on p.id = i.driver_id
    join public.users u on u.id = i.driver_id
    where i.ref is not null and i.at between now() - interval '1 day' and now() - interval '5 minutes'
      -- Tiene que ser un archivo nuevo y del conductor: reabrir una foto vieja no lo es, y la que
      -- subió el administrador («Actualizar») tampoco es una foto por revisar.
      and not exists (select 1 from storage.objects o where o.bucket_id = 'driver-onboarding' and o.name = i.ref
        and (o.created_at < now() - interval '1 day' or (o.owner_id is not null and o.owner_id <> i.driver_id::text)))
      and not exists (select 1 from public.admin_push_sent s where s.key = 'photo:' || i.ref)
    group by 1, 2, 3
  loop
    perform public.admin_push_send_v1('document:' || r.driver_id || ':' || md5(array_to_string(r.refs, '|')),
      public.admin_user_runtime_environment(r.driver_id), r.zone_id, 'drivers.review_documents', 'document', r.driver_id::text,
      'Documento por revisar', coalesce(nullif(trim(r.full_name), ''), 'Conductor') || ' · ' || r.labels);
    insert into public.admin_push_sent(key) select 'photo:' || x from unnest(r.refs) x on conflict do nothing;
  end loop;
exception when others then
  raise warning 'admin_push_tick_v1: %', sqlerrm;
end $$;
revoke all on function public.admin_push_tick_v1() from public, anon, authenticated;

-- Lo que ya estaba pendiente antes de esta migración ya se avisó con la regla anterior: no se repite.
insert into public.admin_push_sent(key)
select 'photo:' || x.ref
from (
  select e.value->>'path' as ref, d.updated_at as at
  from public.driver_documents d
  cross join lateral jsonb_each(case when jsonb_typeof(d.review_parts) = 'object' then d.review_parts else '{}'::jsonb end) e
  where e.value->>'status' = 'pending' and e.value->>'path' is not null
  union all
  select coalesce(d.front_object_path, d.back_object_path, d.selfie_object_path), d.updated_at
  from public.driver_documents d where d.status = 'pending'
) x
where x.ref is not null and x.at <= now() - interval '5 minutes'
on conflict do nothing;
