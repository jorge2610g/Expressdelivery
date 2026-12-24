-- El cliente cancela su pedido mientras el local no lo acepte (propietario, 26-12-2026).
-- La devolución automática sigue PAUSADA: un pedido pagado o con comprobante enviado no se
-- cancela aquí, y un pago que llegue después de cancelar queda como «reembolso por decidir».

create or replace function public.marketplace_customer_cancel_order_v1(
  p_order_id uuid, p_reason text default null)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_uid uuid := auth.uid();
  v_delivery uuid;
  v_reason text := left(trim(coalesce(p_reason, '')), 200);
  o public.marketplace_orders%rowtype;
  d public.delivery_requests%rowtype;
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  -- Primero la entrega y después el pedido, en el mismo orden que el local y el repartidor.
  select delivery_request_id into v_delivery from public.marketplace_orders
  where id = p_order_id and customer_id = v_uid;
  if v_delivery is not null then
    select * into d from public.delivery_requests where id = v_delivery for update;
  end if;
  select * into o from public.marketplace_orders
  where id = p_order_id and customer_id = v_uid for update;
  if o.id is null then raise exception 'Pedido no encontrado'; end if;
  if not exists (select 1 from public.account_runtime_bindings b
                 where b.user_id = v_uid and b.environment = o.channel) then
    raise exception 'Pedido de otro entorno no autorizado';
  end if;
  if o.status = 'cancelled' then return jsonb_build_object('ok', true); end if;
  if o.payment_status in ('paid', 'under_review') or o.transfer_submitted_at is not null then
    raise exception 'Este pedido ya está pagado. Escríbele al local para cancelarlo.';
  end if;
  if o.accepted_at is not null
     or o.status not in ('pending', 'awaiting_payment', 'awaiting_merchant') then
    raise exception 'El local ya aceptó tu pedido. Escríbele para cancelarlo.';
  end if;
  if o.delivery_request_id is distinct from v_delivery
     or coalesce(d.status, 'searching') <> 'searching' then
    raise exception 'El pedido acaba de cambiar. Intenta de nuevo';
  end if;

  update public.marketplace_orders
  set status = 'cancelled', cancelled_by = 'customer',
      cancel_reason = nullif(v_reason, ''),
      -- Un QR sin pagar deja de contar como «pendiente» y no bloquea otro pedido.
      payment_status = case when payment_method = 'global_qr' and payment_status = 'qr_pending'
        then 'disabled' else payment_status end,
      completed_at = now(), updated_at = now()
  where id = p_order_id;

  if d.id is not null then
    update public.delivery_requests set status = 'cancelled', updated_at = now() where id = d.id;
    insert into public.delivery_status_history(delivery_id, status, changed_by)
    values (d.id, 'cancelled', v_uid);
  end if;

  -- El cupón vuelve a quedar disponible.
  delete from public.marketplace_coupon_redemptions where order_id = p_order_id;

  insert into public.marketplace_order_messages(order_id, sender_id, sender_role, message_type, body)
  values (p_order_id, v_uid, 'system', 'system', 'El cliente canceló el pedido.'
    || case when v_reason <> '' then ' Motivo: ' || v_reason else '' end);

  -- El local se entera si ya lo había visto (un QR sin pagar nunca le llegó).
  if o.status <> 'awaiting_payment' then
    insert into public.notifications(user_id, title, body, type, metadata)
    select mu.user_id, 'Pedido cancelado',
      'El cliente canceló el pedido #' || upper(left(o.id::text, 6)) || '.', 'marketplace_order',
      jsonb_build_object('marketplace_order_id', o.id, 'merchant_id', o.merchant_id)
    from public.marketplace_merchant_users mu
    where mu.merchant_id = o.merchant_id and mu.active;
  end if;
  return jsonb_build_object('ok', true);
end $f$;
revoke all on function public.marketplace_customer_cancel_order_v1(uuid, text) from public, anon;
grant execute on function public.marketplace_customer_cancel_order_v1(uuid, text) to authenticated;

-- Un pedido cancelado no revive (pantalla del local atrasada o un pago tardío).
create or replace function public.marketplace_order_stays_cancelled_v1()
returns trigger language plpgsql security definer set search_path = public as $f$
begin
  if old.status = 'cancelled' and new.status is distinct from 'cancelled' then
    raise exception 'Este pedido está cancelado';
  end if;
  return new;
end $f$;
revoke all on function public.marketplace_order_stays_cancelled_v1() from public, anon, authenticated;
drop trigger if exists a9_marketplace_order_stays_cancelled on public.marketplace_orders;
create trigger a9_marketplace_order_stays_cancelled
before update of status on public.marketplace_orders
for each row execute function public.marketplace_order_stays_cancelled_v1();

-- Pago confirmado después de cancelar: no se pierde en silencio. Queda para que el
-- superadministrador decida el reembolso y se avisa al cliente.
create or replace function public.marketplace_late_payment_flag_v1()
returns trigger language plpgsql security definer set search_path = public as $f$
begin
  if new.status = 'cancelled' and new.payment_status = 'paid'
     and old.payment_status is distinct from 'paid' then
    insert into public.marketplace_order_refunds(order_id, status, amount)
    values (new.id, 'pending', new.total_amount)
    on conflict (order_id) do nothing;
    insert into public.marketplace_order_messages(order_id, sender_id, sender_role, message_type, body)
    values (new.id, new.customer_id, 'system', 'system',
      'Llegó el pago después de cancelar el pedido. Express lo revisa.');
    insert into public.notifications(user_id, title, body, type, metadata)
    values (new.customer_id, 'Recibimos tu pago',
      'Tu pedido ya estaba cancelado. Express revisará la devolución.', 'marketplace_order',
      jsonb_build_object('marketplace_order_id', new.id));
    perform public.admin_push_send_v1('refund:' || new.id, new.channel, new.zone_id, null,
      'refund', new.id::text, 'Reembolso por decidir',
      'Pago recibido de un pedido cancelado · #' || upper(left(new.id::text, 6)));
  end if;
  return null;
end $f$;
revoke all on function public.marketplace_late_payment_flag_v1() from public, anon, authenticated;
drop trigger if exists zz_marketplace_late_payment on public.marketplace_orders;
create trigger zz_marketplace_late_payment
after update of payment_status on public.marketplace_orders
for each row execute function public.marketplace_late_payment_flag_v1();
