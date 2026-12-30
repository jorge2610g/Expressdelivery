-- Lo mínimo para ejecutar las dos funciones reales. No es el esquema de producción.
create schema auth;
create schema net;
create function auth.uid() returns uuid language sql as $$ select '00000000-0000-0000-0000-000000000001'::uuid $$;
create table public.llamadas_http (body jsonb);
create function net.http_post(url text, body jsonb, params jsonb, headers jsonb, timeout_milliseconds int)
returns bigint language sql as $$ insert into public.llamadas_http values (body) returning 1::bigint $$;
create table public.push_server_config (id boolean primary key, webhook_secret text);
insert into public.push_server_config values (true, 'x');
create table public.native_push_tokens (user_id uuid, platform text, app_build int, active boolean default true);
create table public.trips (id uuid primary key, status text, passenger_id uuid, driver_id uuid);
create table public.delivery_requests (customer_id uuid, courier_id uuid, status text);
create table public.trip_tracking_push_state (
  trip_id uuid primary key, last_sent_at timestamptz, last_status text, start_distance_m numeric);
create function public.trip_tracking_payload(p uuid) returns jsonb language sql as $$
  select jsonb_build_object('passenger_id', passenger_id, 'title', 't', 'text', 'x') from public.trips where id = p $$;
create function public.push_close_signed_out_devices_v1(p uuid) returns void language sql as $$ select $$;
create function public.is_account_active() returns boolean language sql as $$ select true $$;
create function public.feature_switch_enabled_v1(k text, u uuid) returns boolean language sql as $$ select true $$;
create table public.user_call_preferences (
  user_id uuid, app_foreground boolean, app_seen_at timestamptz, overlay_enabled boolean);
create table public.voice_call_sessions (user_id uuid, provider text, last_seen_at timestamptz);
