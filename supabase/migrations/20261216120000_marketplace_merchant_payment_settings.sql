-- Pagos del restaurante: métodos de pago por local, cuentas bancarias y mensajes rápidos.
-- Interruptor por alcance (entorno + país + zona): Producción apagado, Prueba encendido.
-- Con el interruptor apagado todo se comporta como antes (la zona decide efectivo/transferencia).

-- 1. Clave nueva en la lista de interruptores por alcance (copia de 20261212040000 + clave nueva).
create or replace function public.feature_switch_scoped_keys_v1()
returns text[]
language sql
immutable
as $function$
  select array[
    'coupon_sequential_dispatch_enabled','coupons_window_enforced',
    'driver_floating_offer_enabled','driver_zone_policy_enabled',
    'passenger_available_coupons_enabled',
    'simulated_drivers_move_enabled','auto_trip_messages_enabled',
    'driver_phone_test_enabled','extra_moto_trips_enabled',
    'motocar_coming_soon_enabled','auto_coming_soon_enabled','driver_in_app_navigation_enabled',
    'whatsapp_verification_enabled','whatsapp_verification_critical_enabled',
    'driver_vector_map_test_enabled','luxand_face_pilot_enabled',
    'doc_review_shadow_enabled','doc_review_enforce_enabled',
    'auto_approval_shadow_enabled','auto_approval_real_enabled',
    'passenger_identity_verification_enabled','rain_surcharge_enabled',
    'rain_simulation_iquique_enabled','didit_id_reader_enabled','zego_calls_enabled',
    'call_normal_enabled','call_whatsapp_enabled','mixed_wallet_payment_enabled',
    'gift_coupons_bulk_enabled','wallet_balance_check_enabled','wallet_fixed_price_enabled',
    'scheduled_fixed_price_enabled','driver_withdrawals_enabled',
    'driver_tutorials_required_enabled',
    'marketplace_merchant_payments_enabled'
  ]::text[];
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('marketplace_merchant_payments_enabled','preview',true)
on conflict do nothing;

-- 2. Tablas. Sin acceso directo: solo por las funciones de abajo.
create table if not exists public.marketplace_merchant_payment_settings (
  merchant_id uuid primary key references public.marketplace_merchants(id) on delete cascade,
  cash_enabled boolean not null default false,
  transfer_enabled boolean not null default true,
  updated_at timestamptz not null default now()
);
alter table public.marketplace_merchant_payment_settings enable row level security;
revoke all on table public.marketplace_merchant_payment_settings from anon, authenticated;

create table if not exists public.marketplace_merchant_bank_accounts (
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references public.marketplace_merchants(id) on delete cascade,
  label text not null check (char_length(label) between 1 and 40),
  bank_name text check (bank_name is null or char_length(bank_name) <= 80),
  account_type text check (account_type is null or char_length(account_type) <= 40),
  account_number text not null check (char_length(account_number) between 1 and 60),
  holder_name text check (holder_name is null or char_length(holder_name) <= 120),
  holder_tax_id text check (holder_tax_id is null or char_length(holder_tax_id) <= 30),
  email text check (email is null or char_length(email) <= 120),
  active boolean not null default true,
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists marketplace_merchant_bank_accounts_merchant_idx
  on public.marketplace_merchant_bank_accounts(merchant_id, sort_order);
alter table public.marketplace_merchant_bank_accounts enable row level security;
revoke all on table public.marketplace_merchant_bank_accounts from anon, authenticated;

create table if not exists public.marketplace_merchant_quick_replies (
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references public.marketplace_merchants(id) on delete cascade,
  body text not null check (char_length(body) between 1 and 500),
  sort_order integer not null default 0,
  created_at timestamptz not null default now()
);
create index if not exists marketplace_merchant_quick_replies_merchant_idx
  on public.marketplace_merchant_quick_replies(merchant_id, sort_order);
alter table public.marketplace_merchant_quick_replies enable row level security;
revoke all on table public.marketplace_merchant_quick_replies from anon, authenticated;

-- 3. Interruptor resuelto para un local (zona del local + entorno). Solo uso interno.
create or replace function public.marketplace_merchant_payments_switch_on(
  p_merchant_id uuid, p_user uuid, p_channel text)
returns boolean
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_zone uuid;
begin
  select m.zone_id into v_zone from public.marketplace_merchants m where m.id = p_merchant_id;
  return public.feature_switch_enabled_v1(
    'marketplace_merchant_payments_enabled', p_user, v_zone,
    lower(coalesce(nullif(p_channel, ''), 'production')));
end $$;
revoke all on function public.marketplace_merchant_payments_switch_on(uuid, uuid, text) from public, anon, authenticated;

-- Rol de edición: owner/manager (marketplace_portal_role valida miembro activo y entorno).
create or replace function public.marketplace_merchant_payments_require_editor(
  p_merchant_id uuid, p_channel text)
returns void
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_role text;
begin
  v_role := public.marketplace_portal_role(p_merchant_id, p_channel);
  if v_role not in ('owner', 'manager') then
    raise exception 'Solo el dueño o el encargado puede cambiar los pagos';
  end if;
  if not public.marketplace_merchant_payments_switch_on(p_merchant_id, auth.uid(), p_channel) then
    raise exception 'Función no disponible';
  end if;
end $$;
revoke all on function public.marketplace_merchant_payments_require_editor(uuid, text) from public, anon, authenticated;

-- 4. Lectura para el portal.
create or replace function public.marketplace_merchant_payments_get(p_merchant_id uuid, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_role text;
  v_on boolean;
  v_zone_cfg public.marketplace_zone_settings%rowtype;
  v_set public.marketplace_merchant_payment_settings%rowtype;
begin
  v_role := public.marketplace_portal_role(p_merchant_id, p_channel);
  v_on := public.marketplace_merchant_payments_switch_on(p_merchant_id, auth.uid(), p_channel);
  if not v_on then
    return jsonb_build_object('feature_enabled', false, 'role', v_role);
  end if;
  select z.* into v_zone_cfg
  from public.marketplace_zone_settings z
  join public.marketplace_merchants m on m.zone_id = z.zone_id
  where m.id = p_merchant_id;
  select * into v_set from public.marketplace_merchant_payment_settings where merchant_id = p_merchant_id;
  return jsonb_build_object(
    'feature_enabled', true,
    'role', v_role,
    'settings', jsonb_build_object(
      'cash_enabled', coalesce(v_set.cash_enabled, false),
      'transfer_enabled', coalesce(v_set.transfer_enabled, true)),
    'zone', jsonb_build_object(
      'cash_enabled', coalesce(v_zone_cfg.cash_enabled, false),
      'transfer_enabled', coalesce(v_zone_cfg.transfer_enabled, false)),
    'bank_accounts', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', a.id, 'label', a.label, 'bank_name', a.bank_name, 'account_type', a.account_type,
        'account_number', a.account_number, 'holder_name', a.holder_name,
        'holder_tax_id', a.holder_tax_id, 'email', a.email, 'active', a.active)
        order by a.sort_order, a.created_at)
      from public.marketplace_merchant_bank_accounts a where a.merchant_id = p_merchant_id), '[]'::jsonb),
    'quick_replies', coalesce((
      select jsonb_agg(jsonb_build_object('id', q.id, 'body', q.body) order by q.sort_order, q.created_at)
      from public.marketplace_merchant_quick_replies q where q.merchant_id = p_merchant_id), '[]'::jsonb)
  );
end $$;
revoke all on function public.marketplace_merchant_payments_get(uuid, text) from public, anon;
grant execute on function public.marketplace_merchant_payments_get(uuid, text) to authenticated;

-- 5. Métodos de pago del local.
create or replace function public.marketplace_merchant_payments_set(
  p_merchant_id uuid, p_cash_enabled boolean, p_transfer_enabled boolean, p_channel text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  perform public.marketplace_merchant_payments_require_editor(p_merchant_id, p_channel);
  if not coalesce(p_cash_enabled, false) and not coalesce(p_transfer_enabled, false) then
    raise exception 'Deja al menos un método de pago activo';
  end if;
  insert into public.marketplace_merchant_payment_settings(merchant_id, cash_enabled, transfer_enabled, updated_at)
  values (p_merchant_id, coalesce(p_cash_enabled, false), coalesce(p_transfer_enabled, false), now())
  on conflict (merchant_id) do update
    set cash_enabled = excluded.cash_enabled,
        transfer_enabled = excluded.transfer_enabled,
        updated_at = now();
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.marketplace_merchant_payments_set(uuid, boolean, boolean, text) from public, anon;
grant execute on function public.marketplace_merchant_payments_set(uuid, boolean, boolean, text) to authenticated;

-- 6. Cuentas bancarias.
create or replace function public.marketplace_merchant_bank_account_upsert(
  p_merchant_id uuid, p_account_id uuid, p_label text, p_bank_name text, p_account_type text,
  p_account_number text, p_holder_name text, p_holder_tax_id text, p_email text,
  p_active boolean, p_channel text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_id uuid;
begin
  perform public.marketplace_merchant_payments_require_editor(p_merchant_id, p_channel);
  if nullif(trim(coalesce(p_label, '')), '') is null then raise exception 'Escribe un nombre para la cuenta'; end if;
  if nullif(trim(coalesce(p_account_number, '')), '') is null then raise exception 'Escribe el número de cuenta'; end if;
  if p_account_id is null then
    if (select count(*) from public.marketplace_merchant_bank_accounts where merchant_id = p_merchant_id) >= 10 then
      raise exception 'Máximo 10 cuentas bancarias';
    end if;
    insert into public.marketplace_merchant_bank_accounts(
      merchant_id, label, bank_name, account_type, account_number, holder_name, holder_tax_id,
      email, active, sort_order)
    values (p_merchant_id, trim(p_label), nullif(trim(coalesce(p_bank_name, '')), ''),
      nullif(trim(coalesce(p_account_type, '')), ''), trim(p_account_number),
      nullif(trim(coalesce(p_holder_name, '')), ''), nullif(trim(coalesce(p_holder_tax_id, '')), ''),
      nullif(trim(coalesce(p_email, '')), ''), coalesce(p_active, true),
      coalesce((select max(sort_order) + 1 from public.marketplace_merchant_bank_accounts
                where merchant_id = p_merchant_id), 0))
    returning id into v_id;
  else
    update public.marketplace_merchant_bank_accounts set
      label = trim(p_label),
      bank_name = nullif(trim(coalesce(p_bank_name, '')), ''),
      account_type = nullif(trim(coalesce(p_account_type, '')), ''),
      account_number = trim(p_account_number),
      holder_name = nullif(trim(coalesce(p_holder_name, '')), ''),
      holder_tax_id = nullif(trim(coalesce(p_holder_tax_id, '')), ''),
      email = nullif(trim(coalesce(p_email, '')), ''),
      active = coalesce(p_active, true),
      updated_at = now()
    where id = p_account_id and merchant_id = p_merchant_id
    returning id into v_id;
    if v_id is null then raise exception 'Cuenta no encontrada'; end if;
  end if;
  return jsonb_build_object('ok', true, 'id', v_id);
end $$;
revoke all on function public.marketplace_merchant_bank_account_upsert(uuid, uuid, text, text, text, text, text, text, text, boolean, text) from public, anon;
grant execute on function public.marketplace_merchant_bank_account_upsert(uuid, uuid, text, text, text, text, text, text, text, boolean, text) to authenticated;

create or replace function public.marketplace_merchant_bank_account_delete(
  p_merchant_id uuid, p_account_id uuid, p_channel text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  perform public.marketplace_merchant_payments_require_editor(p_merchant_id, p_channel);
  delete from public.marketplace_merchant_bank_accounts
  where id = p_account_id and merchant_id = p_merchant_id;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.marketplace_merchant_bank_account_delete(uuid, uuid, text) from public, anon;
grant execute on function public.marketplace_merchant_bank_account_delete(uuid, uuid, text) to authenticated;

-- 7. Mensajes rápidos.
create or replace function public.marketplace_merchant_quick_reply_upsert(
  p_merchant_id uuid, p_reply_id uuid, p_body text, p_channel text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_id uuid; v_body text := nullif(trim(coalesce(p_body, '')), '');
begin
  perform public.marketplace_merchant_payments_require_editor(p_merchant_id, p_channel);
  if v_body is null then raise exception 'Escribe el mensaje'; end if;
  if char_length(v_body) > 500 then raise exception 'El mensaje es demasiado largo'; end if;
  if p_reply_id is null then
    if (select count(*) from public.marketplace_merchant_quick_replies where merchant_id = p_merchant_id) >= 20 then
      raise exception 'Máximo 20 mensajes rápidos';
    end if;
    insert into public.marketplace_merchant_quick_replies(merchant_id, body, sort_order)
    values (p_merchant_id, v_body,
      coalesce((select max(sort_order) + 1 from public.marketplace_merchant_quick_replies
                where merchant_id = p_merchant_id), 0))
    returning id into v_id;
  else
    update public.marketplace_merchant_quick_replies set body = v_body
    where id = p_reply_id and merchant_id = p_merchant_id
    returning id into v_id;
    if v_id is null then raise exception 'Mensaje no encontrado'; end if;
  end if;
  return jsonb_build_object('ok', true, 'id', v_id);
end $$;
revoke all on function public.marketplace_merchant_quick_reply_upsert(uuid, uuid, text, text) from public, anon;
grant execute on function public.marketplace_merchant_quick_reply_upsert(uuid, uuid, text, text) to authenticated;

create or replace function public.marketplace_merchant_quick_reply_delete(
  p_merchant_id uuid, p_reply_id uuid, p_channel text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  perform public.marketplace_merchant_payments_require_editor(p_merchant_id, p_channel);
  delete from public.marketplace_merchant_quick_replies
  where id = p_reply_id and merchant_id = p_merchant_id;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.marketplace_merchant_quick_reply_delete(uuid, uuid, text) from public, anon;
grant execute on function public.marketplace_merchant_quick_reply_delete(uuid, uuid, text) to authenticated;

-- 8. Enviar una cuenta bancaria al chat del pedido (mensaje tipo bank_details).
-- Reutiliza marketplace_send_order_message (auth.uid() se conserva): mismas validaciones y efectos.
create or replace function public.marketplace_merchant_send_bank_account(
  p_order_id uuid, p_account_id uuid, p_channel text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_order public.marketplace_orders%rowtype;
  v_acc public.marketplace_merchant_bank_accounts%rowtype;
  v_body text;
begin
  select * into v_order from public.marketplace_orders where id = p_order_id;
  if not found then raise exception 'Pedido no encontrado'; end if;
  if v_order.channel is distinct from lower(coalesce(p_channel, '')) then
    raise exception 'Pedido de otro entorno no autorizado';
  end if;
  perform public.marketplace_portal_role(v_order.merchant_id, p_channel);
  if not public.marketplace_merchant_payments_switch_on(v_order.merchant_id, auth.uid(), p_channel) then
    raise exception 'Función no disponible';
  end if;
  select * into v_acc from public.marketplace_merchant_bank_accounts
  where id = p_account_id and merchant_id = v_order.merchant_id and active;
  if not found then raise exception 'Cuenta no encontrada'; end if;
  v_body := concat_ws(E'\n',
    nullif('Banco: ' || coalesce(nullif(trim(coalesce(v_acc.bank_name, '')), ''), v_acc.label), ''),
    case when nullif(trim(coalesce(v_acc.account_type, '')), '') is not null
         then 'Tipo: ' || v_acc.account_type end,
    'N.º de cuenta: ' || v_acc.account_number,
    case when nullif(trim(coalesce(v_acc.holder_name, '')), '') is not null
         then 'Titular: ' || v_acc.holder_name end,
    case when nullif(trim(coalesce(v_acc.holder_tax_id, '')), '') is not null
         then 'RUT: ' || v_acc.holder_tax_id end,
    case when nullif(trim(coalesce(v_acc.email, '')), '') is not null
         then 'Correo: ' || v_acc.email end);
  return public.marketplace_send_order_message(p_order_id, v_body, null, 'bank_details');
end $$;
revoke all on function public.marketplace_merchant_send_bank_account(uuid, uuid, text) from public, anon;
grant execute on function public.marketplace_merchant_send_bank_account(uuid, uuid, text) to authenticated;

-- 9. Métodos por local en el cálculo de la cotización.
-- Punto común: marketplace_compute_quote lo usan quote v1 y v2 y create v1 y v2 (los create validan
-- cash_enabled/transfer_enabled del quote). Se parchea la definición viva (como 20261124040000, que ya
-- añadió la tarifa propia del restaurante) en vez de copiar un cuerpo antiguo.
-- Bloque nuevo: SOLO con el interruptor encendido el local puede restringir lo que permite la zona.
do $patch$
declare d text; patched text;
begin
  d := pg_get_functiondef('public.marketplace_compute_quote'::regproc);
  if position('marketplace_merchant_payments_switch_on' in d) > 0 then return; end if;
  patched := replace(d,
    '''cash_enabled'',v_cfg.cash_enabled,',
    '''cash_enabled'',(v_cfg.cash_enabled and (not public.marketplace_merchant_payments_switch_on(p_merchant_id,p_customer_id,p_channel) or coalesce((select s.cash_enabled from public.marketplace_merchant_payment_settings s where s.merchant_id=p_merchant_id),false))),');
  if patched = d then raise exception 'No se pudo aplicar efectivo por local'; end if;
  d := patched;
  patched := replace(d,
    '''transfer_enabled'',v_cfg.transfer_enabled,',
    '''transfer_enabled'',(v_cfg.transfer_enabled and (not public.marketplace_merchant_payments_switch_on(p_merchant_id,p_customer_id,p_channel) or coalesce((select s.transfer_enabled from public.marketplace_merchant_payment_settings s where s.merchant_id=p_merchant_id),true))),');
  if patched = d then raise exception 'No se pudo aplicar transferencia por local'; end if;
  execute patched;
end $patch$;
