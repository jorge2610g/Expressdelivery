-- Esquema mínimo para probar formas de pedir en un PostgreSQL 16 vacío. Todo inventado.
-- Las funciones de precio no están aquí: correr.sh las toma de sus migraciones reales.
create role anon nologin;
create role authenticated nologin;
create schema auth;
create function auth.uid() returns uuid language sql stable
as $$ select nullif(current_setting('test.uid',true),'')::uuid $$;

create table public.users(id uuid primary key, full_name text, account_status text default 'active');
create table public.service_zones(id uuid primary key, country_code text, currency_code text);
create table public.zone_service_catalog(zone_id uuid, service_key text, price_mode text, enabled boolean default true);
create table public.feature_switch_scopes(switch_key text, environment text, country_code text, zone_id uuid, enabled boolean);
create table public.app_settings(id boolean primary key, extra_moto_trips_enabled boolean default false,
  extra_moto_trips_max int default 3, extra_moto_trips_preview_only boolean default true);
insert into public.app_settings(id) values(true);
create table public.ride_requests(
  id uuid primary key default gen_random_uuid(), passenger_id uuid, zone_id uuid, channel text default 'preview',
  category text default 'motorcycle', service_mode text default 'taxi', status text default 'searching',
  proposed_fare numeric not null, base_fare numeric, currency text default 'CLP', fare_rounding_increment numeric,
  payment_method text default 'cash', pricing_mode text, dispatch_style text default 'bidding',
  merchant_courier boolean default false, extra_trip boolean default false, scheduled_for timestamptz,
  pickup_latitude numeric default 1, pickup_longitude numeric default 1,
  destination_latitude numeric default 2, destination_longitude numeric default 2,
  route_distance_km numeric default 3, route_duration_minutes int default 10, parcel_kind text,
  benefit_coupon_code text, benefit_user_coupon_id uuid, benefit_discount_amount numeric default 0,
  benefit_original_fare numeric, wallet_apply_requested boolean default false, wallet_apply_amount numeric default 0,
  whatsapp_preview_confirmed_fare numeric, rain_surcharge numeric default 0, special_fare_zone_id uuid,
  demand_multiplier numeric, demand_level text, demand_requests int, demand_drivers int, demand_sector_key text,
  expires_at timestamptz default now() + interval '5 minutes', updated_at timestamptz);
-- Las mismas restricciones de la base real.
alter table public.ride_requests alter column pricing_mode set default 'offer', alter column pricing_mode set not null,
  add constraint ride_requests_pricing_mode_check check (pricing_mode = any (array['fixed'::text, 'offer'::text])),
  add constraint ride_requests_proposed_fare_check check (proposed_fare > 0);
create table public.driver_offers(id uuid primary key default gen_random_uuid(), ride_request_id uuid,
  driver_id uuid, proposed_fare numeric not null, status text default 'pending',
  expires_at timestamptz default now() + interval '1 minute');
create table public.trips(id uuid primary key default gen_random_uuid(), ride_request_id uuid, passenger_id uuid,
  driver_id uuid, status text, final_fare numeric, payment_status text, boarding_pin text);
create table public.trip_status_history(trip_id uuid, status text, changed_by uuid);
create table public.driver_profiles(id uuid primary key, online_status text, approval_status text default 'approved',
  updated_at timestamptz);
alter table public.ride_requests add column destination_address text not null default 'Destino inventado',
  add column pickup_address text default 'Recogida inventada', add column created_at timestamptz default now(),
  add column queued_driver_id uuid, add column reserved_driver_id uuid,
  alter column destination_latitude set not null, alter column destination_longitude set not null;
alter table public.users add column phone text, add column avatar_url text;
alter table public.driver_profiles add column zone_id uuid default '00000000-0000-0000-0000-0000000000a1',
  add column completed_trips int default 0, add column latitude double precision default 1,
  add column longitude double precision default 1, add column location_updated_at timestamptz default now(),
  add column rating numeric, add column vehicle_summary text, add column accepted_payment_methods text[];
alter table public.trips add column completed_at timestamptz, add column created_at timestamptz default now(),
  add column channel text default 'preview', add column cancellation_reason text;
create table public.payment_transactions(payer_id uuid, payee_id uuid, trip_id uuid, method text, amount numeric,
  currency text, status text, paid_at timestamptz);
create unique index on public.payment_transactions(trip_id) where trip_id is not null;
create table public.driver_vehicles(driver_id uuid, plate text, brand text, model text, color text, is_active boolean,
  created_at timestamptz);
create table public.trip_tracking_push_state(trip_id uuid primary key, last_status text, arrived_at timestamptz,
  start_distance_m numeric, last_sent_at timestamptz);
alter table public.trip_status_history add column created_at timestamptz default now();
create table public.driver_trip_commissions(ride_request_id uuid, driver_id uuid, status text);
create table public.driver_work_modes(driver_id uuid primary key, offered boolean, fixed boolean);
create table public.driver_zone_extra_settings(channel text, zone_id uuid);
create table public.driver_championships(id uuid primary key, channel text, zone_id uuid, service_key text);
create table public.delivery_requests(courier_id uuid, status text);
create table public.notifications(user_id uuid, title text, body text, type text);

-- Igual que la lista viva en lo que importa aquí.
create function public.feature_switch_scoped_keys_v1() returns text[] language sql stable as $$
  select array['scheduled_fixed_price_enabled','driver_work_modes_enabled']::text[] $$;
create function public.feature_switch_env_v1(uuid) returns text language sql stable as $$ select 'preview'::text $$;
create function public.feature_switch_zone_v1(uuid) returns uuid language sql stable as $$ select null::uuid $$;
create function public.service_group_soon_v1(uuid,text,text) returns boolean language sql stable as $$ select false $$;
create function public.service_zone_id_for_point(numeric,numeric) returns uuid language sql stable
as $$ select '00000000-0000-0000-0000-0000000000a1'::uuid $$;
create function public.fare_rounding_increment(text,text) returns numeric language sql stable
as $$ select case when $1='CLP' then 1 else 0.50 end::numeric $$;
-- Cotización inventada: sugerido y mínimo 2500.
create function public.dynamic_pricing_quote_internal(p_service text, p_km numeric, p_min numeric, p_lat numeric,
  p_lng numeric, p_channel text, p_dlat numeric default null, p_dlng numeric default null, p_mode text default 'offer')
returns jsonb language sql stable
as $$ select jsonb_build_object('currency','CLP','minimum_allowed_fare',2500,'base_amount',2500,'amount',2500) $$;
create function public.rain_surcharge_account_ok_v1(uuid) returns boolean language sql stable as $$ select true $$;
create function public.rain_surcharge_amount_v1(numeric,numeric,numeric) returns numeric language sql stable
as $$ select coalesce(nullif(current_setting('test.lluvia',true),''),'0')::numeric $$;
create function public.extra_trip_active_count_v1(uuid,text) returns int language sql stable
as $$ select coalesce(nullif(current_setting('test.activos',true),''),'0')::int $$;
create function public.extra_trip_available_balance_v1(uuid,text,text) returns numeric language sql stable as $$ select 0::numeric $$;
create function public.same_operational_scope(uuid,uuid) returns boolean language sql stable as $$ select true $$;
create function public.driver_has_active_trip(uuid) returns boolean language sql stable as $$ select false $$;
create function public.express_push_currency_label(text) returns text language sql stable as $$ select '$ '::text $$;
create function public.is_admin() returns boolean language sql stable as $$ select true $$;
create function public.admin_log_action(text,text,text,jsonb) returns void language sql as $$ select $$;

-- Lo que usa la fase B. Las reglas de plan salen de las funciones reales; aquí solo lo que miran.
create function public.is_account_active() returns boolean language sql stable as $$ select true $$;
create function public.normalize_runtime_channel(p text) returns text language sql immutable as $$ select p $$;
create function public.admin_user_runtime_environment(uuid) returns text language sql stable as $$ select 'preview'::text $$;
create function public.driver_vehicle_supports_ride(uuid,uuid) returns boolean language sql stable as $$ select true $$;
create function public.driver_work_permission_allowed(uuid,text,text) returns boolean language sql stable as $$ select true $$;
create function public.driver_subscription_allows_dispatch(uuid) returns boolean language sql stable
as $$ select coalesce(nullif(current_setting('test.plan',true),''),'si')='si' $$;
create function public.driver_work_modes_on_v1(uuid,text) returns boolean language sql stable
as $$ select coalesce(nullif(current_setting('test.modos',true),''),'si')='si' $$;
create function public.driver_work_settings_v1(uuid,text) returns table(parcels boolean, debt_limit numeric)
language sql stable as $$ select false, 0::numeric $$;
create function public.driver_work_balance_v1(uuid,text,text) returns numeric language sql stable as $$ select 0::numeric $$;
create function public.zone_ride_payment_methods(uuid,text) returns jsonb language sql stable
as $$ select '[{"provider_key":"cash"}]'::jsonb $$;
create function public.send_trip_tracking_push(uuid,boolean) returns void language sql as $$ select $$;
create function public.trip_integrity_evaluate(p uuid) returns jsonb language plpgsql as $$
begin perform set_config('test.revisado','si',false); return '{}'::jsonb; end $$;
create function public.admin_environment_allowed(text) returns boolean language sql stable as $$ select true $$;
create function public.admin_access_context() returns jsonb language sql stable as $$ select '{}'::jsonb $$;

-- Solo para que exista el tipo que usa driver_level_compute.
create table if not exists public.driver_level_settings(id boolean primary key);
