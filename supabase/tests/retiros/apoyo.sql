create role anon; create role authenticated;
create table public.wallet_transactions(id uuid primary key default gen_random_uuid(), user_id uuid,
  amount numeric, status text default 'completed', reference text, created_at timestamptz,
  country_code text default 'BO', channel text default 'production');
create table public.wallet_country_accounts(user_id uuid, country_code text, channel text, balance numeric);
create table public.wallet_withdrawal_requests(user_id uuid, country_code text default 'BO',
  channel text default 'production', amount numeric, status text, wallet_transaction_id uuid);
create table public.retenido(user_id uuid, amount numeric);
create function public.mixed_wallet_held_total_v1(p_user uuid, p_country text, p_channel text)
returns numeric language sql stable as $$ select coalesce(sum(amount),0) from public.retenido where user_id=p_user $$;
create function public.driver_zone_extra_unspent_v1(uuid,text,text) returns numeric language sql as $$ select 0::numeric $$;
