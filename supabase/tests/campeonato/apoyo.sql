-- Lo mínimo alrededor de la tabla del campeonato. Datos inventados.
create role anon; create role authenticated;
create table public.users(id uuid primary key, full_name text, account_status text default 'active');
create table public.driver_profiles(id uuid primary key, zone_id uuid, approval_status text default 'approved');
create table public.account_runtime_bindings(user_id uuid, environment text);
create table public.audit_test_groups(id uuid, active boolean);
create table public.audit_test_group_members(group_id uuid, user_id uuid, enabled boolean);
create table public.driver_championships(id uuid primary key, channel text, zone_id uuid, service_key text, starts_at timestamptz, ends_at timestamptz);
create table public.ride_requests(id uuid primary key default gen_random_uuid(), zone_id uuid, channel text, category text, pricing_mode text);
create table public.trips(id uuid primary key default gen_random_uuid(), ride_request_id uuid, driver_id uuid, status text, channel text, completed_at timestamptz);
create table public.trip_integrity_flags(trip_id uuid, review_status text);
create table public.revisados(trip_id uuid);
create function public.trip_integrity_evaluate(p uuid) returns jsonb language sql as $$ insert into public.revisados values (p); select '{}'::jsonb $$;
-- Las dos del panel llevan la misma regla; aquí basta con su texto.
create function public.admin_driver_championship_ranking(a uuid, b text) returns jsonb language plpgsql as $f$
begin perform 1 from public.trips t join public.ride_requests r on r.id = t.ride_request_id where r.pricing_mode is distinct from 'agreed'; return null; end $f$;
create function public.admin_driver_championship_driver_trips(a uuid, b uuid, c text) returns jsonb language plpgsql as $f$
begin perform 1 from public.trips t join public.ride_requests r on r.id = t.ride_request_id where r.pricing_mode is distinct from 'agreed';
  perform 1 from public.trips t join public.ride_requests r on r.id = t.ride_request_id where r.pricing_mode is distinct from 'agreed'; return null; end $f$;
