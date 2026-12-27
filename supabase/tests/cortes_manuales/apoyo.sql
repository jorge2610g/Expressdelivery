-- Esquema mínimo de apoyo para probar los cortes en un PostgreSQL vacío. Datos inventados.
create role anon nologin;
create role authenticated nologin;
create role service_role nologin;
-- Como en Supabase: toda función nueva nace ejecutable por estos roles.
alter default privileges in schema public grant execute on functions to anon, authenticated, service_role;

create schema auth;
create table auth.users(id uuid primary key);
create function auth.uid() returns uuid language sql stable
as $$ select nullif(current_setting('test.uid',true),'')::uuid $$;
grant usage on schema auth to anon, authenticated;

create schema cron;
create table cron.job(jobname text primary key, schedule text, command text);
create function cron.schedule(p_name text, p_schedule text, p_command text) returns void language sql
as $$ insert into cron.job values(p_name,p_schedule,p_command)
  on conflict(jobname) do update set schedule=excluded.schedule, command=excluded.command $$;

create schema storage;
create table storage.buckets(id text primary key, name text, public boolean,
  file_size_limit bigint, allowed_mime_types text[]);
create table storage.objects(bucket_id text, name text);
alter table storage.objects enable row level security;

create table public.users(id uuid primary key);
create table public.service_zones(id uuid primary key, country_code text, currency_code text,
  timezone text not null default 'America/La_Paz');
create table public.marketplace_merchants(id uuid primary key, zone_id uuid not null references public.service_zones(id),
  name text not null, active boolean not null default true);
create table public.marketplace_merchant_users(merchant_id uuid, user_id uuid, role text, active boolean default true);
create table public.marketplace_merchant_bank_accounts(merchant_id uuid, bank_name text, account_type text,
  account_number text, holder_name text, holder_tax_id text, email text, sort_order int, active boolean);
create table public.account_runtime_bindings(user_id uuid primary key, environment text);
create table public.marketplace_orders(
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references public.marketplace_merchants(id),
  zone_id uuid not null references public.service_zones(id),
  channel text not null, status text not null default 'delivered',
  payment_method text not null default 'cash', collector text not null,
  total_amount numeric(12,2) not null default 0,
  merchant_products_amount numeric(12,2) not null default 0,
  customer_delivery_fee numeric(12,2) not null default 0,
  priority_fee numeric(12,2) not null default 0,
  driver_payout numeric(12,2) not null default 0,
  customer_service_fee numeric(14,2) not null default 0,
  donation_amount numeric(12,2) not null default 0,
  express_commission_percent numeric(5,2), express_commission_amount numeric(12,2),
  completed_at timestamptz);
create table public.marketplace_order_items(id bigint generated always as identity primary key,
  order_id uuid not null references public.marketplace_orders(id) on delete cascade,
  quantity int not null, modifiers_total numeric(12,2) not null default 0);
create table public.marketplace_order_financials(
  order_id uuid primary key references public.marketplace_orders(id) on delete cascade,
  merchant_owes_driver numeric(12,2) not null default 0,
  merchant_owes_express numeric(12,2) not null default 0,
  driver_owes_merchant numeric(12,2) not null default 0,
  driver_owes_express numeric(12,2) not null default 0,
  express_owes_merchant numeric(12,2) not null default 0,
  express_owes_driver numeric(12,2) not null default 0,
  settlement_status text not null default 'pending',
  updated_at timestamptz not null default now());

-- admin_* simuladas: se configuran llenando test_admins.
create table public.test_admins(user_id uuid primary key, role text, zone_id uuid, envs text[]);
create table public.test_log(id bigserial, admin uuid, action text, entity text, entity_id text, details jsonb);
create function public.is_admin() returns boolean language sql stable security definer
as $$ select exists(select 1 from public.test_admins where user_id=auth.uid()) $$;
create function public.admin_access_context() returns jsonb language sql stable security definer
as $$ select coalesce((select jsonb_build_object('role',role,'zone_id',zone_id)
  from public.test_admins where user_id=auth.uid()),'{}'::jsonb) $$;
create function public.admin_environment_allowed(p_channel text) returns boolean language sql stable security definer
as $$ select coalesce((select p_channel=any(envs) from public.test_admins where user_id=auth.uid()),false) $$;
create function public.admin_log_action(p_action text,p_entity_type text,p_entity_id text,p_details jsonb default '{}')
returns uuid language plpgsql security definer as $$
begin insert into public.test_log(admin,action,entity,entity_id,details)
  values(auth.uid(),p_action,p_entity_type,p_entity_id,p_details); return gen_random_uuid(); end $$;
create function public.marketplace_portal_role(p_merchant_id uuid,p_channel text) returns text
language plpgsql stable security definer as $$
declare v text;
begin
  select mu.role into v from public.marketplace_merchant_users mu
  join public.account_runtime_bindings b on b.user_id=mu.user_id and b.environment=p_channel
  where mu.merchant_id=p_merchant_id and mu.user_id=auth.uid() and mu.active;
  if v is null then raise exception 'No autorizado'; end if;
  return v;
end $$;
