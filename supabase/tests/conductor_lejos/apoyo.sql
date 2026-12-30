-- Las funciones reales se cargan después de estas ayudas.
set check_function_bodies = off;
-- Lo mínimo de la base, con datos inventados.
create role anon; create role authenticated; create role service_role;
create schema auth; create schema t;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;

create table public.users(id uuid primary key, full_name text, phone text, last_zone_id uuid);
create table public.account_runtime_bindings(user_id uuid primary key, environment text);
create table public.service_zones(id uuid primary key, name text, country_code text);
create table public.driver_profiles(id uuid primary key, zone_id uuid, latitude numeric, longitude numeric,
  location_updated_at timestamptz,
  online_status text default 'online', approval_status text default 'approved');
create table public.ride_requests(id uuid primary key default gen_random_uuid(), passenger_id uuid, zone_id uuid,
  channel text default 'preview', status text default 'searching', pickup_latitude numeric, pickup_longitude numeric,
  expires_at timestamptz default now() + interval '5 minutes', scheduled_for timestamptz,
  merchant_courier boolean default false,
  dispatch_style text default 'bidding', pricing_mode text default 'offer');
create table public.driver_offers(id uuid primary key default gen_random_uuid(), ride_request_id uuid,
  driver_id uuid, status text default 'pending', eta_minutes int, expires_at timestamptz default now() + interval '30 seconds');
create table public.trips(id uuid primary key default gen_random_uuid(), ride_request_id uuid, passenger_id uuid,
  driver_id uuid, status text default 'driver_assigned', cancellation_reason text, created_at timestamptz default now());
create table public.delivery_requests(customer_id uuid, status text);
create table public.marketplace_orders(id uuid default gen_random_uuid(), customer_id uuid,
  channel text default 'preview', status text default 'pending', created_at timestamptz default now());
create table public.feature_switch_scopes(switch_key text, environment text, country_code text, zone_id uuid,
  enabled boolean, unique nulls not distinct (switch_key, environment, country_code, zone_id));

create function public.feature_switch_scoped_keys_v1() returns text[] language sql immutable as $$
  select array[
    'driver_photo_quality_enabled',
    'socure_docv_enabled'
  ]
$$;
create function public.feature_switch_env_v1(p_user uuid) returns text language sql stable as $$
  select coalesce((select environment from public.account_runtime_bindings where user_id = p_user), 'production') $$;
create function public.feature_switch_zone_v1(p_user uuid) returns uuid language sql stable as $$
  select last_zone_id from public.users where id = p_user $$;
create function public.service_group_soon_v1(uuid, text, text) returns boolean language sql as $$ select false $$;
create function public.service_zone_id_for_point(numeric, numeric) returns uuid language sql as $$ select null::uuid $$;
-- Panel: el administrador de prueba es el único con permiso.
create function public.admin_assert_environment(p text) returns text language plpgsql as $$
begin if auth.uid() is distinct from '00000000-0000-0000-0000-0000000000ad' then raise exception 'No autorizado'; end if; return p; end $$;
create function public.admin_assert_target_environment(uuid, p text) returns text language sql as $$ select p $$;
create function public.admin_can(text, uuid default null) returns boolean language sql stable as $$
  select auth.uid() = '00000000-0000-0000-0000-0000000000ad' $$;
create function public.admin_zone_of_user(p uuid) returns uuid language sql stable as $$
  select last_zone_id from public.users where id = p $$;
create function public.admin_log_action(text, text, text, jsonb) returns uuid language sql as $$ select gen_random_uuid() $$;

create function t.ok(p boolean, p_que text) returns void language plpgsql as $$
begin if p is distinct from true then raise exception 'FALLA: %', p_que; end if; raise notice 'ok: %', p_que; end $$;
