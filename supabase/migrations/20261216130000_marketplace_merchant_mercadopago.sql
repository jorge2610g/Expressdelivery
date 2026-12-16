-- Mercado Pago conectado por cada restaurante.
-- El cliente paga directo a la cuenta Mercado Pago del local; Express nunca toca ese dinero.
-- Reutiliza el interruptor por alcance 'marketplace_merchant_payments_enabled' (migración 20261216120000):
-- apagado o local sin conectar => todo se comporta igual que antes. No se crea ningún interruptor nuevo.
--
-- Cifrado del token: Supabase Vault (vault.create_secret / vault.update_secret; lectura en
-- vault.decrypted_secrets). La tabla solo guarda el id del secreto y metadatos no sensibles.
-- Nadie con rol anon/authenticated puede leer ni la tabla ni el secreto; solo service_role
-- (Edge functions) mediante funciones service_*.

-- 1. Credenciales por local (sin acceso directo).
create table if not exists public.marketplace_merchant_mp_credentials (
  merchant_id uuid primary key references public.marketplace_merchants(id) on delete cascade,
  vault_secret_id uuid not null,
  last4 text not null check (char_length(last4) between 1 and 8),
  mp_user_id text not null,
  site_id text not null,
  nickname text check (nickname is null or char_length(nickname) <= 120),
  status text not null default 'connected' check (status in ('connected')),
  connected_at timestamptz not null default now(),
  updated_by uuid,
  updated_at timestamptz not null default now()
);
alter table public.marketplace_merchant_mp_credentials enable row level security;
revoke all on table public.marketplace_merchant_mp_credentials from public, anon, authenticated;

-- Al borrar la fila (desconectar o borrar el local) se borra también el secreto de Vault.
create or replace function public.marketplace_merchant_mp_credentials_cleanup()
returns trigger
language plpgsql
security definer
set search_path to 'public', 'vault'
as $$
begin
  delete from vault.secrets where id = old.vault_secret_id;
  return old;
end $$;
revoke all on function public.marketplace_merchant_mp_credentials_cleanup() from public, anon, authenticated;

drop trigger if exists marketplace_merchant_mp_credentials_cleanup on public.marketplace_merchant_mp_credentials;
create trigger marketplace_merchant_mp_credentials_cleanup
after delete on public.marketplace_merchant_mp_credentials
for each row execute function public.marketplace_merchant_mp_credentials_cleanup();

-- 2. Funciones solo service_role: guardar / leer / borrar.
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
    updated_by = excluded.updated_by,
    updated_at = now();
  -- Nunca devuelve el token.
  return jsonb_build_object('connected', true, 'last4', right(v_token, 4),
    'nickname', nullif(trim(coalesce(p_nickname, '')), ''), 'site_id', upper(trim(p_site_id)));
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
    'last4', c.last4)
  from public.marketplace_merchant_mp_credentials c
  join vault.decrypted_secrets s on s.id = c.vault_secret_id
  where c.merchant_id = p_merchant_id and c.status = 'connected';
$$;

create or replace function public.service_marketplace_merchant_mp_delete(p_merchant_id uuid)
returns boolean
language plpgsql
security definer
set search_path to 'public', 'vault'
as $$
declare v_n integer;
begin
  delete from public.marketplace_merchant_mp_credentials where merchant_id = p_merchant_id;
  get diagnostics v_n = row_count;
  return v_n > 0;
end $$;

revoke all on function public.service_marketplace_merchant_mp_save(uuid, text, text, text, text, uuid) from public, anon, authenticated;
revoke all on function public.service_marketplace_merchant_mp_get(uuid) from public, anon, authenticated;
revoke all on function public.service_marketplace_merchant_mp_delete(uuid) from public, anon, authenticated;
grant execute on function public.service_marketplace_merchant_mp_save(uuid, text, text, text, text, uuid) to service_role;
grant execute on function public.service_marketplace_merchant_mp_get(uuid) to service_role;
grant execute on function public.service_marketplace_merchant_mp_delete(uuid) to service_role;

-- 3. Uso interno: ¿el local tiene Mercado Pago conectado?
create or replace function public.marketplace_merchant_mp_connected(p_merchant_id uuid)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select exists (select 1 from public.marketplace_merchant_mp_credentials c
                 where c.merchant_id = p_merchant_id and c.status = 'connected');
$$;
revoke all on function public.marketplace_merchant_mp_connected(uuid) from public, anon, authenticated;

-- 4. RPC authenticated: estado para el portal. Nunca devuelve el token.
-- Cualquier miembro activo del local puede verlo (solo lectura); 'available' = zona en CLP (Chile).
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
    'site_id', v_c.site_id);
end $$;
revoke all on function public.marketplace_merchant_mp_status(uuid, text) from public, anon;
grant execute on function public.marketplace_merchant_mp_status(uuid, text) to authenticated;

-- 5. RPC authenticated para la Edge merchant-mercadopago (se llama con la sesión del usuario):
-- exige owner/manager + interruptor encendido y devuelve la moneda de la zona del local.
create or replace function public.marketplace_merchant_mp_authorize(p_merchant_id uuid, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_zone uuid; v_currency text; v_country text;
begin
  perform public.marketplace_merchant_payments_require_editor(p_merchant_id, p_channel);
  select z.id, z.currency_code, z.country_code into v_zone, v_currency, v_country
  from public.marketplace_merchants m join public.service_zones z on z.id = m.zone_id
  where m.id = p_merchant_id;
  return jsonb_build_object('ok', true, 'zone_id', v_zone,
    'currency_code', upper(coalesce(v_currency, '')), 'country_code', upper(coalesce(v_country, '')));
end $$;
revoke all on function public.marketplace_merchant_mp_authorize(uuid, text) from public, anon;
grant execute on function public.marketplace_merchant_mp_authorize(uuid, text) to authenticated;

-- 6. Cobrador del pedido. Un pedido Mercado Pago de un local con el interruptor encendido:
--    * sin conexión => sin cambios (sigue la regla actual de la zona);
--    * con conexión => collector='merchant' (el local cobra; Express no toca el dinero).
-- Apagado el interruptor no cambia nada.
create or replace function public.marketplace_prepare_merchant_mp_order()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if new.payment_method = 'mercado_pago'
     and public.marketplace_merchant_payments_switch_on(new.merchant_id, new.customer_id, new.channel) then
    -- Local sin conectar: se deja el comportamiento actual de la zona (no se rechaza).
    if public.marketplace_merchant_mp_connected(new.merchant_id) then
      new.collector := 'merchant';
    end if;
  end if;
  return new;
end $$;
revoke all on function public.marketplace_prepare_merchant_mp_order() from public, anon, authenticated;

drop trigger if exists marketplace_orders_prepare_merchant_mp on public.marketplace_orders;
create trigger marketplace_orders_prepare_merchant_mp
before insert on public.marketplace_orders
for each row execute function public.marketplace_prepare_merchant_mp_order();

-- Las funciones de crear pedido calculan marketplace_order_financials con su variable local
-- (mercado_pago => express). Este trigger alinea la fila con el cobrador del pedido (misma regla
-- que 'transfer' => merchant: el local debe a Express su margen; el repartidor lo cubre el local).
create or replace function public.marketplace_merchant_mp_financials()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_collector text; v_method text;
begin
  select o.collector, o.payment_method into v_collector, v_method
  from public.marketplace_orders o where o.id = new.order_id;
  if v_collector = 'merchant' and v_method = 'mercado_pago' then
    new.collector := 'merchant';
    new.merchant_owes_driver := new.driver_payout + new.driver_tip;
    new.merchant_owes_express := greatest(new.express_margin, 0);
    new.driver_owes_merchant := 0;
    new.driver_owes_express := 0;
    new.express_owes_merchant := case when new.express_margin < 0 then abs(new.express_margin) else 0 end;
    new.express_owes_driver := 0;
  end if;
  return new;
end $$;
revoke all on function public.marketplace_merchant_mp_financials() from public, anon, authenticated;

drop trigger if exists marketplace_order_financials_merchant_mp on public.marketplace_order_financials;
create trigger marketplace_order_financials_merchant_mp
before insert on public.marketplace_order_financials
for each row execute function public.marketplace_merchant_mp_financials();

-- 7. Cotización: clave nueva 'mercado_pago_enabled' (online_enabled NO se toca: lo comparte la billetera).
-- true solo si la zona permite pagos online Y el interruptor está encendido Y el local está conectado.
-- Se parchea la definición viva (pg_get_functiondef), idempotente, y falla si el texto no coincide.
-- Texto esperado en la definición viva (última copia: 20261012224000, sin cambios posteriores):
--   'online_enabled',v_cfg.online_enabled,
do $patch$
declare d text; patched text;
begin
  d := pg_get_functiondef('public.marketplace_compute_quote'::regproc);
  if position('marketplace_merchant_mp_connected' in d) > 0 then return; end if;
  patched := replace(d,
    '''online_enabled'',v_cfg.online_enabled,',
    '''online_enabled'',v_cfg.online_enabled,''mercado_pago_enabled'',(v_cfg.online_enabled and public.marketplace_merchant_payments_switch_on(p_merchant_id,p_customer_id,p_channel) and public.marketplace_merchant_mp_connected(p_merchant_id)),');
  if patched = d then raise exception 'No se pudo añadir mercado_pago_enabled a la cotización'; end if;
  execute patched;
end $patch$;
