-- Servicios de zona independientes por entorno (Prueba / Producción).
-- La misma zona (mismo id y polígono) tiene ahora una fila de servicios por entorno.
-- Los valores de hoy se copian tal cual a "preview", y "production" queda idéntico.
-- Las ~30 funciones y las apps que leen `zone_service_catalog` siguen leyendo ese nombre:
-- ahora es una vista que devuelve las filas del entorno de la cuenta que consulta.

alter table public.zone_service_catalog rename to zone_service_catalog_base;

alter table public.zone_service_catalog_base
  add column if not exists channel text not null default 'production';
alter table public.zone_service_catalog_base
  add constraint zone_service_catalog_channel_check check (channel in ('preview', 'production'));

alter table public.zone_service_catalog_base drop constraint zone_service_catalog_pkey;
alter table public.zone_service_catalog_base
  add constraint zone_service_catalog_base_pkey primary key (zone_id, service_key, channel);
-- Copia de lo que hay hoy para Prueba (idéntico a Producción).
insert into public.zone_service_catalog_base(
  zone_id, service_key, enabled, passenger_visible, driver_visible, allow_bidding,
  allow_fixed_price, scheduled_enabled, sort_order, created_at, updated_at,
  price_mode, preview_only, coming_soon, channel)
select zone_id, service_key, enabled, passenger_visible, driver_visible, allow_bidding,
       allow_fixed_price, scheduled_enabled, sort_order, created_at, updated_at,
       price_mode, preview_only, coming_soon, 'preview'
from public.zone_service_catalog_base
where channel = 'production';

create index if not exists zone_service_catalog_base_zone_enabled_idx
  on public.zone_service_catalog_base (channel, zone_id, enabled, sort_order);

-- Entorno de quien consulta. Sin sesión (o sin cuenta enlazada) = Producción.
create or replace function public.zone_catalog_channel_v1()
returns text
language sql
stable
security definer
set search_path to 'public'
as $$
  select case
    when auth.uid() is null then 'production'
    else coalesce(public.admin_user_runtime_environment(auth.uid()), 'production')
  end;
$$;
revoke all on function public.zone_catalog_channel_v1() from public;
grant execute on function public.zone_catalog_channel_v1() to anon, authenticated, service_role;

create view public.zone_service_catalog with (security_invoker = true) as
select zone_id, service_key, enabled, passenger_visible, driver_visible, allow_bidding,
       allow_fixed_price, scheduled_enabled, sort_order, created_at, updated_at,
       price_mode, preview_only, coming_soon, channel
from public.zone_service_catalog_base
where channel = public.zone_catalog_channel_v1();
alter view public.zone_service_catalog alter column channel set default public.zone_catalog_channel_v1();

grant select on public.zone_service_catalog to anon, authenticated;
grant select, insert, update, delete on public.zone_service_catalog to service_role;

-- Lectura directa de la tabla base: solo las filas del entorno de quien consulta
-- (y se mantiene la regla de servicios solo-Prueba). Sin escrituras desde clientes:
-- se guardan únicamente con las funciones admin (security definer).
drop policy if exists zone_service_catalog_read_authenticated on public.zone_service_catalog_base;
create policy zone_service_catalog_base_read on public.zone_service_catalog_base
  for select to authenticated, anon
  using (channel = public.zone_catalog_channel_v1()
         and ((not preview_only) or public.caller_is_preview_account_v1()));
revoke insert, update, delete on public.zone_service_catalog_base from anon, authenticated;
revoke insert, update, delete on public.zone_service_catalog from anon, authenticated;

-- Zonas nuevas: se siembran en ambos entornos.
create or replace function public.seed_service_zone_rows()
returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  insert into public.zone_service_catalog_base(
    zone_id,service_key,enabled,passenger_visible,driver_visible,
    allow_bidding,allow_fixed_price,scheduled_enabled,sort_order,channel)
  select z.id,new.service_key,false,false,false,
         new.allow_bidding,new.allow_fixed_price,new.scheduled_enabled,new.sort_order,c.channel
  from public.service_zones z
  cross join (values ('preview'),('production')) as c(channel)
  on conflict(zone_id,service_key,channel) do nothing;
  return new;
end; $$;

create or replace function public.seed_zone_service_rows()
returns trigger language plpgsql security definer set search_path to 'public' as $$
begin
  insert into public.zone_service_catalog_base(
    zone_id,service_key,enabled,passenger_visible,driver_visible,
    allow_bidding,allow_fixed_price,scheduled_enabled,sort_order,channel)
  select new.id,s.service_key,false,false,false,
         s.allow_bidding,s.allow_fixed_price,s.scheduled_enabled,s.sort_order,c.channel
  from public.service_catalog s
  cross join (values ('preview'),('production')) as c(channel)
  on conflict(zone_id,service_key,channel) do nothing;
  return new;
end; $$;

-- Lista de servicios de una zona en un entorno elegido por el panel.
create or replace function public.admin_zone_service_list_env_v1(p_zone_id uuid, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_channel text;
begin
  v_channel := public.admin_assert_environment(p_channel);
  p_zone_id := public.admin_scope_zone(p_zone_id);
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  return (
    select coalesce(jsonb_agg(jsonb_build_object(
          'id',s.id,'service_key',s.service_key,'name',s.name,'description',s.description,
          'icon_key',s.icon_key,'vehicle_type',s.vehicle_type,
          'enabled',coalesce(zs.enabled,false),
          'passenger_visible',coalesce(zs.passenger_visible,false),
          'driver_visible',coalesce(zs.driver_visible,false),
          'allow_bidding',coalesce(zs.allow_bidding,s.allow_bidding),
          'allow_fixed_price',coalesce(zs.allow_fixed_price,s.allow_fixed_price),
          'scheduled_enabled',coalesce(zs.scheduled_enabled,s.scheduled_enabled),
          'sort_order',coalesce(zs.sort_order,s.sort_order),
          'price_mode',coalesce(zs.price_mode,'offer'),
          'coming_soon',coalesce(zs.coming_soon,false),
          'zone_id',p_zone_id,'channel',v_channel
        ) order by coalesce(zs.sort_order,s.sort_order),s.name), '[]'::jsonb)
    from public.service_catalog s
    left join public.zone_service_catalog_base zs
      on zs.service_key=s.service_key and zs.zone_id=p_zone_id and zs.channel=v_channel
  );
end; $$;
revoke all on function public.admin_zone_service_list_env_v1(uuid, text) from public, anon;
grant execute on function public.admin_zone_service_list_env_v1(uuid, text) to authenticated;

-- Guardado en el entorno elegido (exige permiso de ese entorno).
create or replace function public.admin_set_zone_service_env_v1(
  p_channel text, p_zone_id uuid, p_service_key text, p_enabled boolean,
  p_passenger_visible boolean, p_driver_visible boolean, p_allow_bidding boolean,
  p_allow_fixed_price boolean, p_scheduled_enabled boolean, p_sort_order integer)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_channel text; v_row public.zone_service_catalog_base%rowtype;
begin
  v_channel := public.admin_assert_environment(p_channel);
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  p_zone_id := public.admin_scope_zone(p_zone_id);
  if not exists(select 1 from public.service_zones where id=p_zone_id) then
    raise exception 'Zona no encontrada';
  end if;
  if not exists(select 1 from public.service_catalog where service_key=p_service_key) then
    raise exception 'Servicio no encontrado';
  end if;
  insert into public.zone_service_catalog_base(
    zone_id,service_key,channel,enabled,passenger_visible,driver_visible,
    allow_bidding,allow_fixed_price,scheduled_enabled,sort_order,updated_at)
  values(
    p_zone_id,p_service_key,v_channel,coalesce(p_enabled,false),
    coalesce(p_passenger_visible,false),coalesce(p_driver_visible,false),
    coalesce(p_allow_bidding,true),coalesce(p_allow_fixed_price,true),
    coalesce(p_scheduled_enabled,true),coalesce(p_sort_order,100),now())
  on conflict(zone_id,service_key,channel) do update set
    enabled=excluded.enabled, passenger_visible=excluded.passenger_visible,
    driver_visible=excluded.driver_visible, allow_bidding=excluded.allow_bidding,
    allow_fixed_price=excluded.allow_fixed_price, scheduled_enabled=excluded.scheduled_enabled,
    sort_order=excluded.sort_order, updated_at=now()
  returning * into v_row;
  perform public.admin_log_action('zone_service_save','zone_service',
    p_zone_id::text||':'||p_service_key,
    jsonb_build_object('channel',v_channel,'enabled',v_row.enabled,
      'passenger_visible',v_row.passenger_visible,'driver_visible',v_row.driver_visible));
  return to_jsonb(v_row);
end; $$;
revoke all on function public.admin_set_zone_service_env_v1(text,uuid,text,boolean,boolean,boolean,boolean,boolean,boolean,integer) from public, anon;
grant execute on function public.admin_set_zone_service_env_v1(text,uuid,text,boolean,boolean,boolean,boolean,boolean,boolean,integer) to authenticated;

-- «Próximamente» y modo de precio en el entorno elegido.
create or replace function public.admin_set_zone_service_coming_soon_env_v1(
  p_channel text, p_zone_id uuid, p_service_key text, p_coming_soon boolean)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_channel text; v_old boolean;
begin
  v_channel := public.admin_assert_environment(p_channel);
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  p_zone_id := public.admin_scope_zone(p_zone_id);
  select coming_soon into v_old from public.zone_service_catalog_base
   where zone_id=p_zone_id and service_key=p_service_key and channel=v_channel for update;
  if not found then raise exception 'El servicio no está configurado en esta zona'; end if;
  update public.zone_service_catalog_base
     set coming_soon=coalesce(p_coming_soon,false), updated_at=now()
   where zone_id=p_zone_id and service_key=p_service_key and channel=v_channel;
  perform public.admin_log_action('zone_service_coming_soon','zone_service',
    p_zone_id::text||':'||p_service_key,
    jsonb_build_object('channel',v_channel,'from',v_old,'to',coalesce(p_coming_soon,false)));
  return jsonb_build_object('ok',true,'coming_soon',coalesce(p_coming_soon,false));
end; $$;

create or replace function public.admin_set_zone_service_price_mode_env_v1(
  p_channel text, p_zone_id uuid, p_service_key text, p_price_mode text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_channel text; v_old text;
begin
  v_channel := public.admin_assert_environment(p_channel);
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  p_zone_id := public.admin_scope_zone(p_zone_id);
  if p_price_mode not in ('offer','fixed','both') then raise exception 'Modo de precio inválido'; end if;
  select price_mode into v_old from public.zone_service_catalog_base
   where zone_id=p_zone_id and service_key=p_service_key and channel=v_channel for update;
  if not found then raise exception 'El servicio no está configurado en esta zona'; end if;
  update public.zone_service_catalog_base set price_mode=p_price_mode, updated_at=now()
   where zone_id=p_zone_id and service_key=p_service_key and channel=v_channel;
  perform public.admin_log_action('zone_service_price_mode','zone_service',
    p_zone_id::text||':'||p_service_key,
    jsonb_build_object('channel',v_channel,'from',v_old,'to',p_price_mode));
  return jsonb_build_object('ok',true,'price_mode',p_price_mode);
end; $$;
revoke all on function public.admin_set_zone_service_coming_soon_env_v1(text,uuid,text,boolean) from public, anon;
revoke all on function public.admin_set_zone_service_price_mode_env_v1(text,uuid,text,text) from public, anon;
grant execute on function public.admin_set_zone_service_coming_soon_env_v1(text,uuid,text,boolean) to authenticated;
grant execute on function public.admin_set_zone_service_price_mode_env_v1(text,uuid,text,text) to authenticated;

-- Las funciones antiguas (sin canal) siguen existiendo y operan sobre Producción,
-- como antes; escriben en la tabla base porque una vista no admite ON CONFLICT / FOR UPDATE.
create or replace function public.admin_set_zone_service(
  p_zone_id uuid, p_service_key text, p_enabled boolean, p_passenger_visible boolean,
  p_driver_visible boolean, p_allow_bidding boolean, p_allow_fixed_price boolean,
  p_scheduled_enabled boolean, p_sort_order integer)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
begin
  return public.admin_set_zone_service_env_v1('production', p_zone_id, p_service_key, p_enabled,
    p_passenger_visible, p_driver_visible, p_allow_bidding, p_allow_fixed_price,
    p_scheduled_enabled, p_sort_order);
end; $$;

create or replace function public.admin_set_zone_service_coming_soon_v1(
  p_zone_id uuid, p_service_key text, p_coming_soon boolean)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
begin
  return public.admin_set_zone_service_coming_soon_env_v1('production', p_zone_id, p_service_key, p_coming_soon);
end; $$;

create or replace function public.admin_set_zone_service_price_mode_v1(
  p_zone_id uuid, p_service_key text, p_price_mode text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
begin
  return public.admin_set_zone_service_price_mode_env_v1('production', p_zone_id, p_service_key, p_price_mode);
end; $$;
