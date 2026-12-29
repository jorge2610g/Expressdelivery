-- Express Marketplace (Mercado Pago): cada local autoriza la aplicación con su cuenta (OAuth) y el
-- cobro se divide solo. En ese caso Express retiene en el mismo pago su comisión sobre los
-- productos, el envío, la propina y el cargo de servicio (propietario, 2026-12-29); el local recibe
-- los productos menos la comisión y Express le paga al repartidor.
-- No crea interruptor: reutiliza marketplace_merchant_payments_switch_on.
-- Comisión por defecto en pesos chilenos: 5 % (sigue siendo editable por local). Bolivia: 10 %.

-- 1. Conexión del local.
alter table public.marketplace_merchant_mp_credentials
  add column if not exists connection_type text not null default 'manual'
    check (connection_type in ('manual', 'oauth')),
  add column if not exists refresh_secret_id uuid,
  add column if not exists expires_at timestamptz;

create or replace function public.marketplace_merchant_mp_credentials_cleanup()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'vault'
as $$
begin
  delete from vault.secrets where id = old.vault_secret_id or id = old.refresh_secret_id;
  return old;
end $$;
revoke all on function public.marketplace_merchant_mp_credentials_cleanup() from public, anon, authenticated;

-- Pegar una clave a mano reemplaza una conexión por autorización.
create or replace function public.service_marketplace_merchant_mp_save(
  p_merchant_id uuid, p_access_token text, p_mp_user_id text, p_site_id text,
  p_nickname text, p_updated_by uuid default null)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'vault'
as $$
declare
  v_token text := nullif(trim(coalesce(p_access_token, '')), '');
  v_secret uuid;
  v_name text := 'merchant_mp_token_' || p_merchant_id::text;
begin
  if v_token is null then raise exception 'Falta la clave de Mercado Pago'; end if;
  if nullif(trim(coalesce(p_mp_user_id, '')), '') is null then raise exception 'Falta la cuenta de Mercado Pago'; end if;
  if not exists (select 1 from public.marketplace_merchants where id = p_merchant_id) then
    raise exception 'Local no encontrado';
  end if;
  select vault_secret_id into v_secret
  from public.marketplace_merchant_mp_credentials where merchant_id = p_merchant_id;
  if v_secret is null then
    select id into v_secret from vault.secrets where name = v_name;
  end if;
  if v_secret is not null then
    perform vault.update_secret(v_secret, v_token);
  else
    v_secret := vault.create_secret(v_token, v_name, 'Access token de Mercado Pago del local');
  end if;
  insert into public.marketplace_merchant_mp_credentials(
    merchant_id, vault_secret_id, last4, mp_user_id, site_id, nickname, status,
    connected_at, updated_by, updated_at)
  values (p_merchant_id, v_secret, right(v_token, 4), trim(p_mp_user_id), upper(trim(p_site_id)),
    nullif(trim(coalesce(p_nickname, '')), ''), 'connected', now(), p_updated_by, now())
  on conflict (merchant_id) do update set
    vault_secret_id = excluded.vault_secret_id,
    last4 = excluded.last4,
    mp_user_id = excluded.mp_user_id,
    site_id = excluded.site_id,
    nickname = excluded.nickname,
    status = 'connected',
    connected_at = now(),
    connection_type = 'manual',
    refresh_secret_id = null,
    expires_at = null,
    updated_by = excluded.updated_by,
    updated_at = now();
  -- Nunca devuelve el token.
  return jsonb_build_object('connected', true, 'last4', right(v_token, 4),
    'nickname', nullif(trim(coalesce(p_nickname, '')), ''), 'site_id', upper(trim(p_site_id)));
end $$;

-- 2. Autorización en curso: un solo uso, vence en 10 minutos. Solo se guarda el resumen del código.
create table if not exists public.marketplace_merchant_mp_oauth_states (
  state_hash text primary key,
  merchant_id uuid not null references public.marketplace_merchants(id) on delete cascade,
  user_id uuid not null,
  expires_at timestamptz not null default now() + interval '10 minutes'
);
alter table public.marketplace_merchant_mp_oauth_states enable row level security;
revoke all on table public.marketplace_merchant_mp_oauth_states from public, anon, authenticated;

create or replace function public.service_marketplace_merchant_mp_state_create(
  p_state_hash text, p_merchant_id uuid, p_user_id uuid)
returns void
language sql
security definer
set search_path to 'public'
as $$
  delete from public.marketplace_merchant_mp_oauth_states
  where expires_at < now() or merchant_id = p_merchant_id;
  insert into public.marketplace_merchant_mp_oauth_states(state_hash, merchant_id, user_id)
  values (p_state_hash, p_merchant_id, p_user_id);
$$;

create or replace function public.service_marketplace_merchant_mp_state_consume(p_state_hash text)
returns jsonb
language sql
security definer
set search_path to 'public'
as $$
  with used as (
    delete from public.marketplace_merchant_mp_oauth_states
    where state_hash = p_state_hash
    returning merchant_id, user_id, expires_at
  )
  select jsonb_build_object('merchant_id', u.merchant_id, 'user_id', u.user_id,
    'currency_code', upper(coalesce(z.currency_code, '')))
  from used u
  join public.marketplace_merchants m on m.id = u.merchant_id
  join public.service_zones z on z.id = m.zone_id
  where u.expires_at >= now();
$$;

create or replace function public.service_marketplace_merchant_mp_save_oauth(
  p_merchant_id uuid, p_access_token text, p_refresh_token text, p_expires_in integer,
  p_mp_user_id text, p_site_id text, p_nickname text, p_updated_by uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'vault'
as $$
declare
  v_result jsonb;
  v_secret uuid;
  v_name text := 'merchant_mp_refresh_' || p_merchant_id::text;
begin
  if nullif(trim(coalesce(p_refresh_token, '')), '') is null then
    raise exception 'Falta la renovación de Mercado Pago';
  end if;
  v_result := public.service_marketplace_merchant_mp_save(
    p_merchant_id, p_access_token, p_mp_user_id, p_site_id, p_nickname, p_updated_by);
  select id into v_secret from vault.secrets where name = v_name;
  if v_secret is null then
    v_secret := vault.create_secret(p_refresh_token, v_name, 'Renovación de Mercado Pago del local');
  else
    perform vault.update_secret(v_secret, p_refresh_token);
  end if;
  update public.marketplace_merchant_mp_credentials
  set connection_type = 'oauth', refresh_secret_id = v_secret,
      expires_at = now() + make_interval(secs => greatest(coalesce(p_expires_in, 0), 0))
  where merchant_id = p_merchant_id;
  return v_result;
end $$;

create or replace function public.service_marketplace_merchant_mp_get(p_merchant_id uuid)
returns jsonb
language sql
stable
security definer
set search_path to 'public', 'vault'
as $$
  select jsonb_build_object(
    'merchant_id', c.merchant_id,
    'access_token', s.decrypted_secret,
    'mp_user_id', c.mp_user_id,
    'site_id', c.site_id,
    'nickname', c.nickname,
    'last4', c.last4,
    'connection_type', c.connection_type,
    'refresh_token', r.decrypted_secret,
    'expires_at', c.expires_at)
  from public.marketplace_merchant_mp_credentials c
  join vault.decrypted_secrets s on s.id = c.vault_secret_id
  left join vault.decrypted_secrets r on r.id = c.refresh_secret_id
  where c.merchant_id = p_merchant_id and c.status = 'connected';
$$;

-- Conexiones que vencen dentro de 30 días (Mercado Pago las da por 6 meses).
create or replace function public.service_marketplace_merchant_mp_expiring()
returns setof uuid
language sql
stable
security definer
set search_path to 'public'
as $$
  select merchant_id from public.marketplace_merchant_mp_credentials
  where connection_type = 'oauth' and expires_at < now() + interval '30 days';
$$;

revoke all on function public.service_marketplace_merchant_mp_save(uuid, text, text, text, text, uuid) from public, anon, authenticated;
revoke all on function public.service_marketplace_merchant_mp_state_create(text, uuid, uuid) from public, anon, authenticated;
revoke all on function public.service_marketplace_merchant_mp_state_consume(text) from public, anon, authenticated;
revoke all on function public.service_marketplace_merchant_mp_save_oauth(uuid, text, text, integer, text, text, text, uuid) from public, anon, authenticated;
revoke all on function public.service_marketplace_merchant_mp_get(uuid) from public, anon, authenticated;
revoke all on function public.service_marketplace_merchant_mp_expiring() from public, anon, authenticated;
grant execute on function public.service_marketplace_merchant_mp_save(uuid, text, text, text, text, uuid) to service_role;
grant execute on function public.service_marketplace_merchant_mp_state_create(text, uuid, uuid) to service_role;
grant execute on function public.service_marketplace_merchant_mp_state_consume(text) to service_role;
grant execute on function public.service_marketplace_merchant_mp_save_oauth(uuid, text, text, integer, text, text, text, uuid) to service_role;
grant execute on function public.service_marketplace_merchant_mp_get(uuid) to service_role;
grant execute on function public.service_marketplace_merchant_mp_expiring() to service_role;

create or replace function public.marketplace_merchant_mp_status(p_merchant_id uuid, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_role text;
  v_currency text;
  v_c public.marketplace_merchant_mp_credentials%rowtype;
begin
  v_role := public.marketplace_portal_role(p_merchant_id, p_channel);
  if not public.marketplace_merchant_payments_switch_on(p_merchant_id, auth.uid(), p_channel) then
    return jsonb_build_object('feature_enabled', false, 'available', false, 'connected', false, 'role', v_role);
  end if;
  select z.currency_code into v_currency
  from public.marketplace_merchants m join public.service_zones z on z.id = m.zone_id
  where m.id = p_merchant_id;
  select * into v_c from public.marketplace_merchant_mp_credentials
  where merchant_id = p_merchant_id and status = 'connected';
  return jsonb_build_object(
    'feature_enabled', true,
    'role', v_role,
    'available', upper(coalesce(v_currency, '')) = 'CLP',
    'connected', v_c.merchant_id is not null,
    'last4', v_c.last4,
    'nickname', v_c.nickname,
    'site_id', v_c.site_id,
    'connection_type', v_c.connection_type);
end $$;
revoke all on function public.marketplace_merchant_mp_status(uuid, text) from public, anon;
grant execute on function public.marketplace_merchant_mp_status(uuid, text) to authenticated;

-- 3. Comisión por defecto.
create or replace function public.marketplace_apply_settlement_split()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_pct numeric(5,2);
  v_comm numeric(12,2);
begin
  if not public.marketplace_merchant_payments_switch_on(new.merchant_id, new.customer_id, new.channel) then
    return new;
  end if;
  select s.commission_percent into v_pct
  from public.marketplace_merchant_commission_settings s
  where s.merchant_id = new.merchant_id;
  v_pct := coalesce(v_pct, case when upper(coalesce(new.currency_code, '')) = 'CLP' then 5 else 10 end);
  v_comm := round(
    coalesce(new.merchant_products_amount, 0) * v_pct / 100,
    case when upper(coalesce(new.currency_code, '')) = 'CLP' then 0 else 2 end);
  new.express_commission_percent := v_pct;
  new.express_commission_amount := v_comm;
  new.driver_payout := coalesce(new.customer_delivery_fee, 0) + coalesce(new.priority_fee, 0);
  new.express_margin := coalesce(new.total_amount, 0) - new.driver_payout
    - coalesce(new.tip_amount, 0) - coalesce(new.merchant_products_amount, 0) + v_comm;
  return new;
end $$;
revoke all on function public.marketplace_apply_settlement_split() from public, anon, authenticated;

create or replace function public.admin_marketplace_merchant_commission_get(p_merchant_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_pct numeric;
  v_zone uuid;
  v_ctx_zone text;
begin
  if auth.uid() is null or not public.is_admin() then raise exception 'No autorizado'; end if;
  select m.zone_id into v_zone from public.marketplace_merchants m where m.id = p_merchant_id;
  if not found then raise exception 'Local no encontrado'; end if;
  v_ctx_zone := public.admin_access_context() ->> 'zone_id';
  if v_ctx_zone is not null and v_ctx_zone <> v_zone::text then
    raise exception 'No autorizado para esta zona';
  end if;
  select s.commission_percent into v_pct
  from public.marketplace_merchant_commission_settings s where s.merchant_id = p_merchant_id;
  return jsonb_build_object('commission_percent', coalesce(v_pct, (select case when upper(coalesce(z.currency_code, '')) = 'CLP' then 5 else 10 end
    from public.service_zones z where z.id = v_zone), 10), 'is_default', v_pct is null);
end $$;
revoke all on function public.admin_marketplace_merchant_commission_get(uuid) from public, anon;
grant execute on function public.admin_marketplace_merchant_commission_get(uuid) to authenticated;

-- 4. Parte de Express retenida en el cobro. Nulo = pedido sin división.
alter table public.marketplace_orders
  add column if not exists mp_marketplace_fee numeric(12,2);

-- Nombre posterior a marketplace_orders_settlement_split (orden alfabético).
create or replace function public.marketplace_apply_mp_marketplace_fee()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_fee numeric(12,2);
begin
  if tg_op = 'UPDATE' then
    -- Cambió a efectivo o transferencia: ya no hay división.
    if new.payment_method is distinct from 'mercado_pago' then new.mp_marketplace_fee := null; end if;
    return new;
  end if;
  new.mp_marketplace_fee := null;
  if new.collector = 'merchant' and new.payment_method = 'mercado_pago'
     and new.express_commission_percent is not null
     and exists (select 1 from public.marketplace_merchant_mp_credentials c
                 where c.merchant_id = new.merchant_id and c.connection_type = 'oauth') then
    v_fee := round(coalesce(new.total_amount, 0) - coalesce(new.merchant_products_amount, 0)
      + coalesce(new.express_commission_amount, 0), 0);
    if v_fee > 0 and v_fee < new.total_amount then new.mp_marketplace_fee := v_fee; end if;
  end if;
  return new;
end $$;
revoke all on function public.marketplace_apply_mp_marketplace_fee() from public, anon, authenticated;

drop trigger if exists marketplace_orders_z_mp_fee on public.marketplace_orders;
create trigger marketplace_orders_z_mp_fee
before insert or update of payment_method on public.marketplace_orders
for each row execute function public.marketplace_apply_mp_marketplace_fee();

-- El local no le debe nada a Express ni al repartidor: Express ya cobró y le debe al repartidor.
create or replace function public.marketplace_apply_mp_fee_financials()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare o public.marketplace_orders%rowtype;
begin
  -- En un cambio posterior solo se corrige si un recálculo volvió a cargarle deuda al local.
  if tg_op = 'UPDATE' and new.merchant_owes_driver = 0 and new.merchant_owes_express = 0 then
    return new;
  end if;
  select * into o from public.marketplace_orders where id = new.order_id;
  if not found or o.mp_marketplace_fee is null or o.payment_method is distinct from 'mercado_pago' then
    return new;
  end if;
  new.merchant_owes_driver := 0;
  new.merchant_owes_express := 0;
  new.driver_owes_merchant := 0;
  new.driver_owes_express := 0;
  new.express_owes_merchant := 0;
  new.express_owes_driver := coalesce(o.driver_payout, 0) + coalesce(o.tip_amount, 0);
  return new;
end $$;
revoke all on function public.marketplace_apply_mp_fee_financials() from public, anon, authenticated;

drop trigger if exists marketplace_order_financials_z_mp_fee on public.marketplace_order_financials;
create trigger marketplace_order_financials_z_mp_fee
before insert or update on public.marketplace_order_financials
for each row execute function public.marketplace_apply_mp_fee_financials();

-- 5. Lo que ven el repartidor y el local.
create or replace function public.marketplace_delivery_settlement_details()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  o public.marketplace_orders%rowtype;
  v_take numeric;
  v_prefix text;
  v_amount numeric;
begin
  if new.marketplace_order_id is null then
    return new;
  end if;
  select * into o from public.marketplace_orders where id = new.marketplace_order_id;
  if not found or o.express_commission_percent is null then
    return new;
  end if;
  v_take := coalesce(o.driver_payout, 0) + coalesce(o.tip_amount, 0);
  v_prefix := 'Pedido Express Delivery #' || left(o.id::text, 8);
  if o.mp_marketplace_fee is not null then
    new.details := v_prefix || ' · EXPRESS TE PAGA ' || o.currency_code || ' '
      || public.marketplace_settlement_amount_text(v_take, o.currency_code)
      || ' · pagado con Mercado Pago, no cobrar';
  elsif o.collector = 'driver' then
    new.details := v_prefix || ' · PAGA AL LOCAL ' || o.currency_code || ' '
      || public.marketplace_settlement_amount_text(o.total_amount - v_take, o.currency_code)
      || ' · COBRA AL CLIENTE ' || o.currency_code || ' '
      || public.marketplace_settlement_amount_text(o.total_amount, o.currency_code);
  elsif o.collector = 'merchant' then
    new.details := v_prefix || ' · EL LOCAL TE PAGA ' || o.currency_code || ' '
      || public.marketplace_settlement_amount_text(v_take, o.currency_code)
      || ' · no cobrar al cliente';
  end if;
  return new;
end $$;
revoke all on function public.marketplace_delivery_settlement_details() from public, anon, authenticated;

do $patch$
declare d text; patched text;
begin
  d := pg_get_functiondef('public.marketplace_order_settlement_view(uuid)'::regprocedure);
  if position('express_pays_driver' in d) > 0 then return; end if;
  patched := replace(d, '''collector'', o.collector,',
    '''collector'', case when o.mp_marketplace_fee is not null then ''express'' else o.collector end,
    ''express_pays_driver'', case when o.mp_marketplace_fee is not null then v_take else 0 end,');
  patched := replace(patched, '''merchant_pays_driver'', case when o.collector = ''merchant'' then v_take else 0 end,',
    '''merchant_pays_driver'', case when o.collector = ''merchant'' and o.mp_marketplace_fee is null then v_take else 0 end,');
  if position('express_pays_driver' in patched) = 0 or position('o.mp_marketplace_fee is null then v_take' in patched) = 0 then
    raise exception 'No se pudo actualizar marketplace_order_settlement_view';
  end if;
  execute patched;
end $patch$;

-- 6. Renovación diaria de las conexiones (Edge merchant-mercadopago-oauth).
create or replace function public.marketplace_merchant_mp_refresh_tick_v1()
returns void
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_secret text;
begin
  if not exists (select 1 from public.service_marketplace_merchant_mp_expiring()) then return; end if;
  select webhook_secret into v_secret from public.push_server_config where id = true;
  if v_secret is null then return; end if;
  perform net.http_post(
    url := 'https://zgpijrznvaskgcmauwxx.supabase.co/functions/v1/merchant-mercadopago-oauth',
    body := jsonb_build_object('action', 'refresh'),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-express-push-secret', v_secret),
    timeout_milliseconds := 20000);
end $$;
revoke all on function public.marketplace_merchant_mp_refresh_tick_v1() from public, anon, authenticated;

select cron.schedule('marketplace-merchant-mp-refresh', '30 7 * * *',
  'select public.marketplace_merchant_mp_refresh_tick_v1()');
