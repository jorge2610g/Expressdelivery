-- Lo mínimo para ejecutar la migración. No es el esquema de producción.
create role anon; create role authenticated; create role service_role;
create schema auth; create schema storage;
create table auth.users (id uuid primary key, email text unique, phone text, encrypted_password text,
  raw_user_meta_data jsonb, raw_app_meta_data jsonb, email_change text, phone_change text,
  banned_until timestamptz, updated_at timestamptz);
create table auth.identities (user_id uuid references auth.users(id) on delete cascade);
create table auth.sessions (user_id uuid references auth.users(id) on delete cascade);
create table auth.refresh_tokens (user_id text);
create table storage.objects (bucket_id text, name text);

create table public.users (id uuid primary key references auth.users(id), full_name text not null,
  phone text, avatar_url text, account_status text default 'active');
create table public.account_runtime_bindings (user_id uuid primary key references auth.users(id) on delete cascade,
  environment text default 'production', source text default 'runtime_gate');
create table public.admin_users (user_id uuid);
create table public.driver_profiles (id uuid);
create table public.service_zones (id uuid primary key, currency_code text, country_code text);

create table public.marketplace_merchants (id uuid primary key, zone_id uuid, name text not null,
  description text, address text, latitude numeric, longitude numeric, image_url text, cover_image_url text,
  transfer_instructions text, business_hours jsonb not null default '{}', share_slug text,
  tags text[] not null default '{}', tag_keys text[] not null default '{}', store_banner_title text,
  store_banner_subtitle text, store_banner_image_url text, store_banner_active boolean not null default false,
  active boolean default true, preview_visible boolean default true, production_visible boolean default true,
  open_override boolean, updated_at timestamptz default now());
create table public.marketplace_merchant_users (merchant_id uuid references public.marketplace_merchants(id) on delete cascade,
  user_id uuid references auth.users(id) on delete cascade, role text, active boolean default true,
  primary key (merchant_id, user_id));
create table public.marketplace_menu_sections (id uuid primary key default gen_random_uuid(), merchant_id uuid);
create table public.marketplace_merchant_product_categories (id uuid primary key default gen_random_uuid(), merchant_id uuid);
create table public.marketplace_products (id uuid primary key, merchant_id uuid, name text not null,
  description text, image_url text, active boolean default true, menu_section_id uuid, category_id uuid,
  updated_at timestamptz default now());
create table public.marketplace_orders (id uuid primary key, customer_id uuid not null references auth.users(id),
  merchant_id uuid references public.marketplace_merchants(id), assigned_driver_id uuid, zone_id uuid,
  channel text default 'production', status text, collector text default 'merchant', payment_method text default 'cash',
  express_commission_percent numeric, total_amount numeric default 100, completed_at timestamptz);
create table public.marketplace_order_items (order_id uuid references public.marketplace_orders(id),
  product_id uuid references public.marketplace_products(id), product_name text);
create table public.marketplace_order_financials (order_id uuid, express_owes_merchant numeric default 0,
  merchant_owes_express numeric default 0);
create table public.marketplace_order_messages (sender_id uuid);
create table public.marketplace_order_refunds (order_id uuid, status text);
create table public.marketplace_reviews (product_id uuid);
create table public.marketplace_weekly_cuts (id uuid default gen_random_uuid(), merchant_id uuid, channel text, amount numeric, status text);
create table public.marketplace_weekly_cut_items (order_id uuid);
create table public.marketplace_express_payouts (merchant_id uuid, channel text, amount numeric, status text, carried_to uuid);
create table public.marketplace_express_payout_items (order_id uuid);

create table public.ride_requests (id uuid primary key, passenger_id uuid references public.users(id), status text,
  cancellation_reason text, expires_at timestamptz);
create table public.trips (id uuid primary key default gen_random_uuid(), ride_request_id uuid, passenger_id uuid references public.users(id),
  driver_id uuid, status text, created_at timestamptz default now());
create table public.delivery_requests (customer_id uuid, courier_id uuid, status text);
create table public.marketplace_courier_requests (merchant_id uuid, ride_request_id uuid, channel text);
create table public.payment_transactions (payer_id uuid, payee_id uuid);
create table public.wallet_transactions (user_id uuid);
create table public.wallet_accounts (user_id uuid, balance numeric);
create table public.wallet_country_accounts (user_id uuid, balance numeric);
create table public.wallet_withdrawal_requests (user_id uuid, status text);

create table public.marketplace_merchant_applications (id uuid primary key default gen_random_uuid(),
  user_id uuid, merchant_id uuid, logo_url text, cover_image_url text);
create table public.marketplace_merchant_requirement_submissions (
  application_id uuid references public.marketplace_merchant_applications(id) on delete cascade, object_path text);
create table public.marketplace_merchant_mp_credentials (merchant_id uuid);
create table public.marketplace_merchant_bank_accounts (merchant_id uuid);
create table public.marketplace_merchant_payout_qr (merchant_id uuid, path text);
create table public.marketplace_merchant_quick_replies (merchant_id uuid);
create table public.marketplace_merchant_payment_settings (merchant_id uuid);
create table public.marketplace_shipment_addresses (merchant_id uuid);
create table public.marketplace_banners (merchant_id uuid);
create table public.merchant_push_tokens (user_id uuid);
create table public.native_push_tokens (user_id uuid);
create table public.app_error_logs (user_id uuid);
create table public.saved_addresses (user_id uuid);
create table public.admin_audit_log (admin_user_id uuid, action text, entity_type text, entity_id text, details jsonb);
