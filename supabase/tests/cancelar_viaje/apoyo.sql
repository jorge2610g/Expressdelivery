create role anon; create role authenticated;
create schema auth;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('t.uid',true),'')::uuid $$;
create function public.is_account_active() returns boolean language sql stable as $$ select true $$;
create function public.is_active_audit_user(uuid) returns boolean language sql stable as $$ select false $$;
create function public.normalize_runtime_channel(t text) returns text language sql stable as $$ select t $$;
create table public.service_zones(id uuid primary key, country_code text, currency_code text);
create table public.ride_requests(id uuid primary key, zone_id uuid, channel text, service_mode text);
create table public.trips(id uuid primary key, ride_request_id uuid, passenger_id uuid, driver_id uuid,
  status text, channel text default 'production', created_at timestamptz);
create table public.trip_status_history(trip_id uuid, status text, created_at timestamptz);
create table public.zone_cancellation_fee_rules(channel text, zone_id uuid, enabled boolean, passenger_fee numeric, driver_fee numeric);
insert into service_zones values ('00000000-0000-0000-0000-000000000001','BO','BOB');
insert into zone_cancellation_fee_rules values ('production','00000000-0000-0000-0000-000000000001',true,2,3);
