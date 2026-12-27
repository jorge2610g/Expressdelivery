-- Copia de las funciones del panel tal como están en la base real (2026-12-27), solo para la prueba.

CREATE OR REPLACE FUNCTION public.admin_service_can_v1(r jsonb, p_zone uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(a order by n), '[]'::jsonb) from (
    select a, n from unnest(case r->>'state'
      when 'nuevo' then array['accept','cancel'] when 'pago' then array['cancel'] when 'prep' then array['ready','cancel']
      when 'busca' then array['assign','cancel'] when 'prog' then array['assign','cancel']
      when 'asig' then array['start','reassign','release','cancel']
      when 'curso' then case when r->>'service' = 'viaje' then array['complete'] else array['complete','reassign','cancel'] end
      when 'canc' then case when r->>'refund' in ('pending','none','failed','processing') then array['refund'] when r->>'refund' = 'manual' then array['refund_done'] else array[]::text[] end
      else array[]::text[] end) with ordinality u(a, n)
    where r->>'raw_status' <> 'emergency' and case
      when a in ('accept','ready','refund','refund_done') or (a = 'assign' and r->>'kind' = 'ride') then public.is_admin()
      else public.admin_can(case when r->>'kind' = 'ride' then 'trips.' else 'delivery.' end || a, p_zone) end) q;
$function$;

CREATE OR REPLACE FUNCTION public.admin_service_rows_v1(p_channel text, p_zone uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(row_data jsonb)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with rides as (
    select r.id, t.id as trip_id, r.passenger_id as customer_id, t.driver_id, r.zone_id, r.created_at,
      case when r.service_mode = 'parcel' or r.merchant_courier then 'envio' else 'viaje' end as service,
      case when t.id is null then case when r.status = 'cancelled' then 'canc'
             when r.scheduled_for is not null and r.scheduled_published_at is null then 'prog' else 'busca' end
           when t.status = 'completed' then 'fin' when t.status = 'cancelled' then 'canc'
           when t.status in ('in_progress','emergency') then 'curso' else 'asig' end as state,
      coalesce(t.status, r.status) as raw_status,
      coalesce((select max(h.created_at) from public.trip_status_history h where h.trip_id = t.id), t.created_at,
        case when r.status = 'cancelled' then r.updated_at end, r.scheduled_published_at, r.created_at) as since,
      coalesce(t.final_fare, r.proposed_fare) as total, r.currency, r.payment_method, coalesce(t.payment_status, 'pending') as payment_status,
      r.scheduled_for, r.pickup_address as origin, r.destination_address as destination, r.category, r.parcel_recipient_name, r.parcel_recipient_phone,
      coalesce(t.cancellation_reason, r.cancellation_reason) as reason
    from public.ride_requests r left join public.trips t on t.ride_request_id = r.id
    where r.channel = p_channel and r.zone_id = p_zone and case when p_id is not null then r.id = p_id else
      coalesce(t.cancellation_reason, '') not like 'Liberado por soporte%' and (
        (t.id is null and r.status in ('searching','offers_received') and (r.scheduled_for > now() or r.expires_at > now()))
        or t.status not in ('completed','cancelled')
        or (t.status in ('completed','cancelled') and t.created_at >= p_from and t.created_at < p_to)
        or (t.id is null and r.status = 'cancelled' and r.cancellation_reason like 'Cancelado por soporte%' and r.created_at >= p_from and r.created_at < p_to)) end
  ), orders as (
    select o.*, d.id as d_id, d.status as d_status, d.courier_id, m.name as merchant_name, m.category_key,
      case when o.status = 'cancelled' then 'canc' when o.status = 'delivered' then 'fin'
        when o.status in ('picked_up','delivering') or d.status in ('picked_up','in_transit') then 'curso'
        when o.status = 'driver_assigned' or d.status = 'accepted' then 'asig'
        when o.status = 'searching_driver' or d.status = 'searching' then 'busca'
        when o.status in ('awaiting_merchant','payment_review') then 'nuevo'
        when o.status = 'pending' and (o.payment_method = 'cash' or o.payment_status = 'paid') then 'nuevo'
        when o.status in ('pending','awaiting_payment','awaiting_transfer') then 'pago'
        when o.accepted_at is null and o.payment_method <> 'transfer' then 'nuevo' else 'prep' end as state,
      coalesce(f.status, case when o.status = 'cancelled' and o.payment_status = 'paid' then 'pending' end) as refund
    from public.marketplace_orders o join public.marketplace_merchants m on m.id = o.merchant_id
    left join public.delivery_requests d on d.id = o.delivery_request_id
    left join public.marketplace_order_refunds f on f.order_id = o.id
    where o.channel = p_channel and o.zone_id = p_zone and case when p_id is not null then o.id = p_id else
      o.status not in ('delivered','cancelled') or (o.created_at >= p_from and o.created_at < p_to)
      or (o.status = 'cancelled' and o.created_at > now() - interval '30 days' and coalesce(f.status,
          case when o.payment_status = 'paid' then 'pending' end) in ('pending','failed','processing')) end
  ), parcels as (
    select d.*, case d.status when 'searching' then 'busca' when 'accepted' then 'asig' when 'delivered' then 'fin' when 'cancelled' then 'canc' else 'curso' end as state
    from public.delivery_requests d
    where d.marketplace_order_id is null and d.channel = p_channel and case when p_id is not null then d.id = p_id else
      d.status not in ('delivered','cancelled') or (d.created_at >= p_from and d.created_at < p_to) end
      and public.service_zone_id_for_point(d.pickup_latitude::numeric, d.pickup_longitude::numeric) = p_zone
  ), x as (
    select 'ride' as kind, r.id, r.trip_id, null::uuid as delivery_id, r.service, r.state, r.raw_status, r.created_at, r.since, r.scheduled_for,
      null::text as merchant_name, null::uuid as merchant_id, r.origin, r.destination, r.customer_id, r.driver_id, r.total, r.currency, r.payment_method, r.payment_status,
      null::numeric as delivery_fee, null::numeric as driver_payout, null::numeric as cash_to_merchant, null::text as refund,
      r.category as detail, r.parcel_recipient_name as recipient, r.parcel_recipient_phone as recipient_phone, r.reason, null::text as cancelled_by,
      case when r.raw_status = 'emergency' then 'Emergencia SOS'
        when r.state = 'busca' and r.since < now() - interval '5 minutes' then 'Sin conductor hace ' || floor(extract(epoch from now() - r.since) / 60)::int || ' min' end as alert
    from rides r
    union all
    select 'order', o.id, null, o.d_id, case when o.category_key = 'markets' then 'super' else 'rest' end, o.state, o.status, o.created_at, o.updated_at, null,
      o.merchant_name, o.merchant_id, coalesce(o.pickup_address, o.merchant_name), o.dropoff_address, o.customer_id, coalesce(o.courier_id, o.assigned_driver_id), o.total_amount, o.currency_code, o.payment_method, o.payment_status,
      o.customer_delivery_fee, o.driver_payout + o.tip_amount, case when o.collector = 'driver' then greatest(o.total_amount - o.driver_payout - o.tip_amount, 0) end, o.refund,
      null, null, null, o.cancel_reason, o.cancelled_by,
      case when o.refund = 'pending' then 'Reembolso por decidir' when o.refund = 'failed' then 'Reembolso con problema'
        when o.status = 'payment_review' then 'Comprobante por aprobar'
        when o.state = 'nuevo' and o.updated_at < now() - interval '5 minutes' then 'El local no responde hace ' || floor(extract(epoch from now() - o.updated_at) / 60)::int || ' min'
        when o.state = 'busca' and o.updated_at < now() - interval '5 minutes' then 'Sin repartidor hace ' || floor(extract(epoch from now() - o.updated_at) / 60)::int || ' min' end
    from orders o
    union all
    select 'delivery', p.id, null, p.id, 'envio', p.state, p.status, p.created_at, p.updated_at, null, null, null, p.pickup_address, p.dropoff_address,
      p.customer_id, p.courier_id, coalesce(p.customer_charge_amount, p.proposed_fare), p.currency, p.payment_method, 'pending', null, null, null, null,
      p.package_type, p.recipient_name, p.recipient_phone, null, null,
      case when p.state = 'busca' and p.created_at < now() - interval '5 minutes' then 'Sin repartidor hace ' || floor(extract(epoch from now() - p.created_at) / 60)::int || ' min' end
    from parcels p)
  select to_jsonb(x) || jsonb_build_object('ref', upper(left(x.id::text, 6)), 'customer_name', cu.full_name, 'customer_phone', cu.phone,
      'driver_name', du.full_name, 'driver_phone', du.phone)
  from x left join public.users cu on cu.id = x.customer_id left join public.users du on du.id = x.driver_id
  where (x.kind = 'ride' and (public.admin_can('trips.view', p_zone) or public.admin_zone_role_now() = 'zone_monitor'))
     or (x.kind <> 'ride' and (public.admin_can('delivery.view', p_zone) or public.admin_can('delivery_orders.view', p_zone) or public.admin_zone_role_now() = 'zone_monitor'))
  order by x.created_at desc;
$function$;

CREATE OR REPLACE FUNCTION public.admin_trip_action_v1(p_trip_id uuid, p_action text, p_channel text DEFAULT 'production'::text, p_driver_id uuid DEFAULT NULL::uuid, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_admin uuid := auth.uid();
  v_channel text := public.normalize_runtime_channel(p_channel);
  v_reason text := nullif(trim(coalesce(p_reason, '')), '');
  v_trip public.trips%rowtype;
  v_ride public.ride_requests%rowtype;
  v_new_ride_id uuid;
  v_new_driver public.driver_profiles%rowtype;
  v_direct boolean;
  v_from text;
begin
  if v_admin is null or not (public.admin_can('trips.' || p_action, public.admin_zone_of_trip(p_trip_id))) then raise exception 'No autorizado'; end if;
  perform public.admin_assert_environment(v_channel);
  if p_action not in ('reassign', 'release', 'cancel', 'start', 'complete') then raise exception 'Acción inválida'; end if;
  if v_reason is null or char_length(v_reason) < 5 then raise exception 'Escribe el motivo de la acción (mínimo 5 caracteres)'; end if;
  select * into v_trip from public.trips where id = p_trip_id for update;
  if not found then raise exception 'Viaje no encontrado'; end if;
  if v_trip.channel is distinct from v_channel then raise exception 'El viaje pertenece a otro entorno'; end if;
  if v_trip.status = 'emergency' then raise exception 'El viaje está en emergencia. Resuélvela primero desde el flujo de SOS'; end if;
  if v_trip.status in ('completed', 'cancelled') then raise exception 'El viaje ya finalizó'; end if;
  select * into v_ride from public.ride_requests where id = v_trip.ride_request_id for update;
  v_from := v_trip.status;
  if p_action = 'reassign' then
    if v_trip.status not in ('driver_assigned', 'driver_arriving', 'driver_waiting') then raise exception 'Solo se puede reasignar antes de que empiece el viaje'; end if;
    if p_driver_id is null or p_driver_id = v_trip.driver_id then raise exception 'Elige otro conductor'; end if;
    select * into v_new_driver from public.driver_profiles where id = p_driver_id;
    if not found or v_new_driver.approval_status <> 'approved' or v_new_driver.online_status <> 'online' or not exists (select 1 from public.users u where u.id = p_driver_id and u.account_status = 'active') then raise exception 'Conductor no disponible (debe estar aprobado y en línea)'; end if;
    if v_new_driver.zone_id is distinct from v_ride.zone_id then raise exception 'El conductor no está en la zona del viaje'; end if;
    if exists (select 1 from public.trips t where t.driver_id = p_driver_id and t.status not in ('completed', 'cancelled')) or exists (select 1 from public.delivery_requests d where d.courier_id = p_driver_id and d.status not in ('delivered', 'cancelled')) then raise exception 'El conductor ya tiene un servicio activo'; end if;
    if not public.same_operational_scope(v_trip.passenger_id, p_driver_id) then raise exception 'No se puede asignar un viaje entre producción y auditoría'; end if;
    update public.trips set driver_id = p_driver_id, status = 'driver_assigned' where id = p_trip_id;
    update public.driver_profiles set online_status = 'online', updated_at = now() where id = v_trip.driver_id and approval_status = 'approved';
    update public.driver_profiles set online_status = 'busy', updated_at = now() where id = p_driver_id;
    insert into public.trip_status_history (trip_id, status, changed_by) values (p_trip_id, 'driver_assigned', v_admin);
    insert into public.notifications (user_id, title, body, type) values (v_trip.driver_id, 'Viaje reasignado', 'Soporte asignó este viaje a otro conductor.', 'trip_status'), (p_driver_id, 'Viaje asignado', 'Soporte te asignó un viaje.', 'ride_assigned'), (v_trip.passenger_id, 'Cambio de conductor', 'Tu viaje fue asignado a otro conductor.', 'trip_status');
  elsif p_action = 'release' then
    if v_trip.status not in ('driver_assigned', 'driver_arriving', 'driver_waiting') then raise exception 'Solo se puede liberar antes de que empiece el viaje'; end if;
    update public.trips set status = 'cancelled', cancellation_reason = 'Liberado por soporte: ' || v_reason where id = p_trip_id;
    insert into public.trip_status_history (trip_id, status, changed_by) values (p_trip_id, 'cancelled', v_admin);
    update public.driver_profiles set online_status = 'online', updated_at = now() where id = v_trip.driver_id and approval_status = 'approved';
    update public.ride_requests set status = 'cancelled', cancellation_reason = 'Liberado por soporte', updated_at = now() where id = v_ride.id;
    insert into public.ride_requests select (jsonb_populate_record(null::public.ride_requests, to_jsonb(v_ride) || jsonb_build_object('id', gen_random_uuid(), 'status', 'searching', 'cancellation_reason', null, 'created_at', now(), 'updated_at', now(), 'expires_at', now() + interval '3 minutes'))).* returning id into v_new_ride_id;
    update public.driver_offers set status = 'expired' where ride_request_id = v_ride.id and status in ('selected', 'declined');
    insert into public.notifications (user_id, title, body, type) values (v_trip.driver_id, 'Viaje liberado', 'Soporte liberó este viaje.', 'trip_status'), (v_trip.passenger_id, 'Viaje cancelado', 'Tu viaje fue cancelado por soporte. Puedes pedir uno nuevo.', 'trip_cancelled');
  elsif p_action = 'cancel' then
    if v_trip.status not in ('driver_assigned', 'driver_arriving', 'driver_waiting') then raise exception 'Solo se puede cancelar antes de que empiece el viaje'; end if;
    update public.trips set status = 'cancelled', cancellation_reason = 'Cancelado por soporte: ' || v_reason where id = p_trip_id;
    insert into public.trip_status_history (trip_id, status, changed_by) values (p_trip_id, 'cancelled', v_admin);
    update public.ride_requests set status = 'cancelled', cancellation_reason = 'Cancelado por soporte', updated_at = now() where id = v_ride.id;
    update public.driver_profiles set online_status = 'online', updated_at = now() where id = v_trip.driver_id and approval_status = 'approved';
    insert into public.notifications (user_id, title, body, type) values (v_trip.driver_id, 'Viaje cancelado', 'Soporte canceló este viaje.', 'trip_cancelled'), (v_trip.passenger_id, 'Viaje cancelado', 'Tu viaje fue cancelado por soporte.', 'trip_cancelled');
  elsif p_action = 'start' then
    if v_trip.status not in ('driver_assigned', 'driver_arriving', 'driver_waiting') then raise exception 'El viaje no puede iniciarse desde este estado'; end if;
    update public.trips set status = 'in_progress' where id = p_trip_id;
    insert into public.trip_status_history (trip_id, status, changed_by) values (p_trip_id, 'in_progress', v_admin);
    insert into public.notifications (user_id, title, body, type) values (v_trip.passenger_id, 'Viaje en curso', 'Tu viaje ya está en curso.', 'trip_status'), (v_trip.driver_id, 'Viaje iniciado', 'Un administrador inició el viaje. Continúa hacia el destino.', 'trip_status');
  elsif p_action = 'complete' then
    if v_trip.status <> 'in_progress' then raise exception 'Solo se puede completar un viaje en curso'; end if;
    v_direct := v_ride.payment_method in ('cash', 'driver_qr');
    update public.trips set status = 'completed', completed_at = now(), payment_status = case when v_direct then 'paid' else payment_status end where id = p_trip_id;
    insert into public.trip_status_history (trip_id, status, changed_by) values (p_trip_id, 'completed', v_admin);
    insert into public.payment_transactions (payer_id, payee_id, trip_id, method, amount, currency, status, paid_at) values (v_trip.passenger_id, v_trip.driver_id, p_trip_id, v_ride.payment_method, coalesce(v_trip.final_fare, v_ride.proposed_fare, 0), coalesce(v_ride.currency, 'BOB'), case when v_direct then 'paid' else 'pending' end, case when v_direct then now() else null end) on conflict (trip_id) where trip_id is not null do nothing;
    update public.driver_profiles set completed_trips = completed_trips + 1, online_status = case when public.driver_has_active_trip(v_trip.driver_id) then 'busy' else 'online' end, updated_at = now() where id = v_trip.driver_id;
    insert into public.notifications (user_id, title, body, type) values (v_trip.passenger_id, 'Llegaste a destino', 'Tu viaje finalizó. Ya puedes calificar al conductor.', 'trip_status'), (v_trip.driver_id, 'Viaje completado', 'El viaje quedó registrado en tus ganancias.', 'trip_completed');
  end if;
  update public.ride_requests set updated_at = now() where id = v_trip.ride_request_id;
  perform public.admin_log_action('trip_support_' || p_action, 'trips', p_trip_id::text, jsonb_strip_nulls(jsonb_build_object('reason', v_reason, 'from_status', v_from, 'previous_driver_id', v_trip.driver_id, 'new_driver_id', p_driver_id, 'new_ride_request_id', v_new_ride_id, 'payment_method', v_ride.payment_method)));
  return jsonb_build_object('ok', true, 'trip_id', p_trip_id, 'action', p_action, 'from_status', v_from, 'new_ride_request_id', v_new_ride_id);
end;
$function$;

CREATE OR REPLACE FUNCTION public.admin_service_action_v1(p_channel text, p_id uuid, p_action text, p_driver_id uuid DEFAULT NULL::uuid, p_reason text DEFAULT NULL::text, p_exclude boolean DEFAULT false, p_refund text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
      if v_old is not null then update public.driver_profiles set online_status = 'online', updated_at = now() where id = v_old and public.service_driver_free_v1(id) and approval_status = 'approved'; end if;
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
      update public.ride_requests set status = 'offers_received' where id = q.id;
      begin
      insert into public.ride_requests select (jsonb_populate_record(null::public.ride_requests, to_jsonb(q) || jsonb_build_object('id', gen_random_uuid(), 'status', 'cancelled',
        'payment_method', case when q.payment_method = 'wallet' then 'cash' else q.payment_method end, 'cancellation_reason', 'Liberado por soporte', 'scheduled_for', null, 'dispatch_style', 'bidding', 'extra_trip', false, 'wallet_apply_requested', false, 'wallet_apply_amount', 0,
        'benefit_coupon_code', null, 'benefit_coupon_program_id', null, 'benefit_user_coupon_id', null, 'benefit_discount_amount', 0, 'benefit_coupon_auto', false,
        'whatsapp_preview_confirmed_fare', null, 'queued_driver_id', null, 'queued_trip_id', null, 'reserved_driver_id', null))).* returning id into v_clone;
      exception when others then raise exception 'Este viaje no se puede liberar ahora. Usa «Reasignar». (%)', sqlerrm; end;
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
    update public.driver_profiles set online_status = 'online', updated_at = now() where id = v_old and public.service_driver_free_v1(id) and approval_status = 'approved';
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
          update public.driver_profiles set online_status = 'online', updated_at = now() where id = v_old and public.service_driver_free_v1(id) and approval_status = 'approved';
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
        update public.driver_profiles set online_status = 'online', updated_at = now() where id = d.courier_id and public.service_driver_free_v1(id) and approval_status = 'approved';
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
      update public.driver_profiles set online_status = 'online', updated_at = now() where id = d.courier_id and public.service_driver_free_v1(id);
      insert into public.notifications(user_id, title, body, type) values (d.courier_id, 'Delivery completado', 'La entrega quedó finalizada y registrada en tus ganancias.', 'delivery_completed');
      if l.kind = 'delivery' then insert into public.notifications(user_id, title, body, type) values (d.customer_id, 'Envío entregado', 'Tu envío fue entregado.', 'delivery_status'); end if;
    end if;
  end if;

  perform public.admin_log_action('service_' || p_action, 'service', l.id::text, jsonb_strip_nulls(jsonb_build_object('text', v_text, 'reason', nullif(v_reason, ''), 'kind', l.kind, 'from_state', v_state,
    'previous_driver_id', v_old, 'new_driver_id', p_driver_id, 'refund', v_refund, 'merchant_returns_cash', v_cash)));
  return jsonb_build_object('ok', true, 'refund', v_refund);
end $function$;

CREATE OR REPLACE FUNCTION public.admin_dispatch_unserved_v1(p_channel text, p_zone_id uuid, p_from timestamp with time zone DEFAULT NULL::timestamp with time zone, p_to timestamp with time zone DEFAULT NULL::timestamp with time zone, p_limit integer DEFAULT 100)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_zone uuid; v_channel text := public.normalize_runtime_channel(p_channel);
begin
  v_zone := public.admin_dispatch_scope(p_channel, p_zone_id);
  if v_zone is null then return jsonb_build_object('total', 0, 'rows', '[]'::jsonb); end if;
  return (
    with reqs as (
      select r.* from public.ride_requests r
       where r.channel = v_channel and r.zone_id = v_zone
         and r.created_at >= coalesce(p_from, now() - interval '7 days')
         and r.created_at < coalesce(p_to, now() + interval '1 day')
         and r.scheduled_for is null
         and not exists (select 1 from public.trips t where t.ride_request_id = r.id)
    ), rows as (
      select r.id, r.created_at, r.category, r.status, r.cancellation_reason, r.pickup_address, r.proposed_fare,
             r.currency, r.route_distance_km, r.dispatch_round, r.dispatch_exhausted_at, r.passenger_id,
             (select u.full_name from public.users u where u.id = r.passenger_id) passenger_name,
             s.notified, s.viewed, s.responded, s.ignored, s.unopened, s.min_km
        from reqs r
        cross join lateral (
          select count(*) filter (where d.notified_at is not null or d.attempt_status is not null)::int notified,
                 count(*) filter (where d.viewed_at is not null)::int viewed,
                 count(*) filter (where d.outcome in ('acepto','oferto','rechazo'))::int responded,
                 count(*) filter (where d.outcome = 'vio_y_no_respondio')::int ignored,
                 count(*) filter (where d.outcome = 'no_la_abrio')::int unopened,
                 min(d.attempt_distance_km) min_km
            from public.dispatch_request_driver_rows(r.id) d) s
    )
    select jsonb_build_object(
      'total', (select count(*) from rows),
      'without_notified', (select count(*) from rows where notified = 0),
      'rows', coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (select * from rows order by created_at desc limit greatest(1, least(coalesce(p_limit, 100), 300))) x), '[]'::jsonb)));
end $function$;

CREATE OR REPLACE FUNCTION public.admin_dispatch_request_drivers_v1(p_channel text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare r public.ride_requests%rowtype; v_zone uuid;
begin
  v_zone := public.admin_dispatch_scope(p_channel, null);
  select * into r from public.ride_requests where id = p_request_id;
  if r.id is null or r.channel <> public.normalize_runtime_channel(p_channel) then raise exception 'Solicitud no encontrada'; end if;
  if v_zone is not null and public.admin_zone_role_now() = 'operator' and r.zone_id is distinct from v_zone then
    raise exception 'Solicitud fuera de tu zona';
  end if;
  return jsonb_build_object(
    'request', jsonb_build_object('id', r.id, 'created_at', r.created_at, 'category', r.category, 'status', r.status,
      'pickup_address', r.pickup_address, 'proposed_fare', r.proposed_fare, 'currency', r.currency,
      'cancellation_reason', r.cancellation_reason, 'route_distance_km', r.route_distance_km),
    'drivers', coalesce((
      select jsonb_agg(jsonb_build_object(
        'driver_id', d.driver_id, 'name', u.full_name, 'phone', u.phone,
        'notified_at', d.notified_at, 'delivered', d.delivered, 'viewed_at', d.viewed_at,
        'attempt_status', d.attempt_status, 'round', d.attempt_round, 'distance_km', d.attempt_distance_km,
        'responded_at', d.responded_at, 'offer_status', d.offer_status, 'offer_fare', d.offer_fare, 'outcome', d.outcome)
        order by d.attempt_distance_km nulls last, d.viewed_at nulls last)
      from public.dispatch_request_driver_rows(r.id) d join public.users u on u.id = d.driver_id), '[]'::jsonb));
end $function$;

CREATE OR REPLACE FUNCTION public.admin_dashboard_state_v2(p_channel text DEFAULT 'production'::text, p_zone_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_channel text:=public.normalize_runtime_channel(p_channel);
  v_zone uuid:=public.admin_effective_zone_id(p_zone_id);
  v_now timestamptz:=now();
  v_today timestamptz:=public.zone_period_start_v1(v_zone,'day');
  v_drivers jsonb;
  v_trips jsonb;
  v_deliveries jsonb;
  v_emergencies jsonb;
  v_activity jsonb;
  v_metrics jsonb;
begin
  perform public.admin_operator_assert_module('dashboard');
  -- Control 2026-10-15: el entorno debe estar permitido a esta cuenta
  perform public.admin_assert_environment(public.normalize_runtime_channel(p_channel));
  select coalesce(jsonb_agg(x order by x->>'name'),'[]'::jsonb)
    into v_drivers
  from jsonb_array_elements(
    public.admin_driver_list_v3(v_channel,v_zone)
  ) x;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id',t.id,'channel',t.channel,'zone_id',rr.zone_id,
        'zone_key',z.zone_key,'zone_name',z.name,
        'country',z.country,'country_code',z.country_code,
        'status',t.status,'final_fare',t.final_fare,
        'payment_status',t.payment_status,'created_at',t.created_at,
        'passenger_id',t.passenger_id,'driver_id',t.driver_id,
        'passenger_name',pu.full_name,'driver_name',du.full_name,
        'pickup_address',rr.pickup_address,
        'pickup_latitude',rr.pickup_latitude,
        'pickup_longitude',rr.pickup_longitude,
        'destination_address',rr.destination_address,
        'destination_latitude',rr.destination_latitude,
        'destination_longitude',rr.destination_longitude,
        'category',rr.category
      )
      order by t.created_at desc
    ),
    '[]'::jsonb
  )
  into v_trips
  from public.trips t
  join public.ride_requests rr on rr.id=t.ride_request_id
  left join public.service_zones z on z.id=rr.zone_id
  left join public.users pu on pu.id=t.passenger_id
  left join public.users du on du.id=t.driver_id
  where t.channel=v_channel
    and rr.channel=v_channel
    and rr.zone_id=v_zone
    and t.status not in ('completed','cancelled');

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id',d.id,'channel',d.channel,'zone_id',z.id,
        'zone_key',z.zone_key,'zone_name',z.name,
        'country',z.country,'country_code',z.country_code,
        'status',d.status,'proposed_fare',d.proposed_fare,
        'payment_method',d.payment_method,'created_at',d.created_at,
        'customer_id',d.customer_id,'courier_id',d.courier_id,
        'customer_name',cu.full_name,'courier_name',du.full_name,
        'pickup_address',d.pickup_address,
        'pickup_latitude',d.pickup_latitude,
        'pickup_longitude',d.pickup_longitude,
        'dropoff_address',d.dropoff_address,
        'dropoff_latitude',d.dropoff_latitude,
        'dropoff_longitude',d.dropoff_longitude,
        'package_type',d.package_type
      )
      order by d.created_at desc
    ),
    '[]'::jsonb
  )
  into v_deliveries
  from public.delivery_requests d
  left join public.users cu on cu.id=d.customer_id
  left join public.users du on du.id=d.courier_id
  left join lateral (
    select public.service_zone_id_for_point(
      d.pickup_latitude::numeric,
      d.pickup_longitude::numeric
    ) as zone_id
  ) dz on true
  left join public.service_zones z on z.id=dz.zone_id
  where d.channel=v_channel
    and z.id=v_zone
    and d.status not in ('delivered','cancelled');

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id',e.id,'channel',coalesce(et.channel,ed.channel,v_channel),
        'zone_id',ez.id,'zone_key',ez.zone_key,'zone_name',ez.name,
        'country',ez.country,'country_code',ez.country_code,
        'user_id',e.user_id,'user_name',u.full_name,
        'trip_id',e.trip_id,'delivery_id',e.delivery_id,
        'latitude',e.latitude,'longitude',e.longitude,
        'status',e.status,'created_at',e.created_at
      )
      order by e.created_at desc
    ),
    '[]'::jsonb
  )
  into v_emergencies
  from public.emergency_events e
  left join public.users u on u.id=e.user_id
  left join public.trips et on et.id=e.trip_id
  left join public.ride_requests er on er.id=et.ride_request_id
  left join public.delivery_requests ed on ed.id=e.delivery_id
  left join lateral (
    select public.service_zone_id_for_point(
      ed.pickup_latitude::numeric,
      ed.pickup_longitude::numeric
    ) as zone_id
  ) edz on true
  left join public.service_zones ez
    on ez.id=coalesce(er.zone_id,edz.zone_id,u.last_zone_id)
  where ez.id=v_zone
    and coalesce(et.channel,ed.channel,v_channel)=v_channel
    and e.status not in ('resolved','closed');

  select coalesce(
    jsonb_agg(item order by ts desc),
    '[]'::jsonb
  )
  into v_activity
  from (
    select
      t.created_at as ts,
      jsonb_build_object(
        'kind','trip','id',t.id,'channel',t.channel,
        'zone_id',rr.zone_id,'country_code',z.country_code,
        'status',t.status,'title','Viaje',
        'subtitle',coalesce(rr.pickup_address,'Origen')||' → '||
                   coalesce(rr.destination_address,'Destino'),
        'created_at',t.created_at
      ) as item
    from public.trips t
    join public.ride_requests rr on rr.id=t.ride_request_id
    left join public.service_zones z on z.id=rr.zone_id
    where t.channel=v_channel and rr.zone_id=v_zone

    union all

    select
      d.created_at,
      jsonb_build_object(
        'kind','delivery','id',d.id,'channel',d.channel,
        'zone_id',z.id,'country_code',z.country_code,
        'status',d.status,'title','Delivery',
        'subtitle',coalesce(d.pickup_address,'Origen')||' → '||
                   coalesce(d.dropoff_address,'Destino'),
        'created_at',d.created_at
      )
    from public.delivery_requests d
    left join lateral (
      select public.service_zone_id_for_point(
        d.pickup_latitude::numeric,
        d.pickup_longitude::numeric
      ) as zone_id
    ) dz on true
    left join public.service_zones z on z.id=dz.zone_id
    where d.channel=v_channel and z.id=v_zone
    order by 1 desc
    limit 30
  ) x;

  select jsonb_build_object(
    'users_total',(
      select count(*)
      from public.users u
      left join public.driver_profiles dp on dp.id=u.id
      left join public.account_runtime_bindings rb on rb.user_id=u.id
      where coalesce(u.last_zone_id,dp.zone_id)=v_zone
        and public.normalize_runtime_channel(
          coalesce(
            rb.environment,
            case when exists(
              select 1
              from public.audit_test_group_members m
              join public.audit_test_groups g on g.id=m.group_id
              where m.user_id=u.id and m.enabled=true and g.active=true
            ) then 'preview' else 'production' end
          )
        )=v_channel
    ),
    'drivers_total',jsonb_array_length(v_drivers),
    'drivers_online',(
      select count(*)
      from jsonb_array_elements(v_drivers) d
      where d->>'online_status'='online'
    ),
    'drivers_pending',(
      select count(*)
      from jsonb_array_elements(v_drivers) d
      where d->>'approval_status'='pending'
    ),
    'ride_searching',(
      select count(*)
      from public.ride_requests r
      where r.channel=v_channel
        and r.zone_id=v_zone
        and r.status in ('searching','offers_received')
        and r.expires_at>v_now
    ),
    'active_trips',jsonb_array_length(v_trips),
    'trips_today',(
      select count(*)
      from public.trips t
      join public.ride_requests r on r.id=t.ride_request_id
      where t.channel=v_channel and r.zone_id=v_zone
        and t.created_at>=v_today
    ),
    'completed_today',(
      select count(*)
      from public.trips t
      join public.ride_requests r on r.id=t.ride_request_id
      where t.channel=v_channel and r.zone_id=v_zone
        and t.status='completed'
        and coalesce(t.completed_at,t.created_at)>=v_today
    ),
    'cancelled_today',(
      select count(*)
      from public.trips t
      join public.ride_requests r on r.id=t.ride_request_id
      where t.channel=v_channel and r.zone_id=v_zone
        and t.status='cancelled' and t.created_at>=v_today
    ) + (
      select count(*)
      from public.ride_requests r
      where r.channel=v_channel and r.zone_id=v_zone
        and r.status='cancelled' and r.created_at>=v_today
    ),
    'delivery_searching',(
      select count(*)
      from public.delivery_requests d
      left join lateral (
        select public.service_zone_id_for_point(
          d.pickup_latitude::numeric,
          d.pickup_longitude::numeric
        ) as zone_id
      ) dz on true
      where d.channel=v_channel and dz.zone_id=v_zone
        and d.status='searching'
    ),
    'active_deliveries',jsonb_array_length(v_deliveries),
    'deliveries_today',(
      select count(*)
      from public.delivery_requests d
      left join lateral (
        select public.service_zone_id_for_point(
          d.pickup_latitude::numeric,
          d.pickup_longitude::numeric
        ) as zone_id
      ) dz on true
      where d.channel=v_channel and dz.zone_id=v_zone
        and d.created_at>=v_today
    ),
    'completed_deliveries_today',(
      select count(*)
      from public.delivery_requests d
      left join lateral (
        select public.service_zone_id_for_point(
          d.pickup_latitude::numeric,
          d.pickup_longitude::numeric
        ) as zone_id
      ) dz on true
      where d.channel=v_channel and dz.zone_id=v_zone
        and d.status='delivered'
        and coalesce(d.completed_at,d.created_at)>=v_today
    ),
    'open_emergencies',jsonb_array_length(v_emergencies)
  )
  into v_metrics;

  return jsonb_build_object(
    'metrics',v_metrics,
    'drivers',v_drivers,
    'queued_trips',(
      select coalesce(jsonb_agg(jsonb_build_object(
        'id',q.id,'ride_request_id',q.id,'channel',q.channel,'zone_id',q.zone_id,
        'status','queued','created_at',q.queued_at,'queued_at',q.queued_at,
        'passenger_id',q.passenger_id,'passenger_name',pu.full_name,
        'driver_id',q.queued_driver_id,'driver_name',du.full_name,
        'current_trip_id',q.queued_trip_id,
        'current_passenger_name',cpu.full_name,
        'pickup_address',q.pickup_address,'destination_address',q.destination_address,
        'pickup_latitude',q.pickup_latitude,'pickup_longitude',q.pickup_longitude,
        'final_fare',q.proposed_fare,'currency',q.currency,'category',q.category
      ) order by q.queued_at),'[]'::jsonb)
      from public.ride_requests q
      left join public.users pu on pu.id=q.passenger_id
      left join public.users du on du.id=q.queued_driver_id
      left join public.trips ct on ct.id=q.queued_trip_id
      left join public.users cpu on cpu.id=ct.passenger_id
      where q.queued_driver_id is not null
        and q.status in ('searching','offers_received')
        and q.channel=v_channel and q.zone_id=v_zone
    ),
    'active_trips',v_trips,
    'active_deliveries',v_deliveries,
    'emergencies',v_emergencies,
    'activity',v_activity,
    'generated_at',v_now
  );
end;
$function$;
