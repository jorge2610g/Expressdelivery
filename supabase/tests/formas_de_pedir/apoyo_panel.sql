-- Lo que miran las funciones del panel, encima del esquema de apoyo.sql. Todo inventado.
create role service_role nologin;
alter table public.ride_requests add column cancellation_reason text,
  add column scheduled_published_at timestamptz, add column parcel_recipient_name text, add column parcel_recipient_phone text,
  add column dispatch_round int default 0, add column dispatch_exhausted_at timestamptz, add column dispatch_window_ends_at timestamptz,
  add column reserved_at timestamptz, add column queued_trip_id uuid, add column queued_at timestamptz,
  add column benefit_coupon_program_id uuid, add column benefit_coupon_auto boolean default false;
alter table public.users add column last_zone_id uuid;
alter table public.service_zones add column zone_key text, add column name text, add column country text;
alter table public.driver_vehicles add column vehicle_type text;

alter table public.delivery_requests add column id uuid default gen_random_uuid(), add column customer_id uuid,
  add column marketplace_order_id uuid, add column channel text, add column created_at timestamptz default now(),
  add column updated_at timestamptz, add column completed_at timestamptz, add column pickup_latitude numeric,
  add column pickup_longitude numeric, add column dropoff_latitude numeric, add column dropoff_longitude numeric,
  add column pickup_address text, add column dropoff_address text, add column recipient_name text,
  add column recipient_phone text, add column package_type text, add column proposed_fare numeric,
  add column customer_charge_amount numeric, add column currency text, add column payment_method text,
  add column dispatch_style text, add column dispatch_round int, add column dispatch_exhausted_at timestamptz;
create table public.marketplace_merchants(id uuid, name text, category_key text);
create table public.marketplace_orders(id uuid, merchant_id uuid, delivery_request_id uuid, channel text, zone_id uuid,
  status text, payment_method text, payment_status text, accepted_at timestamptz, created_at timestamptz,
  updated_at timestamptz, pickup_address text, dropoff_address text, customer_id uuid, assigned_driver_id uuid,
  total_amount numeric, currency_code text, customer_delivery_fee numeric, driver_payout numeric, tip_amount numeric,
  collector text, cancel_reason text, cancelled_by text, completed_at timestamptz);
create table public.marketplace_order_refunds(order_id uuid, status text);
create table public.service_driver_exclusions(service_id uuid, driver_id uuid, created_by uuid);
create table public.ride_dispatch_attempts(ride_request_id uuid, status text, responded_at timestamptz);
create table public.account_runtime_bindings(user_id uuid, environment text);
create table public.audit_test_groups(id uuid, active boolean);
create table public.audit_test_group_members(user_id uuid, group_id uuid, enabled boolean);
create table public.emergency_events(id uuid, user_id uuid, trip_id uuid, delivery_id uuid, latitude numeric,
  longitude numeric, status text, created_at timestamptz);
create table public.registro_admin(accion text, detalle jsonb);
create or replace function public.admin_log_action(text, text, text, jsonb) returns void language sql
as $$ insert into public.registro_admin values ($1, $4) $$;

create function public.admin_can(text, uuid) returns boolean language sql stable as $$ select true $$;
create function public.admin_zone_role_now() returns text language sql stable as $$ select 'admin'::text $$;
create function public.admin_zone_of_trip(uuid) returns uuid language sql stable
as $$ select '00000000-0000-0000-0000-0000000000a1'::uuid $$;
create function public.admin_assert_environment(p text) returns text language sql stable as $$ select p $$;
create function public.admin_effective_zone_id(p uuid) returns uuid language sql stable
as $$ select coalesce(p, '00000000-0000-0000-0000-0000000000a1'::uuid) $$;
create function public.admin_service_locate_v1(p uuid) returns table(kind text, id uuid, channel text, zone uuid)
language sql stable as $$ select 'ride'::text, r.id, r.channel, r.zone_id from public.ride_requests r where r.id = p $$;
create function public.admin_service_drivers_v1(text, uuid) returns jsonb language sql stable
as $$ select coalesce(jsonb_agg(jsonb_build_object('id', id, 'busy', online_status = 'busy')), '[]') from public.driver_profiles $$;
-- En la base real también revisa zona, entorno y vehículo antes de llamar a admin_assign_ride.
create function public.admin_assign_ride_v2(p uuid, d uuid, f numeric, c text) returns uuid language sql
as $$ select public.admin_assign_ride(p, d, f) $$;
create function public.service_driver_free_v1(uuid) returns boolean language sql stable as $$ select true $$;
create function public.fixed_dispatch_advance_v1(uuid) returns void language sql as $$ select $$;
create function public.admin_operator_assert_module(text) returns void language sql as $$ select $$;
create function public.admin_driver_list_v3(text, uuid) returns jsonb language sql stable as $$ select '[]'::jsonb $$;
create function public.zone_period_start_v1(uuid, text) returns timestamptz language sql stable
as $$ select date_trunc('day', now()) $$;
create function public.admin_dispatch_scope(text, uuid) returns uuid language sql stable
as $$ select '00000000-0000-0000-0000-0000000000a1'::uuid $$;
create function public.dispatch_request_driver_rows(uuid) returns table(driver_id uuid, notified_at timestamptz,
  delivered boolean, viewed_at timestamptz, attempt_status text, attempt_round int, attempt_distance_km numeric,
  responded_at timestamptz, offer_status text, offer_fare numeric, outcome text) language sql stable
as $$ select null::uuid, null::timestamptz, false, null::timestamptz, null::text, 0, 0::numeric, null::timestamptz,
  null::text, null::numeric, null::text where false $$;
