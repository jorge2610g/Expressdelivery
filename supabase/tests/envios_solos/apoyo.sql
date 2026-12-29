-- Las funciones reales se cargan después de estas ayudas.
set check_function_bodies = off;
-- Lo mínimo de la base para probar las funciones reales, con datos inventados.
create role anon; create role authenticated; create role service_role;
create schema auth; create schema t;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
create table public.account_runtime_bindings(user_id uuid primary key, environment text);
create table public.service_zones(id uuid primary key, zone_key text, active boolean default true,
  passenger_landing_mode text default 'auto', passenger_default_module text default 'delivery',
  passenger_landing_title text, passenger_landing_subtitle text, passenger_landing_order jsonb);
create table public.service_catalog(id uuid default gen_random_uuid(), service_key text primary key, name text,
  description text, icon_key text, vehicle_type text, enabled boolean default true, allow_bidding boolean default true,
  allow_fixed_price boolean default true, scheduled_enabled boolean default true, sort_order int default 1);
create table public.zone_service_catalog_base(zone_id uuid, service_key text, enabled boolean default false,
  passenger_visible boolean default false, driver_visible boolean default false, allow_bidding boolean default true,
  allow_fixed_price boolean default true, scheduled_enabled boolean default true, sort_order int default 1,
  created_at timestamptz default now(), updated_at timestamptz default now(), price_mode text default 'offer',
  preview_only boolean not null default false, coming_soon boolean not null default false, channel text,
  primary key (zone_id, service_key, channel));
create function public.zone_catalog_channel_v1() returns text language sql stable as $$
  select coalesce((select environment from public.account_runtime_bindings where user_id = auth.uid()), 'production') $$;
create view public.zone_service_catalog as
  select * from public.zone_service_catalog_base where channel = public.zone_catalog_channel_v1();
create table public.marketplace_settings(id boolean primary key, production_enabled boolean, preview_enabled boolean);
create table public.marketplace_merchants(zone_id uuid, active boolean, production_visible boolean, preview_visible boolean);
create function public.moto_comfort_window_open_for_v1(uuid) returns boolean language sql as $$ select true $$;
create function public.app_zone_context(numeric, numeric, text) returns jsonb language sql stable as $$
  select jsonb_build_object('inside_coverage', true, 'services', '[]'::jsonb,
    'zone', jsonb_build_object('id', (select id from public.service_zones where zone_key = 'iquique'))) $$;
create function public.admin_assert_environment(p text) returns text language sql as $$ select p $$;
create function public.admin_scope_zone(p uuid) returns uuid language sql as $$ select p $$;
create function public.is_admin() returns boolean language sql as $$ select true $$;
create function public.admin_log_action(text, text, text, jsonb) returns uuid language sql as $$ select gen_random_uuid() $$;
create table public.ride_requests(zone_id uuid, channel text, category text, service_mode text);
-- Como estaba en Producción el 2026-12-29.
create function public.guard_moto_comfort_window() returns trigger language plpgsql security definer as $function$
begin
  if exists(select 1 from public.zone_service_catalog z where z.zone_id=new.zone_id and z.service_key=new.category and z.preview_only) and new.channel <> 'preview' then
    raise exception 'Este servicio todavía no está disponible';
  end if;
  if new.category = 'motorcycle_comfort' and not public.moto_comfort_window_open_for_v1(new.zone_id) then
    raise exception 'Moto Plus está disponible de 6:00 a 18:00';
  end if;
  return new;
end $function$;
create trigger guard_moto_comfort_window before insert on public.ride_requests
  for each row execute function public.guard_moto_comfort_window();

create function t.ok(p boolean, p_que text) returns void language plpgsql as $$
begin if p is distinct from true then raise exception 'FALLA: %', p_que; end if; raise notice 'ok: %', p_que; end $$;
create function t.modulos() returns text language sql as $$
  select coalesce(string_agg(m->>'module_key', ',' order by m->>'module_key'), '')
  from jsonb_array_elements(public.app_zone_context_v2(-20.26, -70.129, 'passenger', 'production')->'landing'->'modules') m $$;
create function t.pide(p_modo text, p_categoria text) returns text language plpgsql as $$
begin
  insert into public.ride_requests values ('00000000-0000-0000-0000-000000000001', 'production', p_categoria, p_modo);
  return 'ok';
exception when others then return sqlerrm; end $$;
create function t.panel_ve(p_servicio text) returns boolean language sql as $$
  select (r->>'enabled')::boolean and (r->>'passenger_visible')::boolean
  from jsonb_array_elements(public.admin_zone_service_list_env_v1('00000000-0000-0000-0000-000000000001', 'production')) r
  where r->>'service_key' = p_servicio $$;
create function t.marca(p_servicio text, p_canal text) returns boolean language sql as $$
  select preview_only from public.zone_service_catalog_base where service_key = p_servicio and channel = p_canal
    and zone_id = '00000000-0000-0000-0000-000000000001' $$;

insert into public.service_zones(id, zone_key, passenger_landing_order)
values ('00000000-0000-0000-0000-000000000001', 'iquique', '["delivery"]');
insert into public.service_catalog(service_key, name) values ('motorcycle', 'Moto'), ('parcel', 'Envíos'), ('delivery', 'Delivery');
insert into public.zone_service_catalog_base(zone_id, service_key, channel, enabled, passenger_visible, driver_visible, preview_only)
select '00000000-0000-0000-0000-000000000001', k, c, true, k <> 'motorcycle', true, not (k = 'delivery' and c = 'production')
from unnest(array['motorcycle', 'parcel', 'delivery']) k, unnest(array['production', 'preview']) c;
select set_config('test.uid', '00000000-0000-0000-0000-0000000000aa', false);
