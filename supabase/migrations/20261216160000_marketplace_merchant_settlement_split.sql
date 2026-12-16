-- Pedidos de restaurante con «Pagos del local» encendido (marketplace_merchant_payments_enabled):
--   * Express no recibe dinero del cliente: cobra al local una comisión % sobre los productos
--     más el cargo de servicio y otros cargos (deuda del local en el corte semanal).
--   * Comisión editable por local (por defecto 10 %, puede ser 0).
--   * El repartidor se queda con envío + prioridad + propina. Su comisión sigue descontándose de su
--     billetera como hoy (no se toca).
--   * Efectivo: el repartidor paga al local (total - envío - propina) y cobra al cliente el total.
--   * Cobra el local (transferencia / Mercado Pago): el local paga al repartidor envío + propina.
-- No crea interruptor: reutiliza marketplace_merchant_payments_switch_on. Apagado (Producción) o
-- pedidos anteriores (express_commission_percent nulo) no cambian en nada.

-- 1. Comisión por local. Sin acceso directo: solo por las funciones admin de abajo.
create table if not exists public.marketplace_merchant_commission_settings (
  merchant_id uuid primary key references public.marketplace_merchants(id) on delete cascade,
  commission_percent numeric(5,2) not null default 10
    check (commission_percent between 0 and 100),
  updated_by uuid,
  updated_at timestamptz not null default now()
);
alter table public.marketplace_merchant_commission_settings enable row level security;
revoke all on table public.marketplace_merchant_commission_settings from anon, authenticated;

-- 2. Columnas del pedido (nulas = pedido con las reglas anteriores).
alter table public.marketplace_orders
  add column if not exists express_commission_percent numeric(5,2);
alter table public.marketplace_orders
  add column if not exists express_commission_amount numeric(12,2);

-- 3. Pedido nuevo: comisión, pago del repartidor y margen de Express.
--    Nombre posterior a marketplace_orders_prepare_merchant_mp (orden alfabético).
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
  v_pct := coalesce(v_pct, 10);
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

drop trigger if exists marketplace_orders_settlement_split on public.marketplace_orders;
create trigger marketplace_orders_settlement_split
before insert on public.marketplace_orders
for each row execute function public.marketplace_apply_settlement_split();

-- 4. Saldos de la fila de finanzas, recalculados desde el pedido ya ajustado.
--    Nombre posterior a marketplace_order_financials_merchant_mp.
create or replace function public.marketplace_apply_settlement_financials()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  o public.marketplace_orders%rowtype;
  v_take numeric(12,2);
  v_comm numeric(12,2);
begin
  select * into o from public.marketplace_orders where id = new.order_id;
  if not found or o.express_commission_percent is null then
    return new;
  end if;
  v_take := coalesce(o.driver_payout, 0) + coalesce(o.tip_amount, 0);
  v_comm := coalesce(o.express_commission_amount, 0);
  new.customer_total := o.total_amount;
  new.merchant_products_amount := o.merchant_products_amount;
  new.driver_payout := o.driver_payout;
  new.driver_tip := o.tip_amount;
  new.express_margin := o.express_margin;
  new.collector := o.collector;
  new.merchant_owes_driver := 0;
  new.merchant_owes_express := 0;
  new.driver_owes_merchant := 0;
  new.driver_owes_express := 0;
  new.express_owes_merchant := 0;
  new.express_owes_driver := 0;
  if o.collector = 'merchant' then
    new.merchant_owes_driver := v_take;
    new.merchant_owes_express := greatest(o.express_margin, 0);
    new.express_owes_merchant := greatest(-o.express_margin, 0);
  elsif o.collector = 'driver' then
    new.driver_owes_merchant := greatest(o.total_amount - v_take, 0);
    new.merchant_owes_express := greatest(o.express_margin, 0);
    new.express_owes_merchant := greatest(-o.express_margin, 0);
  else
    new.express_owes_merchant := greatest(o.merchant_products_amount - v_comm, 0);
    new.express_owes_driver := v_take;
  end if;
  return new;
end $$;
revoke all on function public.marketplace_apply_settlement_financials() from public, anon, authenticated;

drop trigger if exists marketplace_order_financials_settlement_split on public.marketplace_order_financials;
create trigger marketplace_order_financials_settlement_split
before insert on public.marketplace_order_financials
for each row execute function public.marketplace_apply_settlement_financials();

-- 5. Corte semanal: además del cobrador «merchant», incluye el efectivo («driver»), pero solo de
--    pedidos con la regla nueva (los anteriores quedan fuera, igual que hoy).
do $patch$
declare
  v_def text;
  v_old constant text := 'o.collector=''merchant''';
  v_new constant text :=
    '(o.collector=''merchant'' or (o.collector=''driver'' and o.express_commission_percent is not null))';
  v_count integer;
begin
  v_def := pg_get_functiondef('public.marketplace_generate_closed_weekly_cuts()'::regprocedure);
  if position('o.express_commission_percent is not null' in v_def) > 0 then
    return; -- ya aplicado
  end if;
  v_count := (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old);
  if v_count <> 2 then
    raise exception 'marketplace_generate_closed_weekly_cuts: se esperaban 2 apariciones de % y hay %', v_old, v_count;
  end if;
  execute replace(v_def, v_old, v_new);
end
$patch$;

-- 6. Texto de la solicitud de reparto (el repartidor ve cuánto paga y cuánto cobra).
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
  if o.collector = 'driver' then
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

create or replace function public.marketplace_settlement_amount_text(p_amount numeric, p_currency text)
returns text
language sql
immutable
set search_path to 'public'
as $$
  select case when upper(coalesce(p_currency, '')) = 'CLP'
    then round(p_amount, 0)::bigint::text
    else trim(to_char(round(p_amount, 2), 'FM999999990.00')) end;
$$;
revoke all on function public.marketplace_settlement_amount_text(numeric, text) from public, anon, authenticated;

drop trigger if exists trg_marketplace_settlement_details on public.delivery_requests;
create trigger trg_marketplace_settlement_details
before insert on public.delivery_requests
for each row execute function public.marketplace_delivery_settlement_details();

-- 7. Confirmaciones del repartidor.
create table if not exists public.marketplace_order_driver_checks (
  order_id uuid not null references public.marketplace_orders(id) on delete cascade,
  kind text not null check (kind in ('paid_merchant', 'merchant_paid_me', 'collected_customer')),
  ok boolean not null,
  amount numeric(12,2),
  driver_id uuid not null,
  created_at timestamptz not null default now(),
  primary key (order_id, kind)
);
alter table public.marketplace_order_driver_checks enable row level security;
revoke all on table public.marketplace_order_driver_checks from anon, authenticated;

create or replace function public.marketplace_order_driver_checks_json(p_order_id uuid)
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce(jsonb_object_agg(c.kind, jsonb_build_object('ok', c.ok, 'amount', c.amount)), '{}'::jsonb)
  from public.marketplace_order_driver_checks c
  where c.order_id = p_order_id;
$$;
revoke all on function public.marketplace_order_driver_checks_json(uuid) from public, anon, authenticated;

create or replace function public.marketplace_driver_settlement_check(
  p_order_id uuid, p_kind text, p_ok boolean)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  o public.marketplace_orders%rowtype;
  v_take numeric;
  v_amount numeric;
  v_label text;
  v_was_no boolean;
begin
  if v_uid is null then raise exception 'No autorizado'; end if;
  if p_ok is null then raise exception 'Respuesta inválida'; end if;
  if p_kind not in ('paid_merchant', 'merchant_paid_me', 'collected_customer') then
    raise exception 'Confirmación inválida';
  end if;
  select * into o from public.marketplace_orders where id = p_order_id;
  if not found then raise exception 'Pedido no encontrado'; end if;
  if o.assigned_driver_id is distinct from v_uid then raise exception 'No autorizado'; end if;
  if o.express_commission_percent is null then
    raise exception 'Este pedido no usa la cuenta con el local';
  end if;
  v_take := coalesce(o.driver_payout, 0) + coalesce(o.tip_amount, 0);
  if p_kind = 'paid_merchant' then
    if o.collector <> 'driver' then raise exception 'Confirmación inválida'; end if;
    v_amount := o.total_amount - v_take;
    v_label := 'pagó al local ' || o.currency_code || ' '
      || public.marketplace_settlement_amount_text(v_amount, o.currency_code);
  elsif p_kind = 'merchant_paid_me' then
    if o.collector <> 'merchant' then raise exception 'Confirmación inválida'; end if;
    v_amount := v_take;
    v_label := 'recibió del local el envío y la propina ('
      || o.currency_code || ' ' || public.marketplace_settlement_amount_text(v_amount, o.currency_code) || ')';
  else
    if o.collector <> 'driver' then raise exception 'Confirmación inválida'; end if;
    v_amount := o.total_amount;
    v_label := 'cobró al cliente ' || o.currency_code || ' '
      || public.marketplace_settlement_amount_text(v_amount, o.currency_code);
  end if;

  select exists (select 1 from public.marketplace_order_driver_checks c
                 where c.order_id = p_order_id and c.kind = p_kind and c.ok = false)
    into v_was_no;

  insert into public.marketplace_order_driver_checks(order_id, kind, ok, amount, driver_id)
  values (p_order_id, p_kind, p_ok, v_amount, v_uid)
  on conflict (order_id, kind) do update
    set ok = excluded.ok, amount = excluded.amount, driver_id = excluded.driver_id, created_at = now();

  if p_ok = false and not v_was_no then
    -- No hay un mecanismo de avisos a administración: queda el mensaje de sistema en el pedido.
    insert into public.marketplace_order_messages(order_id, sender_id, sender_role, message_type, body)
    values (p_order_id, v_uid, 'system', 'system',
            'El repartidor indicó que NO ' || v_label || '. Administración fue avisada.');
  end if;
  return public.marketplace_order_driver_checks_json(p_order_id);
end $$;
revoke all on function public.marketplace_driver_settlement_check(uuid, text, boolean) from public, anon;
grant execute on function public.marketplace_driver_settlement_check(uuid, text, boolean) to authenticated;

-- 8. Vista de cuenta del pedido: local, repartidor asignado o administrador.
create or replace function public.marketplace_order_settlement_view(p_order_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  o public.marketplace_orders%rowtype;
  f public.marketplace_order_financials%rowtype;
  v_admin boolean := false;
  v_take numeric;
begin
  if v_uid is null then raise exception 'No autorizado'; end if;
  select * into o from public.marketplace_orders where id = p_order_id;
  if not found then raise exception 'Pedido no encontrado'; end if;
  v_admin := public.is_admin();
  if not v_admin then
    if o.assigned_driver_id is distinct from v_uid
       and not exists (
         select 1 from public.marketplace_merchant_users mu
         where mu.merchant_id = o.merchant_id and mu.user_id = v_uid and mu.active = true) then
      raise exception 'No autorizado';
    end if;
    if not exists (
      select 1 from public.account_runtime_bindings arb
      where arb.user_id = v_uid and arb.environment = o.channel) then
      raise exception 'Pedido de otro entorno no autorizado';
    end if;
  end if;
  if o.express_commission_percent is null then
    return jsonb_build_object('applies', false);
  end if;
  select * into f from public.marketplace_order_financials where order_id = p_order_id;
  v_take := coalesce(o.driver_payout, 0) + coalesce(o.tip_amount, 0);
  return jsonb_build_object(
    'applies', true,
    'collector', o.collector,
    'currency', o.currency_code,
    'total', o.total_amount,
    'take', v_take,
    'merchant_receives_from_driver', case when o.collector = 'driver' then o.total_amount - v_take else 0 end,
    'merchant_pays_driver', case when o.collector = 'merchant' then v_take else 0 end,
    'commission_percent', o.express_commission_percent,
    'commission_amount', o.express_commission_amount,
    'service_fee', coalesce(o.customer_service_fee, 0),
    'merchant_owes_express', coalesce(f.merchant_owes_express, 0),
    'merchant_owes_driver', coalesce(f.merchant_owes_driver, 0),
    'driver_owes_merchant', coalesce(f.driver_owes_merchant, 0),
    'settlement_status', f.settlement_status,
    'checks', public.marketplace_order_driver_checks_json(p_order_id)
  );
end $$;
revoke all on function public.marketplace_order_settlement_view(uuid) from public, anon;
grant execute on function public.marketplace_order_settlement_view(uuid) to authenticated;

-- 9. Comisión por local (solo administradores).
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
  return jsonb_build_object('commission_percent', coalesce(v_pct, 10), 'is_default', v_pct is null);
end $$;
revoke all on function public.admin_marketplace_merchant_commission_get(uuid) from public, anon;
grant execute on function public.admin_marketplace_merchant_commission_get(uuid) to authenticated;

create or replace function public.admin_marketplace_merchant_commission_set(
  p_merchant_id uuid, p_percent numeric)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_before numeric;
  v_zone uuid;
  v_ctx_zone text;
begin
  if auth.uid() is null or not public.is_admin() then raise exception 'No autorizado'; end if;
  if p_percent is null or p_percent < 0 or p_percent > 100 then
    raise exception 'La comisión debe estar entre 0 y 100';
  end if;
  select m.zone_id into v_zone from public.marketplace_merchants m where m.id = p_merchant_id;
  if not found then raise exception 'Local no encontrado'; end if;
  v_ctx_zone := public.admin_access_context() ->> 'zone_id';
  if v_ctx_zone is not null and v_ctx_zone <> v_zone::text then
    raise exception 'No autorizado para esta zona';
  end if;
  select s.commission_percent into v_before
  from public.marketplace_merchant_commission_settings s where s.merchant_id = p_merchant_id;
  insert into public.marketplace_merchant_commission_settings(merchant_id, commission_percent, updated_by, updated_at)
  values (p_merchant_id, round(p_percent, 2), auth.uid(), now())
  on conflict (merchant_id) do update
    set commission_percent = excluded.commission_percent,
        updated_by = excluded.updated_by,
        updated_at = now();
  perform public.admin_log_action(
    'update', 'marketplace_merchant_commission', p_merchant_id::text,
    jsonb_build_object('before', coalesce(v_before, 10), 'after', round(p_percent, 2)));
  return jsonb_build_object('commission_percent', round(p_percent, 2), 'is_default', false);
end $$;
revoke all on function public.admin_marketplace_merchant_commission_set(uuid, numeric) from public, anon;
grant execute on function public.admin_marketplace_merchant_commission_set(uuid, numeric) to authenticated;
