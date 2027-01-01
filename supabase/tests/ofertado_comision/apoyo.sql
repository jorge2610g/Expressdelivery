-- Lo mínimo alrededor de las funciones reales. Datos inventados.
create role anon; create role authenticated;
create schema auth; create schema t;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('t.uid', true), '')::uuid $$;
create table public.service_zones(id uuid primary key, currency_code text, country_code text);
create table public.driver_work_settings(zone_id uuid, channel text, commission_percent numeric, debt_limit numeric, parcels_commission boolean, version int);
create table public.fare_rules(active boolean, channel text, scope_type text, zone_id uuid, price_mode text, service_key text, minimum_fare numeric);
create table public.driver_work_modes(driver_id uuid primary key, offered boolean, fixed boolean);
create table public.ride_requests(id uuid primary key default gen_random_uuid(), passenger_id uuid, zone_id uuid, channel text default 'production',
  pricing_mode text, service_mode text default 'taxi', merchant_courier boolean, status text default 'searching', proposed_fare numeric,
  benefit_original_fare numeric, benefit_discount_amount numeric, payment_method text default 'cash',
  queued_driver_id uuid, reserved_driver_id uuid);
create table public.driver_offers(id uuid primary key default gen_random_uuid(), ride_request_id uuid, driver_id uuid, proposed_fare numeric,
  status text default 'pending', expires_at timestamptz default now() + interval '5 minutes', channel text default 'production');
create table public.trips(id uuid primary key default gen_random_uuid(), ride_request_id uuid, driver_id uuid, status text, final_fare numeric);
create table public.driver_trip_commissions(ride_request_id uuid primary key, trip_id uuid, driver_id uuid, channel text, zone_id uuid,
  country_code text, currency text, ride_value numeric, percent numeric, amount numeric, status text default 'reserved',
  wallet_transaction_id uuid, error_detail text, created_at timestamptz default now(), closed_at timestamptz);
create table public.wallet_country_accounts(user_id uuid, country_code text, channel text);
create table public.wallet_transactions(id uuid primary key default gen_random_uuid(), user_id uuid, amount numeric, type text, status text,
  reference text, trip_id uuid, country_code text, channel text);
create table public.payment_transactions(id uuid primary key default gen_random_uuid(), trip_id uuid, payee_id uuid, status text, amount numeric,
  commission_percent numeric, commission_amount numeric, driver_net_amount numeric);
create table public.benefit_coupon_reservations(ride_request_id uuid, state text, program_id uuid, user_coupon_id uuid);
create table public.benefit_programs(id uuid, config jsonb);
create table public.benefit_user_coupons(id uuid, discount_type text, value numeric, max_discount numeric);
create table t.planes(driver_id uuid primary key);
create table t.zonas_encendidas(zone_id uuid primary key);
create function public.driver_subscription_allows_dispatch(p uuid) returns boolean language sql stable as $$ select exists(select 1 from t.planes x where x.driver_id = p) $$;
create function public.driver_work_modes_on_v1(z uuid, c text) returns boolean language sql stable as $$ select exists(select 1 from t.zonas_encendidas x where x.zone_id = z) $$;
create function public.driver_work_balance_v1(p uuid, c text, ch text) returns numeric language sql stable as $$
  select coalesce((select sum(w.amount) from public.wallet_transactions w where w.user_id = p and w.country_code = c and w.channel = ch), 0)
       - coalesce((select sum(x.amount) from public.driver_trip_commissions x where x.driver_id = p and x.status = 'reserved'), 0) $$;
create function public.mirror_legacy_wallet_delta(p uuid, c text, a numeric) returns void language sql as $$ select $$;
-- Solo los textos que la migración cambia.
create function public.expire_driver_subscriptions_offline_v1() returns integer language plpgsql as $$
begin
  perform 'Precio fijo en pausa', 'Ahora recibes solo viajes de precio fijo, con ', 'Compra un plan para recibir todos sin comisión.';
  return 0;
end $$;
