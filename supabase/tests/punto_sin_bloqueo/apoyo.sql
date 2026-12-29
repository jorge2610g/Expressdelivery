-- Tablas mínimas para probar record_driver_trip_point().
do $$ begin
  create role anon; create role authenticated;
end $$;
create table public.driver_profiles (
  id uuid primary key, latitude numeric, longitude numeric,
  heading_degrees numeric, updated_at timestamptz);
create table public.trips (
  id uuid primary key, driver_id uuid references public.driver_profiles(id),
  status text not null, created_at timestamptz not null default now());
create table public.trip_location_points (
  id bigint generated always as identity primary key,
  trip_id uuid not null references public.trips(id) on delete cascade,
  driver_id uuid not null, trip_status text not null,
  latitude numeric not null, longitude numeric not null, heading_degrees numeric,
  recorded_at timestamptz not null default now());
insert into public.driver_profiles values ('00000000-0000-0000-0000-000000000001', 0, 0, 0, now());
insert into public.trips (id, driver_id, status)
values ('00000000-0000-0000-0000-000000000002', '00000000-0000-0000-0000-000000000001', 'accepted');
