-- Tutoriales en video para el conductor: los sube el super administrador desde el panel
-- y cada conductor ve los de su zona. Sin interruptor (no mueve dinero ni asignación).

create table if not exists public.driver_tutorials (
  id uuid primary key default gen_random_uuid(),
  title text not null check (char_length(btrim(title)) between 3 and 120),
  description text,
  steps text[] not null default '{}',
  category text not null default 'general'
    check (category in ('primeros_pasos','viajes','billetera','seguridad','general')),
  video_path text not null,
  thumbnail_path text,
  duration_seconds integer check (duration_seconds is null or duration_seconds >= 0),
  zone_ids uuid[] not null default '{}',  -- vacío = todas las zonas
  sort_order integer not null default 0,
  published boolean not null default true,
  created_by uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.driver_tutorial_views (
  user_id uuid not null,
  tutorial_id uuid not null references public.driver_tutorials(id) on delete cascade,
  progress_seconds integer not null default 0,
  completed boolean not null default false,
  first_seen_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (user_id, tutorial_id)
);

alter table public.driver_tutorials enable row level security;
alter table public.driver_tutorial_views enable row level security;
revoke all on public.driver_tutorials, public.driver_tutorial_views from anon, authenticated;

create or replace function public.driver_tutorial_is_super_admin_v1()
returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.admin_users a join public.users u on u.id = a.user_id
    where a.user_id = auth.uid() and a.active = true and u.account_status = 'active'
      and a.access_role = 'super_admin');
$$;
revoke all on function public.driver_tutorial_is_super_admin_v1() from public, anon;
grant execute on function public.driver_tutorial_is_super_admin_v1() to authenticated;

-- Almacenamiento privado: cualquier sesión inicia reproducción con URL firmada; solo el super administrador sube o borra.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('driver-tutorials', 'driver-tutorials', false, 209715200,
        array['video/mp4','video/webm','video/quicktime','image/jpeg','image/png','image/webp'])
on conflict (id) do update set file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types, public = false;

drop policy if exists driver_tutorials_read on storage.objects;
create policy driver_tutorials_read on storage.objects for select to authenticated
  using (bucket_id = 'driver-tutorials');
drop policy if exists driver_tutorials_insert on storage.objects;
create policy driver_tutorials_insert on storage.objects for insert to authenticated
  with check (bucket_id = 'driver-tutorials' and public.driver_tutorial_is_super_admin_v1());
drop policy if exists driver_tutorials_update on storage.objects;
create policy driver_tutorials_update on storage.objects for update to authenticated
  using (bucket_id = 'driver-tutorials' and public.driver_tutorial_is_super_admin_v1());
drop policy if exists driver_tutorials_delete on storage.objects;
create policy driver_tutorials_delete on storage.objects for delete to authenticated
  using (bucket_id = 'driver-tutorials' and public.driver_tutorial_is_super_admin_v1());

-- Conductor: videos de su zona (publicados) con su progreso.
create or replace function public.driver_tutorials_v1()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_zone uuid; v_items jsonb;
begin
  if v_uid is null then return jsonb_build_object('items','[]'::jsonb,'new_count',0); end if;
  select dp.zone_id into v_zone from public.driver_profiles dp where dp.id = v_uid;
  if not found then return jsonb_build_object('items','[]'::jsonb,'new_count',0); end if;
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', t.id, 'title', t.title, 'description', t.description, 'steps', to_jsonb(t.steps),
      'category', t.category, 'video_path', t.video_path, 'thumbnail_path', t.thumbnail_path,
      'duration_seconds', t.duration_seconds, 'created_at', t.created_at,
      'progress_seconds', coalesce(v.progress_seconds, 0), 'completed', coalesce(v.completed, false),
      'is_new', v.user_id is null
    ) order by t.sort_order, t.created_at desc), '[]'::jsonb)
  into v_items
  from public.driver_tutorials t
  left join public.driver_tutorial_views v on v.tutorial_id = t.id and v.user_id = v_uid
  where t.published and (cardinality(t.zone_ids) = 0 or v_zone = any(t.zone_ids));
  return jsonb_build_object('items', v_items,
    'new_count', (select count(*) from jsonb_array_elements(v_items) e where (e->>'is_new')::boolean));
end; $$;
revoke all on function public.driver_tutorials_v1() from public, anon;
grant execute on function public.driver_tutorials_v1() to authenticated;

create or replace function public.driver_tutorial_progress_v1(p_tutorial_id uuid, p_progress_seconds integer, p_completed boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Inicia sesión'; end if;
  if not exists (select 1 from public.driver_profiles where id = v_uid) then raise exception 'Solo para conductores'; end if;
  if not exists (select 1 from public.driver_tutorials where id = p_tutorial_id and published) then raise exception 'Tutorial no disponible'; end if;
  insert into public.driver_tutorial_views(user_id, tutorial_id, progress_seconds, completed)
  values (v_uid, p_tutorial_id, greatest(0, coalesce(p_progress_seconds, 0)), coalesce(p_completed, false))
  on conflict (user_id, tutorial_id) do update set
    progress_seconds = greatest(0, coalesce(p_progress_seconds, 0)),
    completed = public.driver_tutorial_views.completed or coalesce(p_completed, false),
    updated_at = now();
  return jsonb_build_object('ok', true);
end; $$;
revoke all on function public.driver_tutorial_progress_v1(uuid, integer, boolean) from public, anon;
grant execute on function public.driver_tutorial_progress_v1(uuid, integer, boolean) to authenticated;

-- Panel (solo super administrador).
create or replace function public.admin_driver_tutorials_v1()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.driver_tutorial_is_super_admin_v1() then raise exception 'Solo el administrador principal gestiona tutoriales'; end if;
  return jsonb_build_object(
    'tutorials', coalesce((select jsonb_agg(jsonb_build_object(
        'id', t.id, 'title', t.title, 'description', t.description, 'steps', to_jsonb(t.steps),
        'category', t.category, 'video_path', t.video_path, 'thumbnail_path', t.thumbnail_path,
        'duration_seconds', t.duration_seconds, 'zone_ids', to_jsonb(t.zone_ids), 'sort_order', t.sort_order,
        'published', t.published, 'created_at', t.created_at,
        'views', (select count(*) from public.driver_tutorial_views v where v.tutorial_id = t.id),
        'completed', (select count(*) from public.driver_tutorial_views v where v.tutorial_id = t.id and v.completed)
      ) order by t.sort_order, t.created_at desc) from public.driver_tutorials t), '[]'::jsonb),
    'zones', coalesce((select jsonb_agg(jsonb_build_object('id', z.id, 'name', z.name, 'city', z.city, 'country_code', z.country_code)
        order by z.country_code, z.name) from public.service_zones z where z.active), '[]'::jsonb));
end; $$;
revoke all on function public.admin_driver_tutorials_v1() from public, anon;
grant execute on function public.admin_driver_tutorials_v1() to authenticated;

create or replace function public.admin_save_driver_tutorial_v1(
  p_id uuid, p_title text, p_description text, p_steps text[], p_category text,
  p_video_path text, p_thumbnail_path text, p_duration_seconds integer,
  p_zone_ids uuid[], p_sort_order integer, p_published boolean)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_zones uuid[] := coalesce(p_zone_ids, '{}'); v_steps text[];
begin
  if not public.driver_tutorial_is_super_admin_v1() then raise exception 'Solo el administrador principal gestiona tutoriales'; end if;
  if p_title is null or char_length(btrim(p_title)) < 3 then raise exception 'El título debe tener al menos 3 letras'; end if;
  if coalesce(p_category, 'general') not in ('primeros_pasos','viajes','billetera','seguridad','general') then raise exception 'Categoría inválida'; end if;
  if cardinality(v_zones) > 0 and (select count(*) from public.service_zones z where z.id = any(v_zones)) <> cardinality(v_zones) then
    raise exception 'Hay una zona que no existe';
  end if;
  select coalesce(array_agg(btrim(s)) filter (where btrim(s) <> ''), '{}') into v_steps from unnest(coalesce(p_steps, '{}')) s;
  if p_id is null then
    if p_video_path is null or btrim(p_video_path) = '' then raise exception 'Falta el video'; end if;
    insert into public.driver_tutorials(title, description, steps, category, video_path, thumbnail_path, duration_seconds,
                                        zone_ids, sort_order, published, created_by)
    values (btrim(p_title), nullif(btrim(coalesce(p_description,'')), ''), v_steps, coalesce(p_category,'general'),
            btrim(p_video_path), nullif(btrim(coalesce(p_thumbnail_path,'')), ''), p_duration_seconds,
            v_zones, coalesce(p_sort_order, 0), coalesce(p_published, true), auth.uid())
    returning id into v_id;
  else
    update public.driver_tutorials set
      title = btrim(p_title), description = nullif(btrim(coalesce(p_description,'')), ''), steps = v_steps,
      category = coalesce(p_category,'general'),
      video_path = coalesce(nullif(btrim(coalesce(p_video_path,'')), ''), video_path),
      thumbnail_path = coalesce(nullif(btrim(coalesce(p_thumbnail_path,'')), ''), thumbnail_path),
      duration_seconds = coalesce(p_duration_seconds, duration_seconds),
      zone_ids = v_zones, sort_order = coalesce(p_sort_order, 0), published = coalesce(p_published, true),
      updated_at = now()
    where id = p_id returning id into v_id;
    if v_id is null then raise exception 'Tutorial no encontrado'; end if;
  end if;
  perform public.admin_log_action('driver_tutorial_saved', 'driver_tutorial', v_id::text,
    jsonb_build_object('title', p_title, 'zones', cardinality(v_zones), 'published', coalesce(p_published, true)));
  return jsonb_build_object('ok', true, 'id', v_id);
end; $$;
revoke all on function public.admin_save_driver_tutorial_v1(uuid, text, text, text[], text, text, text, integer, uuid[], integer, boolean) from public, anon;
grant execute on function public.admin_save_driver_tutorial_v1(uuid, text, text, text[], text, text, text, integer, uuid[], integer, boolean) to authenticated;

create or replace function public.admin_delete_driver_tutorial_v1(p_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_video text; v_thumb text;
begin
  if not public.driver_tutorial_is_super_admin_v1() then raise exception 'Solo el administrador principal gestiona tutoriales'; end if;
  delete from public.driver_tutorials where id = p_id returning video_path, thumbnail_path into v_video, v_thumb;
  if not found then raise exception 'Tutorial no encontrado'; end if;
  perform public.admin_log_action('driver_tutorial_deleted', 'driver_tutorial', p_id::text, '{}'::jsonb);
  return jsonb_build_object('ok', true, 'video_path', v_video, 'thumbnail_path', v_thumb);
end; $$;
revoke all on function public.admin_delete_driver_tutorial_v1(uuid) from public, anon;
grant execute on function public.admin_delete_driver_tutorial_v1(uuid) to authenticated;
