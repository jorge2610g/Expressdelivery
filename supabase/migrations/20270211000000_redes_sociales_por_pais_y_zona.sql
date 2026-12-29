-- Pedido del propietario: las redes sociales del menú (TikTok, Facebook, Instagram) se dividen
-- por país y por ciudad. Hasta hoy era una sola lista para todos.
--
-- Mismo orden que los interruptores por alcance: gana la ciudad, luego el país, luego lo general.
-- Se decide red por red:
--   * sin fila en la ciudad o el país = se usa lo del nivel de arriba;
--   * fila con enlace                  = se usa ese enlace;
--   * fila con enlace vacío            = ese botón no se muestra ahí.
-- Los enlaces de hoy quedan como generales: nadie pierde los suyos hasta que se carguen otros.
-- Siguen siendo comunes a Prueba y Producción, como hasta ahora.
--
-- La app instalada (1.6.30 y anteriores) llama a app_social_links_public_v1() sin decir su ciudad:
-- la ciudad sale de la cuenta, así que no necesita una versión nueva.

alter table public.app_social_links
  add column country_code text references public.service_countries(country_code) on update cascade on delete cascade,
  add column zone_id uuid references public.service_zones(id) on delete cascade,
  add constraint app_social_links_un_solo_alcance check (country_code is null or zone_id is null);

alter table public.app_social_links drop constraint app_social_links_audience_network_key;
create unique index app_social_links_alcance_key on public.app_social_links
  (audience, network, coalesce(country_code, ''), coalesce(zone_id, '00000000-0000-0000-0000-000000000000'::uuid));

-- Enlaces que se ven en una ciudad (sin ciudad, los generales). Solo los no vacíos.
create function public.app_social_links_for_zone_v1(p_audience text, p_zone_id uuid)
returns jsonb language sql stable security definer set search_path = '' as $$
  select coalesce(jsonb_object_agg(x.network, x.url) filter (where x.url <> ''), '{}'::jsonb)
  from (
    select distinct on (l.network) l.network, l.url
    from public.app_social_links l
    left join public.service_zones z on z.id = p_zone_id
    where l.audience = p_audience
      and (l.zone_id = z.id
           or (l.zone_id is null and l.country_code = upper(z.country_code))
           or (l.zone_id is null and l.country_code is null))
    order by l.network, (l.zone_id is not null) desc, (l.country_code is not null) desc
  ) x;
$$;
revoke all on function public.app_social_links_for_zone_v1(text, uuid) from public, anon, authenticated;

-- App: la misma función de siempre. Pasajero: donde está su teléfono (users.last_zone_id).
-- Conductor: la ciudad en la que está registrado. Si falta una, se usa la otra.
create or replace function public.app_social_links_public_v1()
returns jsonb language sql stable security definer set search_path = '' as $$
  with yo as (
    select (select u.last_zone_id from public.users u where u.id = auth.uid()) as donde_esta,
           (select d.zone_id from public.driver_profiles d where d.id = auth.uid()) as registrado
  )
  select jsonb_build_object(
    'passenger', public.app_social_links_for_zone_v1('passenger', coalesce(yo.donde_esta, yo.registrado)),
    'driver', public.app_social_links_for_zone_v1('driver', coalesce(yo.registrado, yo.donde_esta)))
  from yo;
$$;

-- Panel publicado y Express Admin instalada (1.1.18 y anteriores): esperan una fila por público
-- y red. Reciben solo las generales, que es lo que editan.
create or replace function public.admin_app_social_links_list_v1()
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
        'audience', l.audience, 'network', l.network, 'url', l.url, 'updated_at', l.updated_at)
      order by l.audience, l.network)
    from public.app_social_links l
    where l.country_code is null and l.zone_id is null), '[]'::jsonb);
end; $$;

-- Panel nuevo: los tres niveles de una ciudad. Sin ciudad, solo los generales.
-- Un operador lee únicamente los de su ciudad, pida la que pida.
create function public.admin_app_social_links_scope_v1(p_zone_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $$
declare v_role text; v_own uuid; v_zone uuid; v_name text; v_country text; v_country_name text;
begin
  select a.access_role, a.zone_id into v_role, v_own
  from public.admin_users a join public.users u on u.id = a.user_id
  where a.user_id = auth.uid() and a.active and u.account_status = 'active';
  if v_role is null then raise exception 'No autorizado'; end if;
  v_zone := case when v_role = 'super_admin' then p_zone_id else coalesce(v_own, p_zone_id) end;
  if v_zone is not null then
    select z.name, c.country_code, c.name into v_name, v_country, v_country_name
    from public.service_zones z
    left join public.service_countries c on c.country_code = upper(z.country_code)
    where z.id = v_zone;
    if not found then raise exception 'Esa ciudad no existe'; end if;
  end if;
  return jsonb_build_object(
    'zone_id', v_zone, 'zone_name', v_name, 'country_code', v_country, 'country_name', v_country_name,
    'links', coalesce((
      select jsonb_agg(jsonb_build_object(
          'level', case when l.zone_id is not null then 'zone' when l.country_code is not null then 'country' else 'general' end,
          'audience', l.audience, 'network', l.network, 'url', l.url, 'updated_at', l.updated_at)
        order by l.audience, l.network)
      from public.app_social_links l
      where l.zone_id = v_zone
         or (l.zone_id is null and l.country_code = v_country)
         or (l.zone_id is null and l.country_code is null)), '[]'::jsonb));
end; $$;
revoke all on function public.admin_app_social_links_scope_v1(uuid) from public, anon;
grant execute on function public.admin_app_social_links_scope_v1(uuid) to authenticated, service_role;

-- Guardar. Sin país ni ciudad guarda lo general, igual que antes. En un país o una ciudad:
-- p_url nulo = volver a usar lo de arriba; p_url vacío = no mostrar ese botón ahí.
drop function public.admin_app_social_links_save_v1(text, text, text);
create function public.admin_app_social_links_save_v1(
  p_audience text, p_network text, p_url text, p_country_code text default null, p_zone_id uuid default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  v_url text := btrim(p_url);
  v_country text := nullif(upper(btrim(coalesce(p_country_code, ''))), '');
  v_row public.app_social_links%rowtype;
begin
  perform public.admin_require_permission('dashboard.edit_social_links', p_zone_id);
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  perform public.admin_operator_assert_module('dashboard');
  if p_audience is null or p_audience not in ('passenger', 'driver') then raise exception 'Audiencia no válida'; end if;
  if p_network is null or p_network not in ('tiktok', 'facebook', 'instagram') then raise exception 'Red social no válida'; end if;
  if v_country is not null and p_zone_id is not null then raise exception 'Elige un país o una ciudad, no los dos'; end if;
  if p_zone_id is not null and not exists (select 1 from public.service_zones z where z.id = p_zone_id) then
    raise exception 'Esa ciudad no existe';
  end if;
  if v_country is not null and not exists (select 1 from public.service_countries c where c.country_code = v_country) then
    raise exception 'Ese país no existe';
  end if;
  -- En lo general no hay nivel de arriba: sin enlace es «no mostrar», como siempre.
  if v_country is null and p_zone_id is null then v_url := coalesce(v_url, ''); end if;
  if v_url <> '' and v_url !~ '^https://' then raise exception 'El enlace debe empezar con https://'; end if;
  if char_length(v_url) > 300 then raise exception 'El enlace no puede superar 300 caracteres'; end if;

  if v_url is null then
    delete from public.app_social_links l
    where l.audience = p_audience and l.network = p_network
      and l.country_code is not distinct from v_country and l.zone_id is not distinct from p_zone_id;
  else
    insert into public.app_social_links (audience, network, url, country_code, zone_id, updated_at, updated_by)
    values (p_audience, p_network, v_url, v_country, p_zone_id, now(), auth.uid())
    on conflict (audience, network, coalesce(country_code, ''), coalesce(zone_id, '00000000-0000-0000-0000-000000000000'::uuid))
    do update set url = excluded.url, updated_at = excluded.updated_at, updated_by = excluded.updated_by
    returning * into v_row;
  end if;

  perform public.admin_log_action('save_social_link', 'app_social_links',
    p_audience || ':' || p_network || coalesce(':' || v_country, '') || coalesce(':' || p_zone_id::text, ''),
    jsonb_strip_nulls(jsonb_build_object('url', v_url, 'country_code', v_country, 'zone_id', p_zone_id,
      'inherits', case when v_url is null then true end)));

  return jsonb_build_object('id', v_row.id, 'audience', p_audience, 'network', p_network, 'url', v_url,
    'country_code', v_country, 'zone_id', p_zone_id, 'updated_at', v_row.updated_at);
end; $$;
revoke all on function public.admin_app_social_links_save_v1(text, text, text, text, uuid) from public, anon;
grant execute on function public.admin_app_social_links_save_v1(text, text, text, text, uuid) to authenticated, service_role;
