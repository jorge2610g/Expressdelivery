-- Orden del propietario: cada tutorial del conductor tiene su propia ciudad y su propio
-- entorno (Prueba o Producción), como los demás módulos. Hasta hoy un mismo video servía
-- para todas las ciudades y los dos entornos. Cada ciudad y entorno recibe su copia, con
-- el avance de sus conductores, así nadie pierde videos ni vuelve a ver los obligatorios.

alter table public.driver_tutorials add column channel text not null default 'production'
  check (channel in ('preview','production'));

-- Lo que cada conductor ve y completó hoy, para comprobar al final que no cambia.
create temp table tutorial_antes as
select d.id, count(*) as videos, count(*) filter (where v.completed) as completos, count(v.user_id) as vistos
from public.driver_profiles d
join public.driver_tutorials t on cardinality(t.zone_ids) = 0 or d.zone_id = any(t.zone_ids)
left join public.driver_tutorial_views v on v.tutorial_id = t.id and v.user_id = d.id
where d.zone_id is not null group by d.id;

create temp table tutorial_copias as
select t.id as origen, z.id as zona, e.channel,
       case when row_number() over (partition by t.id order by (e.channel = 'production') desc,
              (select count(*) from public.driver_profiles d where d.zone_id = z.id) desc, z.id) = 1
            then t.id else gen_random_uuid() end as id
from public.driver_tutorials t
join public.service_zones z on cardinality(t.zone_ids) = 0 or z.id = any(t.zone_ids)
cross join (values ('production'), ('preview')) e(channel);

insert into public.driver_tutorials(id, title, description, steps, category, video_path, thumbnail_path,
  duration_seconds, zone_ids, sort_order, published, required, created_by, created_at, updated_at, channel)
select c.id, t.title, t.description, t.steps, t.category, t.video_path, t.thumbnail_path,
  t.duration_seconds, array[c.zona], t.sort_order, t.published, t.required, t.created_by, t.created_at, t.updated_at, c.channel
from tutorial_copias c join public.driver_tutorials t on t.id = c.origen
where c.id <> c.origen;

update public.driver_tutorials t set zone_ids = array[c.zona], channel = c.channel
from tutorial_copias c where c.id = t.id and c.origen = t.id;

-- El avance pasa a la copia de la ciudad y el entorno de cada conductor.
update public.driver_tutorial_views v set tutorial_id = c.id
from tutorial_copias c, public.driver_profiles d
where c.origen = v.tutorial_id and c.id <> c.origen and d.id = v.user_id
  and d.zone_id = c.zona and public.feature_switch_env_v1(d.id) = c.channel;

do $$
begin
  if exists (
    select 1 from tutorial_antes a left join (
      select d.id, count(*) as videos, count(*) filter (where v.completed) as completos, count(v.user_id) as vistos
      from public.driver_profiles d
      join public.driver_tutorials t on d.zone_id = any(t.zone_ids) and t.channel = public.feature_switch_env_v1(d.id)
      left join public.driver_tutorial_views v on v.tutorial_id = t.id and v.user_id = d.id
      group by d.id) b using (id)
    where (a.videos, a.completos, a.vistos) is distinct from (b.videos, b.completos, b.vistos)
  ) then raise exception 'Algún conductor perdería videos o avance'; end if;
end $$;
drop table tutorial_antes, tutorial_copias;

alter table public.driver_tutorials alter column zone_ids drop default;
alter table public.driver_tutorials add constraint driver_tutorials_una_ciudad check (cardinality(zone_ids) = 1);

-- App: cada conductor ve los de su ciudad y su entorno.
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
      'sort_order', t.sort_order,
      'progress_seconds', coalesce(v.progress_seconds, 0), 'completed', coalesce(v.completed, false),
      'is_new', v.user_id is null, 'required', t.required
    ) order by t.required desc, t.sort_order, t.created_at desc), '[]'::jsonb)
  into v_items
  from public.driver_tutorials t
  left join public.driver_tutorial_views v on v.tutorial_id = t.id and v.user_id = v_uid
  where t.published and v_zone = any(t.zone_ids) and t.channel = public.feature_switch_env_v1(v_uid);
  return jsonb_build_object('items', v_items,
    'new_count', (select count(*) from jsonb_array_elements(v_items) e where (e->>'is_new')::boolean));
end; $$;

create or replace function public.driver_tutorial_gate_v1()
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_zone uuid; v_env text; v_pending jsonb;
begin
  if v_uid is null then return jsonb_build_object('blocked', false, 'pending', '[]'::jsonb); end if;
  select dp.zone_id into v_zone from public.driver_profiles dp where dp.id = v_uid;
  if not found then return jsonb_build_object('blocked', false, 'pending', '[]'::jsonb); end if;
  v_env := public.feature_switch_env_v1(v_uid);
  if not public.feature_switch_enabled_v1('driver_tutorials_required_enabled', v_uid, v_zone, v_env) then
    return jsonb_build_object('blocked', false, 'pending', '[]'::jsonb);
  end if;
  if exists (select 1 from public.trips x where x.driver_id = v_uid and x.status = 'completed')
     or exists (select 1 from public.delivery_requests d where d.courier_id = v_uid and d.status = 'delivered')
     or exists (select 1 from public.marketplace_orders m where m.assigned_driver_id = v_uid and m.status = 'delivered') then
    return jsonb_build_object('blocked', false, 'pending', '[]'::jsonb);
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'title', t.title) order by t.sort_order, t.created_at), '[]'::jsonb)
  into v_pending
  from public.driver_tutorials t
  left join public.driver_tutorial_views v on v.tutorial_id = t.id and v.user_id = v_uid
  where t.published and t.required
    and v_zone = any(t.zone_ids) and t.channel = v_env
    and coalesce(v.completed, false) = false;
  return jsonb_build_object('blocked', jsonb_array_length(v_pending) > 0, 'pending', v_pending);
end; $$;

create or replace function public.driver_tutorial_progress_v1(p_tutorial_id uuid, p_progress_seconds integer, p_completed boolean default false)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_zone uuid;
begin
  if v_uid is null then raise exception 'Inicia sesión'; end if;
  select dp.zone_id into v_zone from public.driver_profiles dp where dp.id = v_uid;
  if not found then raise exception 'Solo para conductores'; end if;
  if not exists (select 1 from public.driver_tutorials t where t.id = p_tutorial_id and t.published
      and v_zone = any(t.zone_ids) and t.channel = public.feature_switch_env_v1(v_uid)) then
    raise exception 'Tutorial no disponible';
  end if;
  insert into public.driver_tutorial_views(user_id, tutorial_id, progress_seconds, completed)
  values (v_uid, p_tutorial_id, greatest(0, coalesce(p_progress_seconds, 0)), coalesce(p_completed, false))
  on conflict (user_id, tutorial_id) do update set
    progress_seconds = greatest(0, coalesce(p_progress_seconds, 0)),
    completed = public.driver_tutorial_views.completed or coalesce(p_completed, false),
    updated_at = now();
  return jsonb_build_object('ok', true);
end; $$;

-- Panel: los de la ciudad y el entorno elegidos. Sin ellos (panel anterior), todos.
drop function public.admin_driver_tutorials_v1();
create function public.admin_driver_tutorials_v1(p_channel text default null, p_zone_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
begin
  if not public.driver_tutorial_is_super_admin_v1() then raise exception 'Solo el administrador principal gestiona tutoriales'; end if;
  if p_channel is not null then perform public.admin_assert_environment(p_channel); end if;
  return jsonb_build_object(
    'tutorials', coalesce((select jsonb_agg(jsonb_build_object(
        'id', t.id, 'title', t.title, 'description', t.description, 'steps', to_jsonb(t.steps),
        'category', t.category, 'video_path', t.video_path, 'thumbnail_path', t.thumbnail_path,
        'duration_seconds', t.duration_seconds, 'zone_ids', to_jsonb(t.zone_ids), 'channel', t.channel,
        'sort_order', t.sort_order, 'published', t.published, 'required', t.required, 'created_at', t.created_at,
        'views', (select count(*) from public.driver_tutorial_views v where v.tutorial_id = t.id),
        'completed', (select count(*) from public.driver_tutorial_views v where v.tutorial_id = t.id and v.completed)
      ) order by t.sort_order, t.created_at desc) from public.driver_tutorials t
      where (p_channel is null and public.admin_environment_allowed(t.channel) or t.channel = p_channel)
        and (p_zone_id is null or p_zone_id = any(t.zone_ids))), '[]'::jsonb),
    'zones', coalesce((select jsonb_agg(jsonb_build_object('id', z.id, 'name', z.name, 'city', z.city, 'country_code', z.country_code)
        order by z.country_code, z.name) from public.service_zones z where z.active), '[]'::jsonb));
end; $$;
revoke all on function public.admin_driver_tutorials_v1(text, uuid) from public, anon;
grant execute on function public.admin_driver_tutorials_v1(text, uuid) to authenticated, service_role;

-- Un video nuevo entra en la ciudad y el entorno elegidos. El panel anterior podía mandar
-- varias ciudades (o ninguna = todas): se guarda uno por ciudad, en Producción.
drop function public.admin_save_driver_tutorial_v1(uuid, text, text, text[], text, text, text, integer, uuid[], integer, boolean, boolean);
create function public.admin_save_driver_tutorial_v1(p_id uuid, p_title text, p_description text, p_steps text[],
  p_category text, p_video_path text, p_thumbnail_path text, p_duration_seconds integer, p_zone_ids uuid[],
  p_sort_order integer, p_published boolean, p_required boolean default false, p_channel text default 'production')
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_id uuid; v_channel text; v_zones uuid[] := coalesce(p_zone_ids, '{}'); v_steps text[];
begin
  if not public.driver_tutorial_is_super_admin_v1() then raise exception 'Solo el administrador principal gestiona tutoriales'; end if;
  if p_title is null or char_length(btrim(p_title)) < 3 then raise exception 'El título debe tener al menos 3 letras'; end if;
  if coalesce(p_category, 'general') not in ('primeros_pasos','viajes','billetera','seguridad','general') then raise exception 'Categoría inválida'; end if;
  if cardinality(v_zones) > 0 and (select count(*) from public.service_zones z where z.id = any(v_zones)) <> cardinality(v_zones) then
    raise exception 'Hay una zona que no existe';
  end if;
  select coalesce(array_agg(btrim(s)) filter (where btrim(s) <> ''), '{}') into v_steps from unnest(coalesce(p_steps, '{}')) s;
  if p_id is null then
    v_channel := public.admin_assert_environment(p_channel);
    if p_video_path is null or btrim(p_video_path) = '' then raise exception 'Falta el video'; end if;
    if cardinality(v_zones) = 0 then select array_agg(z.id) into v_zones from public.service_zones z where z.active; end if;
    insert into public.driver_tutorials(title, description, steps, category, video_path, thumbnail_path, duration_seconds,
                                        zone_ids, channel, sort_order, published, required, created_by)
    select btrim(p_title), nullif(btrim(coalesce(p_description,'')), ''), v_steps, coalesce(p_category,'general'),
           btrim(p_video_path), nullif(btrim(coalesce(p_thumbnail_path,'')), ''), p_duration_seconds,
           array[z], v_channel, coalesce(p_sort_order, 0), coalesce(p_published, true), coalesce(p_required, false), auth.uid()
    from unnest(v_zones) z;
    select t.id into v_id from public.driver_tutorials t
     where t.video_path = btrim(p_video_path) and t.channel = v_channel and t.zone_ids = array[v_zones[1]]
     order by t.created_at desc limit 1;
  else
    select t.channel into v_channel from public.driver_tutorials t where t.id = p_id;
    if not found then raise exception 'Tutorial no encontrado'; end if;
    perform public.admin_assert_environment(v_channel);
    if cardinality(v_zones) <> 1 then raise exception 'Cada tutorial es de una sola ciudad'; end if;
    update public.driver_tutorials set
      title = btrim(p_title), description = nullif(btrim(coalesce(p_description,'')), ''), steps = v_steps,
      category = coalesce(p_category,'general'),
      video_path = coalesce(nullif(btrim(coalesce(p_video_path,'')), ''), video_path),
      thumbnail_path = coalesce(nullif(btrim(coalesce(p_thumbnail_path,'')), ''), thumbnail_path),
      duration_seconds = coalesce(p_duration_seconds, duration_seconds),
      zone_ids = v_zones, sort_order = coalesce(p_sort_order, 0), published = coalesce(p_published, true),
      required = coalesce(p_required, false),
      updated_at = now()
    where id = p_id returning id into v_id;
  end if;
  perform public.admin_log_action('driver_tutorial_saved', 'driver_tutorial', v_id::text,
    jsonb_build_object('title', p_title, 'zones', cardinality(v_zones), 'channel', v_channel,
                       'published', coalesce(p_published, true), 'required', coalesce(p_required, false)));
  return jsonb_build_object('ok', true, 'id', v_id);
end; $$;
revoke all on function public.admin_save_driver_tutorial_v1(uuid, text, text, text[], text, text, text, integer, uuid[], integer, boolean, boolean, text) from public, anon;
grant execute on function public.admin_save_driver_tutorial_v1(uuid, text, text, text[], text, text, text, integer, uuid[], integer, boolean, boolean, text) to authenticated, service_role;

-- Las copias comparten el archivo: el panel solo lo borra cuando ninguna otra lo usa.
create or replace function public.admin_delete_driver_tutorial_v1(p_id uuid)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare v_video text; v_thumb text; v_channel text;
begin
  if not public.driver_tutorial_is_super_admin_v1() then raise exception 'Solo el administrador principal gestiona tutoriales'; end if;
  select t.channel into v_channel from public.driver_tutorials t where t.id = p_id;
  if not found then raise exception 'Tutorial no encontrado'; end if;
  perform public.admin_assert_environment(v_channel);
  delete from public.driver_tutorials where id = p_id returning video_path, thumbnail_path into v_video, v_thumb;
  if exists (select 1 from public.driver_tutorials t where t.video_path = v_video) then v_video := null; end if;
  if exists (select 1 from public.driver_tutorials t where t.thumbnail_path = v_thumb) then v_thumb := null; end if;
  perform public.admin_log_action('driver_tutorial_deleted', 'driver_tutorial', p_id::text, '{}'::jsonb);
  return jsonb_build_object('ok', true, 'video_path', v_video, 'thumbnail_path', v_thumb);
end; $$;
