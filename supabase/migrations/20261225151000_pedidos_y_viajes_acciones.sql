create or replace function public.admin_service_action_v1(p_channel text, p_id uuid, p_action text, p_driver_id uuid default null,
  p_reason text default null, p_exclude boolean default false, p_refund text default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  v_channel text := public.admin_assert_environment(p_channel); v_admin uuid := auth.uid(); l record; r jsonb; v_reason text := left(trim(coalesce(p_reason, '')), 200);
  v_old uuid; v_new text; v_oldname text; v_text text; v_clone uuid; v_state text; v_what text; v_cash numeric; v_refund text; v_delivery uuid;
  q public.ride_requests%rowtype; t public.trips%rowtype; o public.marketplace_orders%rowtype; d public.delivery_requests%rowtype;
begin
  select * into l from public.admin_service_locate_v1(p_id);
  if l.channel is distinct from v_channel then raise exception 'Pertenece a otro entorno'; end if;
  perform public.admin_effective_zone_id(l.zone);
  perform set_config('app.runtime_channel', v_channel, true);
  -- Se bloquea en el mismo orden que usan el repartidor y el local: entrega y luego pedido.
  if l.kind = 'ride' then
    select * into t from public.trips x where x.ride_request_id = l.id for update;
    select * into q from public.ride_requests x where x.id = l.id for update;
  else
    if l.kind = 'order' then select x.delivery_request_id into v_delivery from public.marketplace_orders x where x.id = l.id; else v_delivery := l.id; end if;
    if v_delivery is not null then select * into d from public.delivery_requests x where x.id = v_delivery for update; end if;
    if l.kind = 'order' then
      select * into o from public.marketplace_orders x where x.id = l.id for update;
      if o.delivery_request_id is distinct from v_delivery then raise exception 'El pedido acaba de cambiar. Intenta de nuevo'; end if;
    end if;
  end if;
  select s.row_data into r from public.admin_service_rows_v1(v_channel, l.zone, now(), now(), l.id) s where s.row_data->>'kind' = l.kind;
  if r is null then raise exception 'No autorizado'; end if;
  if not public.admin_service_can_v1(r, l.zone) ? p_action or p_action in ('refund','refund_done') then
    raise exception 'Esta acción ya no está disponible. Actualiza la lista'; end if;
  if p_action <> 'assign' and char_length(v_reason) < 5 then raise exception 'Escribe el motivo (mínimo 5 letras)'; end if;
  v_state := r->>'state'; v_old := (r->>'driver_id')::uuid;
  v_oldname := coalesce(nullif(trim(r->>'driver_name'), ''), 'Conductor');
  v_what := case r->>'service' when 'viaje' then 'viaje' when 'envio' then 'envío' else 'pedido' end;

  if p_action in ('assign','reassign') then
    if p_driver_id is null or p_driver_id is not distinct from v_old then raise exception 'Elige otra persona'; end if;
    if not exists (select 1 from jsonb_array_elements(public.admin_service_drivers_v1(v_channel, l.id)) e where (e->>'id')::uuid = p_driver_id and not (e->>'busy')::boolean) then
      raise exception 'Ya no está disponible. Elige a otra persona'; end if;
    select coalesce(nullif(trim(u.full_name), ''), 'Conductor') into v_new from public.users u where u.id = p_driver_id;
    delete from public.service_driver_exclusions where driver_id = p_driver_id and service_id in (l.id, d.id);
    v_text := case when p_action = 'assign' then 'Asignó a mano a ' || v_new else 'Reasignó de ' || v_oldname || ' a ' || v_new || ' · ' || v_reason end;
    if l.kind = 'ride' and p_action = 'assign' then
      if q.reserved_driver_id is not null then update public.ride_requests set reserved_driver_id = null, reserved_at = null where id = q.id; end if;
      perform public.admin_assign_ride_v2(q.id, p_driver_id, null, v_channel);
      update public.ride_dispatch_attempts set status = 'cancelled', responded_at = now() where ride_request_id = q.id and status = 'pending';
    elsif l.kind = 'ride' and v_state = 'asig' then
      perform public.admin_trip_action_v1(t.id, 'reassign', v_channel, p_driver_id, v_reason);
    elsif l.kind = 'ride' then
      update public.trips set driver_id = p_driver_id where id = t.id;
    else
      update public.delivery_requests set courier_id = p_driver_id, status = case when status = 'searching' then 'accepted' else status end, updated_at = now() where id = d.id;
      update public.delivery_dispatch_attempts set status = 'cancelled', responded_at = now() where delivery_request_id = d.id and status = 'pending';
      if p_action = 'assign' then insert into public.delivery_status_history(delivery_id, status, changed_by) values (d.id, 'accepted', v_admin); end if;
      if l.kind = 'order' then
        update public.marketplace_orders set assigned_driver_id = p_driver_id, status = case when v_state = 'busca' then 'driver_assigned' else status end, updated_at = now() where id = o.id;
        if v_state = 'asig' then delete from public.marketplace_order_driver_checks where order_id = o.id and driver_id = v_old; end if;
      end if;
    end if;
    if not (l.kind = 'ride' and (p_action = 'assign' or v_state = 'asig')) then
      update public.driver_profiles set online_status = 'busy', updated_at = now() where id = p_driver_id;
      if v_old is not null then update public.driver_profiles set online_status = 'online', updated_at = now() where id = v_old and approval_status = 'approved'; end if;
      insert into public.notifications(user_id, title, body, type)
      select n.u, n.t, n.b, n.k from (values
        (p_driver_id, initcap(left(v_what, 1)) || substr(v_what, 2) || ' asignado', case when v_state = 'curso' then v_oldname || ' ya lo retiró y te lo entregará. Su teléfono: ' || coalesce(r->>'driver_phone', 'míralo con Soporte') || '.' else 'Soporte te asignó un ' || v_what || '.' end, case when l.kind = 'ride' then 'ride_assigned' else 'delivery_assigned' end),
        (v_old, initcap(left(v_what, 1)) || substr(v_what, 2) || ' reasignado', case when v_state = 'curso' then 'Entrégaselo a ' || v_new || coalesce('. Su teléfono: ' || (select nullif(trim(u.phone), '') from public.users u where u.id = p_driver_id), '') || '.' else 'Soporte lo asignó a otra persona. Ya puedes recibir otros.' end, case when l.kind = 'ride' then 'trip_status' else 'delivery_status' end),
        (case when l.kind = 'order' and p_action = 'assign' then null else (r->>'customer_id')::uuid end, case when p_action = 'assign' then 'Repartidor asignado' else 'Cambio de repartidor' end, v_new || ' lleva ahora tu ' || v_what || '.', case when l.kind = 'ride' then 'trip_status' else 'delivery_status' end)) n(u, t, b, k)
      where n.u is not null;
    end if;

  elsif p_action = 'release' then
    v_text := 'Liberó a ' || v_oldname || ' · ' || v_reason || '. Se busca a otra persona';
    if p_exclude then insert into public.service_driver_exclusions(service_id, driver_id, created_by) values (case when l.kind = 'ride' then l.id else d.id end, v_old, v_admin) on conflict do nothing; end if;
    if l.kind = 'ride' then
      -- El viaje anterior queda en el historial del conductor, unido a una copia ya cancelada. La solicitud del
      -- pasajero sigue siendo la misma, con su precio, cupón y saldo reservado, y vuelve a buscar.
      insert into public.ride_requests select (jsonb_populate_record(null::public.ride_requests, to_jsonb(q) || jsonb_build_object('id', gen_random_uuid(), 'status', 'cancelled',
        'cancellation_reason', 'Liberado por soporte', 'scheduled_for', null, 'dispatch_style', 'bidding', 'extra_trip', false, 'wallet_apply_requested', false, 'wallet_apply_amount', 0,
        'benefit_coupon_code', null, 'benefit_coupon_program_id', null, 'benefit_user_coupon_id', null, 'benefit_discount_amount', 0, 'benefit_coupon_auto', false,
        'whatsapp_preview_confirmed_fare', null, 'queued_driver_id', null, 'queued_trip_id', null, 'reserved_driver_id', null))).* returning id into v_clone;
      update public.trips set ride_request_id = v_clone, status = 'cancelled', cancellation_reason = 'Liberado por soporte: ' || v_reason where id = t.id;
      insert into public.trip_status_history(trip_id, status, changed_by) values (t.id, 'cancelled', v_admin);
      update public.driver_offers set status = 'expired' where ride_request_id = q.id and status in ('pending','selected','declined');
      update public.ride_dispatch_attempts set status = 'cancelled', responded_at = now() where ride_request_id = q.id and status = 'pending';
      update public.ride_requests set status = 'searching', cancellation_reason = null, updated_at = now(), dispatch_round = coalesce(dispatch_round, 0) + 1, dispatch_exhausted_at = null,
        dispatch_window_ends_at = case when dispatch_style = 'sequential' then now() + interval '180 seconds' end, reserved_driver_id = null, reserved_at = null, queued_driver_id = null, queued_trip_id = null, queued_at = null,
        expires_at = now() + interval '4 minutes' where id = q.id;
      if q.dispatch_style = 'sequential' then perform public.fixed_dispatch_advance_v1(q.id); end if;
    else
      update public.delivery_requests set courier_id = null, status = 'searching', dispatch_round = coalesce(dispatch_round, 0) + 1, dispatch_exhausted_at = null, updated_at = now() where id = d.id;
      update public.delivery_dispatch_attempts set status = 'cancelled', responded_at = now() where delivery_request_id = d.id and status = 'pending';
      insert into public.delivery_status_history(delivery_id, status, changed_by, reason) values (d.id, 'searching', v_admin, v_reason);
      if l.kind = 'order' then
        update public.marketplace_orders set assigned_driver_id = null, status = 'searching_driver', updated_at = now() where id = o.id;
        delete from public.marketplace_order_driver_checks where order_id = o.id and driver_id = v_old;
      end if;
    end if;
    update public.driver_profiles set online_status = 'online', updated_at = now() where id = v_old and approval_status = 'approved';
    if l.kind <> 'ride' and d.dispatch_style = 'sequential' then perform public.delivery_fixed_dispatch_advance_v1(d.id); end if;
    insert into public.notifications(user_id, title, body, type) values
      (v_old, initcap(left(v_what, 1)) || substr(v_what, 2) || ' liberado', 'Soporte te liberó de este ' || v_what || '. Ya puedes recibir otros.', case when l.kind = 'ride' then 'trip_status' else 'delivery_status' end);
    if l.kind <> 'order' then insert into public.notifications(user_id, title, body, type) values
      ((r->>'customer_id')::uuid, 'Buscando otro ' || case when v_what = 'viaje' then 'conductor' else 'repartidor' end, 'Tu ' || v_what || ' sigue activo y conserva su precio.', case when l.kind = 'ride' then 'trip_status' else 'delivery_status' end); end if;

  elsif p_action = 'cancel' then
    v_text := 'Canceló · ' || v_reason;
    if l.kind = 'ride' then
      if t.id is not null then
        if v_state = 'asig' then perform public.admin_trip_action_v1(t.id, 'cancel', v_channel, null, v_reason);
        else
          update public.trips set status = 'cancelled', cancellation_reason = 'Cancelado por soporte: ' || v_reason where id = t.id;
          insert into public.trip_status_history(trip_id, status, changed_by) values (t.id, 'cancelled', v_admin);
          update public.ride_requests set status = 'cancelled', cancellation_reason = 'Cancelado por soporte', updated_at = now() where id = q.id;
          update public.driver_profiles set online_status = 'online', updated_at = now() where id = v_old and approval_status = 'approved';
          insert into public.notifications(user_id, title, body, type) values
            (v_old, 'Envío cancelado', 'Soporte canceló este envío. Devuelve el paquete a quien lo envió. Motivo: ' || v_reason, 'trip_cancelled'),
            (q.passenger_id, 'Envío cancelado', 'Soporte canceló tu envío. El repartidor te devolverá el paquete. Motivo: ' || v_reason, 'trip_cancelled');
        end if;
      else
        update public.ride_requests set status = 'cancelled', cancellation_reason = 'Cancelado por soporte: ' || v_reason, updated_at = now() where id = q.id;
        update public.driver_offers set status = 'expired' where ride_request_id = q.id and status = 'pending';
        update public.ride_dispatch_attempts set status = 'cancelled', responded_at = now() where ride_request_id = q.id and status = 'pending';
        insert into public.notifications(user_id, title, body, type) values (q.passenger_id, initcap(left(v_what, 1)) || substr(v_what, 2) || ' cancelado', 'Soporte canceló tu ' || v_what || '. Motivo: ' || v_reason, 'trip_cancelled');
      end if;
    else
      if l.kind = 'order' then
        if o.payment_status = 'paid' and o.payment_method <> 'cash' then
          if public.is_admin() then
            if coalesce(p_refund, '') not in ('yes','no') then raise exception 'Elige si se devuelve el dinero al cliente'; end if;
            v_refund := case when p_refund = 'no' then 'none' when o.payment_method = 'mercado_pago' then 'processing' else 'manual' end;
          else v_refund := 'pending'; end if;
          insert into public.marketplace_order_refunds(order_id, status, amount, decided_by, decided_at)
          values (o.id, v_refund, o.total_amount, case when v_refund <> 'pending' then v_admin end, case when v_refund <> 'pending' then now() end)
          on conflict (order_id) do nothing;
          v_text := v_text || case v_refund when 'none' then ' · sin reembolso' when 'pending' then ' · reembolso por decidir' when 'manual' then ' · devolver a mano' else ' · con reembolso' end;
        end if;
        update public.marketplace_orders set status = 'cancelled', cancel_reason = v_reason, cancelled_by = 'admin', completed_at = now(), updated_at = now() where id = o.id;
        v_cash := case when v_state = 'curso' then (r->>'cash_to_merchant')::numeric end;
        update public.marketplace_order_financials set merchant_owes_driver = coalesce(v_cash, 0), merchant_owes_express = 0, driver_owes_merchant = 0, driver_owes_express = 0, express_owes_merchant = 0, express_owes_driver = 0,
          settlement_status = case when coalesce(v_cash, 0) > 0 then 'pending' else 'settled' end, updated_at = now() where order_id = o.id;
        insert into public.marketplace_order_messages(order_id, sender_id, sender_role, message_type, body) values (o.id, v_admin, 'system', 'system',
          'Express canceló el pedido. Motivo: ' || v_reason || '.' || case when v_cash > 0 then ' El local debe devolverle al repartidor ' || o.currency_code || ' ' || public.courier_money_text(v_cash) || '.' else '' end);
        if v_cash > 0 then v_text := v_text || ' · el local le devuelve ' || o.currency_code || ' ' || public.courier_money_text(v_cash) || ' a ' || v_oldname; end if;
      end if;
      if d.id is not null and d.status not in ('delivered','cancelled') then
        update public.delivery_requests set status = 'cancelled', updated_at = now() where id = d.id;
        update public.delivery_dispatch_attempts set status = 'cancelled', responded_at = now() where delivery_request_id = d.id and status = 'pending';
        insert into public.delivery_status_history(delivery_id, status, changed_by, reason) values (d.id, 'cancelled', v_admin, v_reason);
      end if;
      if d.courier_id is not null then
        update public.driver_profiles set online_status = 'online', updated_at = now() where id = d.courier_id and approval_status = 'approved';
        insert into public.notifications(user_id, title, body, type) values (d.courier_id, 'Pedido cancelado', 'Soporte canceló este pedido. Motivo: ' || v_reason || '.'
          || case when v_state = 'curso' then ' Devuélvelo a quien te lo entregó.' else '' end
          || case when v_cash > 0 then ' El local te debe devolver ' || o.currency_code || ' ' || public.courier_money_text(v_cash) || '.' else '' end, 'delivery_cancelled');
      end if;
      if l.kind = 'delivery' then insert into public.notifications(user_id, title, body, type) values (d.customer_id, 'Envío cancelado', 'Soporte canceló tu envío. Motivo: ' || v_reason, 'delivery_cancelled'); end if;
      if v_refund = 'pending' then perform public.admin_push_send_v1('refund:' || o.id, v_channel, l.zone, null, 'refund', o.id::text, 'Reembolso por decidir', (r->>'merchant_name') || ' · pedido #' || (r->>'ref')); end if;
    end if;

  elsif p_action in ('accept','ready') then
    v_text := case p_action when 'accept' then 'Aceptó por el local · ' else 'Marcó listo y buscó repartidor · ' end || v_reason;
    if p_action = 'accept' then
      if o.payment_method <> 'cash' and o.payment_status <> 'paid' then raise exception 'Primero hay que aprobar el pago'; end if;
      update public.marketplace_orders set status = 'preparing', accepted_at = coalesce(accepted_at, now()), updated_at = now() where id = o.id;
    else
      -- No usa la función del local porque su respuesta exige que la cuenta esté en el mismo entorno del pedido.
      perform public.admin_order_dispatch_v1(o.id);
    end if;

  elsif p_action in ('start','complete') and l.kind = 'ride' then
    v_text := case when p_action = 'start' then case when v_what = 'viaje' then 'Inició el viaje · ' else 'Marcó retirado · ' end else case when v_what = 'viaje' then 'Completó el viaje · ' else 'Marcó entregado · ' end end || v_reason;
    perform public.admin_trip_action_v1(t.id, p_action, v_channel, null, v_reason);

  else
    v_text := case p_action when 'start' then 'Marcó retirado · ' else 'Marcó entregado · ' end || v_reason;
    if p_action = 'start' then
      update public.delivery_requests set status = 'picked_up', updated_at = now() where id = d.id;
      insert into public.delivery_status_history(delivery_id, status, changed_by) values (d.id, 'picked_up', v_admin);
      if l.kind = 'order' then update public.marketplace_orders set status = 'picked_up', updated_at = now() where id = o.id; end if;
      insert into public.notifications(user_id, title, body, type) values (d.courier_id, 'Pedido retirado', 'Soporte marcó el pedido como retirado. Sigue hacia el cliente.', 'delivery_status');
    else
      update public.delivery_requests set status = 'delivered', completed_at = now(), updated_at = now() where id = d.id;
      insert into public.delivery_status_history(delivery_id, status, changed_by) values (d.id, 'delivered', v_admin);
      if l.kind = 'order' then update public.marketplace_orders set status = 'delivered', completed_at = now(), updated_at = now() where id = o.id; end if;
      insert into public.payment_transactions(payer_id, payee_id, delivery_id, method, amount, currency, status, paid_at)
      values (d.customer_id, d.courier_id, d.id, d.payment_method, coalesce(d.proposed_fare, 0), coalesce(d.currency, 'BOB'),
        case when d.payment_method in ('cash','transfer') then 'paid' else 'pending' end, case when d.payment_method in ('cash','transfer') then now() end)
      on conflict (delivery_id) where delivery_id is not null do nothing;
      update public.driver_profiles set online_status = 'online', updated_at = now() where id = d.courier_id;
      insert into public.notifications(user_id, title, body, type) values (d.courier_id, 'Delivery completado', 'La entrega quedó finalizada y registrada en tus ganancias.', 'delivery_completed');
      if l.kind = 'delivery' then insert into public.notifications(user_id, title, body, type) values (d.customer_id, 'Envío entregado', 'Tu envío fue entregado.', 'delivery_status'); end if;
    end if;
  end if;

  perform public.admin_log_action('service_' || p_action, 'service', l.id::text, jsonb_strip_nulls(jsonb_build_object('text', v_text, 'reason', nullif(v_reason, ''), 'kind', l.kind, 'from_state', v_state,
    'previous_driver_id', v_old, 'new_driver_id', p_driver_id, 'refund', v_refund, 'merchant_returns_cash', v_cash)));
  return jsonb_build_object('ok', true, 'refund', v_refund);
end $$;

-- Crea la entrega de un pedido listo. Mismo registro que usa el local al marcar «Listo».
create or replace function public.admin_order_dispatch_v1(p_order_id uuid) returns void
language plpgsql security definer set search_path to 'public' as $$
declare o public.marketplace_orders%rowtype; m public.marketplace_merchants%rowtype; v_id uuid;
begin
  select * into o from public.marketplace_orders where id = p_order_id for update;
  select * into m from public.marketplace_merchants where id = o.merchant_id;
  if o.status not in ('confirmed','preparing','ready') then raise exception 'El pedido no puede pasar a listo'; end if;
  if m.latitude is null or m.longitude is null then raise exception 'Falta la ubicación del local'; end if;
  if o.delivery_request_id is null then
    insert into public.delivery_requests(customer_id, package_type, pickup_address, pickup_latitude, pickup_longitude, dropoff_address, dropoff_latitude, dropoff_longitude,
      details, proposed_fare, customer_charge_amount, currency, payment_method, status, route_distance_km, marketplace_order_id, channel)
    values (o.customer_id, 'purchase', coalesce(m.address, m.name), m.latitude, m.longitude, o.dropoff_address, o.dropoff_latitude, o.dropoff_longitude,
      'Pedido Express Delivery #' || left(o.id::text, 8) || case when o.payment_method = 'cash' then ' · COBRAR AL CLIENTE ' || o.currency_code || ' ' || o.total_amount::text else ' · PEDIDO PREPAGADO: no cobrar al cliente' end,
      greatest(o.driver_payout + o.tip_amount, 0.01), o.total_amount, o.currency_code, case when o.payment_method in ('transfer','mercado_pago','wallet') then o.payment_method else 'cash' end,
      'searching', o.distance_km, o.id, o.channel) returning id into v_id;
  end if;
  update public.marketplace_orders set delivery_request_id = coalesce(delivery_request_id, v_id), status = 'searching_driver', accepted_at = coalesce(accepted_at, now()), updated_at = now() where id = o.id;
end $$;
revoke all on function public.admin_order_dispatch_v1(uuid) from public, anon, authenticated;

-- Reembolso: decide y ejecuta solo el superadministrador. p_step: yes, no, done (devuelto a mano), claim (lo pide la función de Mercado Pago).
create or replace function public.admin_order_refund_v1(p_channel text, p_order_id uuid, p_step text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_channel text := public.admin_assert_environment(p_channel); o public.marketplace_orders%rowtype; f public.marketplace_order_refunds%rowtype; v_status text; v_text text;
begin
  if not public.is_admin() then raise exception 'Solo el administrador principal puede reembolsar'; end if;
  if p_step not in ('yes','no','done','claim') then raise exception 'Acción inválida'; end if;
  select * into o from public.marketplace_orders where id = p_order_id for update;
  if o.id is null or o.channel is distinct from v_channel then raise exception 'Pedido no encontrado'; end if;
  if o.status <> 'cancelled' then raise exception 'El pedido no está cancelado'; end if;
  if o.payment_status = 'refunded' then raise exception 'Este pago ya fue devuelto'; end if;
  if o.payment_status <> 'paid' or o.payment_method = 'cash' then raise exception 'Este pedido no tiene un pago que devolver'; end if;
  select * into f from public.marketplace_order_refunds where order_id = o.id for update;
  if f.status = 'refunded' then raise exception 'Este pago ya fue devuelto'; end if;
  if p_step = 'claim' then
    if o.payment_method <> 'mercado_pago' or coalesce(f.status, '') not in ('processing','failed') then raise exception 'No hay un reembolso por enviar'; end if;
    if o.provider_reference is null then raise exception 'El pedido no tiene el número de pago de Mercado Pago'; end if;
    update public.marketplace_order_refunds set status = 'processing', error = null, attempts = attempts + 1, updated_at = now() where order_id = o.id;
    return jsonb_build_object('merchant_id', o.merchant_id, 'payment_id', o.provider_reference, 'amount', f.amount, 'currency', o.currency_code);
  end if;
  if p_step = 'done' and coalesce(f.status, '') <> 'manual' then raise exception 'Este reembolso no es a mano'; end if;
  v_status := case p_step when 'no' then 'none' when 'done' then 'refunded' else case when o.payment_method = 'mercado_pago' then 'processing' else 'manual' end end;
  insert into public.marketplace_order_refunds(order_id, status, amount, decided_by, decided_at) values (o.id, v_status, o.total_amount, auth.uid(), now())
  on conflict (order_id) do update set status = excluded.status, decided_by = excluded.decided_by, decided_at = now(), error = null, updated_at = now();
  if p_step = 'done' then perform public.marketplace_order_refunded_v1(o.id); end if;
  v_text := case p_step when 'no' then 'Eligió no reembolsar' when 'done' then 'Marcó el dinero como devuelto' else 'Pidió el reembolso' end;
  perform public.admin_log_action('service_refund', 'service', o.id::text, jsonb_build_object('text', v_text, 'step', p_step, 'amount', o.total_amount));
  return jsonb_build_object('ok', true, 'status', v_status);
end $$;

create or replace function public.marketplace_order_refunded_v1(p_order_id uuid) returns void
language plpgsql security definer set search_path to 'public' as $$
declare o public.marketplace_orders%rowtype;
begin
  update public.marketplace_orders set payment_status = 'refunded', updated_at = now() where id = p_order_id and payment_status = 'paid' returning * into o;
  if o.id is null then return; end if;
  perform set_config('app.runtime_channel', o.channel, true);
  insert into public.notifications(user_id, title, body, type, metadata) values (o.customer_id, 'Te devolvimos tu dinero',
    o.currency_code || ' ' || public.courier_money_text(o.total_amount) || case when o.payment_method = 'mercado_pago' then ' vuelve al medio con que pagaste en Mercado Pago.' else ' por el pedido que se canceló.' end,
    'marketplace_order', jsonb_build_object('marketplace_order_id', o.id, 'merchant_id', o.merchant_id, 'zone_id', o.zone_id));
end $$;
revoke all on function public.marketplace_order_refunded_v1(uuid) from public, anon, authenticated;

create or replace function public.service_order_refund_finish_v1(p_order_id uuid, p_ok boolean, p_refund_id text, p_error text) returns void
language plpgsql security definer set search_path to 'public' as $$
begin
  update public.marketplace_order_refunds set status = case when p_ok then 'refunded' else 'failed' end, provider_refund_id = coalesce(p_refund_id, provider_refund_id),
    error = case when p_ok then null else left(p_error, 300) end, updated_at = now() where order_id = p_order_id and status = 'processing';
  if found and p_ok then perform public.marketplace_order_refunded_v1(p_order_id); end if;
end $$;
revoke all on function public.service_order_refund_finish_v1(uuid,boolean,text,text) from public, anon, authenticated;
grant execute on function public.service_order_refund_finish_v1(uuid,boolean,text,text) to service_role;

-- Chat del panel con el local, dentro del chat del pedido.
create or replace function public.admin_order_chat_v1(p_channel text, p_order_id uuid, p_body text default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_channel text := public.admin_assert_environment(p_channel); v_body text := left(trim(coalesce(p_body, '')), 1000);
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  if not exists (select 1 from public.marketplace_orders o where o.id = p_order_id and o.channel = v_channel) then raise exception 'Pedido no encontrado'; end if;
  if v_body <> '' then insert into public.marketplace_order_messages(order_id, sender_id, sender_role, message_type, body) values (p_order_id, auth.uid(), 'admin', 'text', v_body); end if;
  return (select coalesce(jsonb_agg(jsonb_build_object('id', m.id, 'role', m.sender_role, 'body', m.body, 'created_at', m.created_at) order by m.created_at), '[]') from public.marketplace_order_messages m where m.order_id = p_order_id);
end $$;

do $$
declare f text;
begin
  foreach f in array array['admin_service_action_v1(text,uuid,text,uuid,text,boolean,text)','admin_order_refund_v1(text,uuid,text)','admin_order_chat_v1(text,uuid,text)'] loop
    execute 'revoke all on function public.' || f || ' from public, anon';
    execute 'grant execute on function public.' || f || ' to authenticated';
  end loop;
end $$;
