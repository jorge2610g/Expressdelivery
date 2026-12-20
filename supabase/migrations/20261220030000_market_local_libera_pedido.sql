-- Market · el local libera el pedido antes del retiro (pedido del propietario, 2026-12-20).
-- Con el interruptor por alcance `marketplace_pickup_release_enabled`
-- (Prueba encendido, Producción apagado) el repartidor no puede marcar el pedido
-- como recogido hasta que el local lo libere:
--   * cobró el local (transferencia / Mercado Pago): «Ya le pagué el envío» o
--     «El cliente paga en efectivo» (el pedido pasa a efectivo).
--   * efectivo: «Liberar pedido».
-- Antes del retiro el local puede cambiar el pago transferencia <-> efectivo.
-- Apagado: todo sigue como antes. Solo aplica a pedidos cobrados por el local o
-- por el repartidor (los prepagados por Express no mueven dinero en el retiro).

-- 1. Interruptor por alcance (copia de 20261219200000 + clave nueva).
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
    'marketplace_merchant_payments_enabled',
    'marketplace_courier_live_map_enabled',
    'marketplace_fixed_dispatch_enabled',
    'marketplace_pickup_release_enabled'
  ]::text[];
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('marketplace_pickup_release_enabled','preview',true)
on conflict do nothing;

-- 2. Columnas de la liberación.
alter table public.marketplace_orders
  add column if not exists released_at timestamptz,
  add column if not exists released_by uuid,
  add column if not exists release_mode text;

do $$
begin
  if not exists (select 1 from pg_constraint
                  where conname = 'marketplace_orders_release_mode_check') then
    alter table public.marketplace_orders
      add constraint marketplace_orders_release_mode_check
      check (release_mode is null or release_mode in ('paid_driver','cash'));
  end if;
end $$;

-- 3. ¿Aplica la liberación a este pedido? (zona del local + canal del pedido). Uso interno.
create or replace function public.marketplace_pickup_release_applies(p_order_id uuid)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  o public.marketplace_orders%rowtype;
  v_zone uuid;
begin
  select * into o from public.marketplace_orders where id = p_order_id;
  if not found or o.collector not in ('merchant','driver') then return false; end if;
  select coalesce(m.zone_id, o.zone_id) into v_zone
  from public.marketplace_merchants m where m.id = o.merchant_id;
  return public.feature_switch_enabled_v1(
    'marketplace_pickup_release_enabled', o.customer_id, coalesce(v_zone, o.zone_id),
    lower(coalesce(nullif(o.channel, ''), 'production')));
end $$;
revoke all on function public.marketplace_pickup_release_applies(uuid) from public, anon, authenticated;

-- 4. Guardia: sin liberar no se puede pasar a «recogido».
create or replace function public.marketplace_pickup_release_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order_id uuid;
  v_released timestamptz;
begin
  if tg_table_name = 'delivery_requests' then
    if new.status = 'picked_up' and old.status is distinct from 'picked_up'
       and new.marketplace_order_id is not null then
      v_order_id := new.marketplace_order_id;
      select released_at into v_released from public.marketplace_orders where id = v_order_id;
    else
      return new;
    end if;
  else
    if new.status = 'picked_up' and old.status is distinct from 'picked_up' then
      v_order_id := new.id;
      v_released := new.released_at;
    else
      return new;
    end if;
  end if;
  if v_released is null and public.marketplace_pickup_release_applies(v_order_id) then
    raise exception 'El local todavía no libera el pedido: debe liberarlo desde su panel antes del retiro.';
  end if;
  return new;
end $$;
revoke all on function public.marketplace_pickup_release_guard() from public, anon, authenticated;

drop trigger if exists marketplace_pickup_release_guard on public.delivery_requests;
create trigger marketplace_pickup_release_guard
before update of status on public.delivery_requests
for each row execute function public.marketplace_pickup_release_guard();

drop trigger if exists marketplace_pickup_release_guard on public.marketplace_orders;
create trigger marketplace_pickup_release_guard
before update of status on public.marketplace_orders
for each row execute function public.marketplace_pickup_release_guard();

-- 5. Tiempo real también para el repartidor asignado (la tabla solo guarda ids y un contador).
create or replace function public.marketplace_is_order_driver(p_order_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.marketplace_orders o
    where o.id = p_order_id and o.assigned_driver_id = auth.uid()
  ) or exists (
    select 1 from public.delivery_requests d
    where d.marketplace_order_id = p_order_id and d.courier_id = auth.uid()
  );
$$;
revoke all on function public.marketplace_is_order_driver(uuid) from public, anon;
grant execute on function public.marketplace_is_order_driver(uuid) to authenticated;

drop policy if exists marketplace_order_live_read on public.marketplace_order_live;
create policy marketplace_order_live_read on public.marketplace_order_live
  for select to authenticated
  using (
    customer_id = (select auth.uid())
    or public.marketplace_is_merchant_member(merchant_id)
    or public.marketplace_is_order_driver(order_id)
  );

-- 6. Saldos de la fila de finanzas recalculados con el cobrador actual del pedido.
--    Misma lógica que al crear (marketplace_apply_settlement_financials si el pedido tiene
--    comisión; la fórmula de marketplace_create_order_v2 si no).
create or replace function public.marketplace_release_recalc_financials(p_order_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  o public.marketplace_orders%rowtype;
  v_take numeric(12,2);
  v_comm numeric(12,2);
  v_owes_merchant_express numeric(12,2) := 0;
  v_driver_owes_merchant numeric(12,2) := 0;
  v_driver_owes_express numeric(12,2) := 0;
  v_express_owes_merchant numeric(12,2) := 0;
  v_express_owes_driver numeric(12,2) := 0;
  v_merchant_owes_driver numeric(12,2) := 0;
begin
  select * into o from public.marketplace_orders where id = p_order_id;
  if not found then return; end if;
  v_take := coalesce(o.driver_payout, 0) + coalesce(o.tip_amount, 0);
  if o.express_commission_percent is not null then
    v_comm := coalesce(o.express_commission_amount, 0);
    if o.collector = 'merchant' then
      v_merchant_owes_driver := v_take;
      v_owes_merchant_express := greatest(o.express_margin, 0);
      v_express_owes_merchant := greatest(-o.express_margin, 0);
    elsif o.collector = 'driver' then
      v_driver_owes_merchant := greatest(o.total_amount - v_take, 0);
      v_owes_merchant_express := greatest(o.express_margin, 0);
      v_express_owes_merchant := greatest(-o.express_margin, 0);
    else
      v_express_owes_merchant := greatest(o.merchant_products_amount - v_comm, 0);
      v_express_owes_driver := v_take;
    end if;
  else
    if o.collector = 'merchant' then
      v_merchant_owes_driver := v_take;
      v_owes_merchant_express := greatest(o.express_margin, 0);
      v_express_owes_merchant := case when o.express_margin < 0 then abs(o.express_margin) else 0 end;
    elsif o.collector = 'driver' then
      v_driver_owes_merchant := o.merchant_products_amount;
      v_driver_owes_express := greatest(o.express_margin, 0);
      v_express_owes_driver := case when o.express_margin < 0 then abs(o.express_margin) else 0 end;
    else
      v_express_owes_merchant := o.merchant_products_amount;
      v_express_owes_driver := v_take;
    end if;
  end if;
  update public.marketplace_order_financials
  set collector = o.collector,
      merchant_owes_driver = v_merchant_owes_driver,
      merchant_owes_express = v_owes_merchant_express,
      driver_owes_merchant = v_driver_owes_merchant,
      driver_owes_express = v_driver_owes_express,
      express_owes_merchant = v_express_owes_merchant,
      express_owes_driver = v_express_owes_driver,
      settlement_status = 'pending',
      updated_at = now()
  where order_id = p_order_id;
end $$;
revoke all on function public.marketplace_release_recalc_financials(uuid) from public, anon, authenticated;

-- 7. Aplica el cambio de pago (interno: lo usan dos RPC). Quita la liberación anterior.
create or replace function public.marketplace_release_apply_payment(
  p_order_id uuid, p_method text, p_actor uuid, p_role text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  o public.marketplace_orders%rowtype;
  v_take numeric;
  v_details text;
  v_from text;
begin
  select * into o from public.marketplace_orders where id = p_order_id for update;
  v_from := o.payment_method;
  update public.marketplace_orders
  set payment_method = p_method,
      collector = case when p_method = 'cash' then 'driver' else 'merchant' end,
      payment_status = case when p_method = 'cash' then 'pending' else 'paid' end,
      released_at = null, released_by = null, release_mode = null,
      updated_at = now()
  where id = p_order_id;

  perform public.marketplace_release_recalc_financials(p_order_id);

  -- Las confirmaciones del repartidor quedan desfasadas con el cobrador nuevo.
  delete from public.marketplace_order_driver_checks where order_id = p_order_id;

  -- Entrega ya creada: método de pago y texto para el repartidor.
  select * into o from public.marketplace_orders where id = p_order_id;
  v_take := coalesce(o.driver_payout, 0) + coalesce(o.tip_amount, 0);
  if o.express_commission_percent is not null then
    v_details := 'Pedido Express Delivery #' || left(o.id::text, 8)
      || case when o.collector = 'driver'
           then ' · PAGA AL LOCAL ' || o.currency_code || ' '
             || public.marketplace_settlement_amount_text(o.total_amount - v_take, o.currency_code)
             || ' · COBRA AL CLIENTE ' || o.currency_code || ' '
             || public.marketplace_settlement_amount_text(o.total_amount, o.currency_code)
           else ' · EL LOCAL TE PAGA ' || o.currency_code || ' '
             || public.marketplace_settlement_amount_text(v_take, o.currency_code)
             || ' · no cobrar al cliente' end;
  else
    v_details := 'Pedido Express Delivery #' || left(o.id::text, 8)
      || case when o.collector = 'driver'
           then ' · COBRAR AL CLIENTE ' || o.currency_code || ' ' || o.total_amount::text
           else ' · PEDIDO PREPAGADO: no cobrar al cliente' end;
  end if;
  update public.delivery_requests
  set payment_method = p_method, details = v_details
  where marketplace_order_id = p_order_id
    and status not in ('picked_up','in_transit','delivered','completed','cancelled');

  insert into public.marketplace_order_messages(order_id, sender_id, sender_role, message_type, body)
  values (p_order_id, p_actor, p_role, 'system',
    'El local cambió el pago de '
      || case when v_from = 'transfer' then 'transferencia' else 'efectivo' end
      || ' a ' || case when p_method = 'cash' then 'efectivo' else 'transferencia' end);
end $$;
revoke all on function public.marketplace_release_apply_payment(uuid, text, uuid, text) from public, anon, authenticated;

-- 8. Estado de la liberación: local, repartidor asignado o administrador.
create or replace function public.marketplace_order_release_state_v1(p_order_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  o public.marketplace_orders%rowtype;
  f public.marketplace_order_financials%rowtype;
  v_admin boolean;
  v_applies boolean;
  v_take numeric;
begin
  if v_uid is null then raise exception 'No autorizado'; end if;
  select * into o from public.marketplace_orders where id = p_order_id;
  if not found then raise exception 'Pedido no encontrado'; end if;
  v_admin := public.is_admin();
  if not v_admin then
    if not (public.marketplace_is_merchant_member(o.merchant_id) or public.marketplace_is_order_driver(p_order_id)) then
      raise exception 'No autorizado';
    end if;
    if not exists (select 1 from public.account_runtime_bindings arb
                   where arb.user_id = v_uid and arb.environment = o.channel) then
      raise exception 'Pedido de otro entorno no autorizado';
    end if;
  end if;
  v_applies := public.marketplace_pickup_release_applies(p_order_id);
  if not v_applies then
    return jsonb_build_object('applies', false);
  end if;
  select * into f from public.marketplace_order_financials where order_id = p_order_id;
  v_take := coalesce(o.driver_payout, 0) + coalesce(o.tip_amount, 0);
  return jsonb_build_object(
    'applies', true,
    'released', o.released_at is not null,
    'released_at', o.released_at,
    'release_mode', o.release_mode,
    'payment_method', o.payment_method,
    'collector', o.collector,
    'currency', o.currency_code,
    'total', o.total_amount,
    'take', v_take,
    'merchant_receives_from_driver', case when o.collector = 'driver' then greatest(o.total_amount - v_take, 0) else 0 end,
    'owes_driver_amount', coalesce(f.merchant_owes_driver, 0),
    'can_release', o.status in ('confirmed','preparing','ready','searching_driver','driver_assigned'),
    'can_change_payment', o.payment_method in ('cash','transfer')
      and o.status in ('preparing','ready','searching_driver','driver_assigned')
  );
end $$;
revoke all on function public.marketplace_order_release_state_v1(uuid) from public, anon;
grant execute on function public.marketplace_order_release_state_v1(uuid) to authenticated;

-- 9. El local libera el pedido.
create or replace function public.marketplace_merchant_release_order_v1(p_order_id uuid, p_mode text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  o public.marketplace_orders%rowtype;
  v_admin boolean;
  v_role text;
  v_mode text := lower(trim(coalesce(p_mode, '')));
  v_msg text;
begin
  if v_uid is null then raise exception 'No autorizado'; end if;
  if v_mode not in ('paid_driver','cash') then raise exception 'Modo de liberación inválido'; end if;
  select * into o from public.marketplace_orders where id = p_order_id for update;
  if not found then raise exception 'Pedido no encontrado'; end if;
  v_admin := public.is_admin();
  if not v_admin and not public.marketplace_is_merchant_member(o.merchant_id) then
    raise exception 'No autorizado';
  end if;
  if not v_admin and not exists (select 1 from public.account_runtime_bindings arb
                                 where arb.user_id = v_uid and arb.environment = o.channel) then
    raise exception 'Pedido de otro entorno no autorizado';
  end if;
  if not public.marketplace_pickup_release_applies(p_order_id) then
    raise exception 'Liberar el pedido no está activo para este pedido';
  end if;
  if o.status not in ('confirmed','preparing','ready','searching_driver','driver_assigned') then
    raise exception 'El pedido ya no se puede liberar en este estado';
  end if;
  if o.released_at is not null then
    return public.marketplace_order_release_state_v1(p_order_id);
  end if;
  v_role := case when v_admin then 'admin' else 'merchant' end;

  if v_mode = 'paid_driver' then
    if o.collector <> 'merchant' then
      raise exception 'Este pedido lo cobra el repartidor: usa «Liberar pedido»';
    end if;
    update public.marketplace_order_financials
    set merchant_owes_driver = 0,
        settlement_status = case
          when merchant_owes_express = 0 and driver_owes_merchant = 0 and driver_owes_express = 0
           and express_owes_merchant = 0 and express_owes_driver = 0 then 'settled'
          else 'partial' end,
        updated_at = now()
    where order_id = p_order_id;
    v_msg := 'El local liberó el pedido: ya pagó el envío al repartidor';
  else
    if o.collector = 'merchant' then
      if o.payment_method <> 'transfer' then
        raise exception 'Solo un pedido por transferencia puede pasar a efectivo';
      end if;
      perform public.marketplace_release_apply_payment(p_order_id, 'cash', v_uid, v_role);
    end if;
    v_msg := 'El local liberó el pedido: el cliente paga en efectivo';
  end if;

  update public.marketplace_orders
  set released_at = now(), released_by = v_uid, release_mode = v_mode, updated_at = now()
  where id = p_order_id;

  insert into public.marketplace_order_messages(order_id, sender_id, sender_role, message_type, body)
  values (p_order_id, v_uid, v_role, 'system', v_msg);

  return public.marketplace_order_release_state_v1(p_order_id);
end $$;
revoke all on function public.marketplace_merchant_release_order_v1(uuid, text) from public, anon;
grant execute on function public.marketplace_merchant_release_order_v1(uuid, text) to authenticated;

-- 10. El local cambia el pago transferencia <-> efectivo antes del retiro.
create or replace function public.marketplace_merchant_change_payment_v1(p_order_id uuid, p_method text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  o public.marketplace_orders%rowtype;
  v_admin boolean;
  v_method text := lower(trim(coalesce(p_method, '')));
begin
  if v_uid is null then raise exception 'No autorizado'; end if;
  if v_method not in ('cash','transfer') then raise exception 'Método de pago inválido'; end if;
  select * into o from public.marketplace_orders where id = p_order_id for update;
  if not found then raise exception 'Pedido no encontrado'; end if;
  v_admin := public.is_admin();
  if not v_admin and not public.marketplace_is_merchant_member(o.merchant_id) then
    raise exception 'No autorizado';
  end if;
  if not v_admin and not exists (select 1 from public.account_runtime_bindings arb
                                 where arb.user_id = v_uid and arb.environment = o.channel) then
    raise exception 'Pedido de otro entorno no autorizado';
  end if;
  if not public.marketplace_pickup_release_applies(p_order_id) then
    raise exception 'Cambiar el pago no está activo para este pedido';
  end if;
  if o.payment_method not in ('cash','transfer') then
    raise exception 'Solo se puede cambiar entre transferencia y efectivo';
  end if;
  if o.status not in ('preparing','ready','searching_driver','driver_assigned') then
    raise exception 'El pago ya no se puede cambiar en este estado';
  end if;
  if o.payment_method = v_method then
    return public.marketplace_order_release_state_v1(p_order_id);
  end if;
  perform public.marketplace_release_apply_payment(
    p_order_id, v_method, v_uid, case when v_admin then 'admin' else 'merchant' end);
  return public.marketplace_order_release_state_v1(p_order_id);
end $$;
revoke all on function public.marketplace_merchant_change_payment_v1(uuid, text) from public, anon;
grant execute on function public.marketplace_merchant_change_payment_v1(uuid, text) to authenticated;
