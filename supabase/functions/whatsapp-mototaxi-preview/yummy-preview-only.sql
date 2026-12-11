-- Apply ONLY in Yummy PRO, never as an Express Production migration.
begin;
create table public.express_wa_ride_pilot_claims (
  event_hash text primary key check (event_hash ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null default now()
);
alter table public.express_wa_ride_pilot_claims enable row level security;
revoke all on public.express_wa_ride_pilot_claims from public, anon, authenticated, service_role;
grant select, insert on public.express_wa_ride_pilot_claims to service_role;
commit;
