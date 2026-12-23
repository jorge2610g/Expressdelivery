-- Cuenta bancaria de Express donde los locales pagan su corte semanal. Una por ciudad y
-- entorno; la escribe el administrador en Liquidaciones y el local la ve en Balance.
create table if not exists public.express_settlement_accounts(
  zone_id uuid not null references public.service_zones(id) on delete cascade,
  channel text not null check (channel in ('preview','production')),
  bank_name text not null,
  account_type text,
  account_number text not null,
  holder_name text not null,
  holder_tax_id text,
  email text,
  updated_at timestamptz not null default now(),
  updated_by uuid,
  primary key(zone_id, channel)
);
alter table public.express_settlement_accounts enable row level security;
revoke all on public.express_settlement_accounts from public, anon, authenticated;

create or replace function public.express_settlement_account_json_v1(p_zone_id uuid, p_channel text)
returns jsonb
language sql stable security definer
set search_path to 'public'
as $$
  select jsonb_build_object(
    'bank_name',a.bank_name,'account_type',a.account_type,'account_number',a.account_number,
    'holder_name',a.holder_name,'holder_tax_id',a.holder_tax_id,'email',a.email,
    'updated_at',a.updated_at)
  from public.express_settlement_accounts a
  where a.zone_id=p_zone_id and a.channel=p_channel
$$;
revoke all on function public.express_settlement_account_json_v1(uuid,text) from public, anon, authenticated;

create or replace function public.admin_settlement_account_get_v1(p_zone_id uuid, p_channel text)
returns jsonb
language plpgsql stable security definer
set search_path to 'public'
as $$
declare v_access jsonb:=public.admin_access_context();
begin
  if auth.uid() is null or not public.is_admin()
     or not public.admin_environment_allowed(p_channel)
     or (v_access->>'zone_id' is not null
         and (v_access->>'zone_id')::uuid is distinct from p_zone_id) then
    raise exception 'No autorizado';
  end if;
  return public.express_settlement_account_json_v1(p_zone_id,p_channel);
end $$;
revoke all on function public.admin_settlement_account_get_v1(uuid,text) from public, anon;
grant execute on function public.admin_settlement_account_get_v1(uuid,text) to authenticated;

create or replace function public.admin_settlement_account_set_v1(
  p_zone_id uuid, p_channel text, p_bank_name text, p_account_type text,
  p_account_number text, p_holder_name text, p_holder_tax_id text, p_email text)
returns jsonb
language plpgsql security definer
set search_path to 'public'
as $$
begin
  -- Es la cuenta que recibe el dinero: solo la cambia el administrador principal.
  if auth.uid() is null or not public.is_admin()
     or coalesce(public.admin_access_context()->>'role','')<>'super_admin'
     or p_channel is null or p_channel not in ('preview','production')
     or not public.admin_environment_allowed(p_channel) then
    raise exception 'Solo el administrador principal puede cambiar esta cuenta';
  end if;
  if not exists(select 1 from public.service_zones where id=p_zone_id) then
    raise exception 'Ciudad no válida';
  end if;
  if length(trim(coalesce(p_bank_name,''))) not between 2 and 80
     or length(trim(coalesce(p_account_number,''))) not between 4 and 40
     or length(trim(coalesce(p_holder_name,''))) not between 3 and 120 then
    raise exception 'Completa banco, número de cuenta y titular';
  end if;
  insert into public.express_settlement_accounts(
    zone_id,channel,bank_name,account_type,account_number,holder_name,holder_tax_id,email,updated_by)
  values(p_zone_id,p_channel,trim(p_bank_name),nullif(trim(coalesce(p_account_type,'')),''),
    trim(p_account_number),trim(p_holder_name),nullif(trim(coalesce(p_holder_tax_id,'')),''),
    nullif(trim(coalesce(p_email,'')),''),auth.uid())
  on conflict(zone_id,channel) do update set
    bank_name=excluded.bank_name,account_type=excluded.account_type,
    account_number=excluded.account_number,holder_name=excluded.holder_name,
    holder_tax_id=excluded.holder_tax_id,email=excluded.email,
    updated_at=now(),updated_by=excluded.updated_by;
  perform public.admin_log_action('update','express_settlement_account',p_zone_id::text,
    jsonb_build_object('channel',p_channel,'bank_name',trim(p_bank_name),
      'account_number',trim(p_account_number)));
  return public.express_settlement_account_json_v1(p_zone_id,p_channel);
end $$;
revoke all on function public.admin_settlement_account_set_v1(uuid,text,text,text,text,text,text,text) from public, anon;
grant execute on function public.admin_settlement_account_set_v1(uuid,text,text,text,text,text,text,text) to authenticated;

create or replace function public.marketplace_merchant_express_account_v1(p_merchant_id uuid, p_channel text)
returns jsonb
language plpgsql stable security definer
set search_path to 'public'
as $$
begin
  if auth.uid() is null or p_channel is null or p_channel not in ('preview','production')
     or not exists(select 1 from public.marketplace_merchant_users mu
       join public.account_runtime_bindings arb on arb.user_id=mu.user_id
       where mu.merchant_id=p_merchant_id and mu.user_id=auth.uid()
         and mu.active and arb.environment=p_channel) then
    raise exception 'No autorizado';
  end if;
  return (select public.express_settlement_account_json_v1(m.zone_id,p_channel)
    from public.marketplace_merchants m where m.id=p_merchant_id);
end $$;
revoke all on function public.marketplace_merchant_express_account_v1(uuid,text) from public, anon;
grant execute on function public.marketplace_merchant_express_account_v1(uuid,text) to authenticated;
