-- Panel «Pedidos y viajes»: viajes, envíos, restaurante y súper en una sola lista, con las mismas acciones.
-- Reglas del propietario (23 dic 2026): se puede reasignar después del retiro; si se cancela en efectivo y el
-- repartidor ya pagó, devuelve el local; reembolsa solo el superadministrador; liberar no cancela el servicio.

create table if not exists public.marketplace_order_refunds (
  order_id uuid primary key references public.marketplace_orders(id) on delete cascade,
  -- pending: falta decidir · none: sin reembolso · manual: se devuelve a mano · processing/failed/refunded: Mercado Pago
  status text not null check (status in ('pending','none','manual','processing','failed','refunded')),
  amount numeric(12,2) not null check (amount >= 0),
  decided_by uuid references public.users(id),
  decided_at timestamptz,
  provider_refund_id text,
  error text,
  attempts integer not null default 0,
  updated_at timestamptz not null default now());
alter table public.marketplace_order_refunds enable row level security;
revoke all on public.marketplace_order_refunds from anon, authenticated;

-- Conductores a los que no se les vuelve a ofrecer un servicio del que soporte los liberó.
create table if not exists public.service_driver_exclusions (
  service_id uuid not null,
  driver_id uuid not null references public.users(id) on delete cascade,
  created_by uuid,
  created_at timestamptz not null default now(),
  primary key (service_id, driver_id));
alter table public.service_driver_exclusions enable row level security;
revoke all on public.service_driver_exclusions from anon, authenticated;

insert into public.admin_permission_catalog(key, module_key, group_label, label, sensitive, sort_order)
select v.* from (values
  ('delivery.assign','delivery','Delivery','Asignar repartidor a mano',false,811),
  ('delivery.reassign','delivery','Delivery','Reasignar repartidor',false,812),
  ('delivery.release','delivery','Delivery','Liberar pedido o envío',false,813),
  ('delivery.cancel','delivery','Delivery','Cancelar pedidos y envíos',false,814),
  ('delivery.start','delivery','Delivery','Marcar retirado',false,815),
  ('delivery.complete','delivery','Delivery','Marcar entregado',false,816)) v
where not exists (select 1 from public.admin_permission_catalog c where c.key = v.column1);

create or replace function public.marketplace_refund_text_v1(p_order_id uuid) returns text
language sql stable security definer set search_path to 'public' as $$
  select coalesce((select case r.status when 'processing' then ' Te devolveremos lo que pagaste.'
      when 'refunded' then ' Te devolvimos lo que pagaste.'
      when 'manual' then ' Te devolverán lo que pagaste.'
      when 'none' then ' No corresponde reembolso. Puedes escribir al local o a Soporte.'
      else '' end from public.marketplace_order_refunds r where r.order_id = p_order_id), '');
$$;
revoke all on function public.marketplace_refund_text_v1(uuid) from public, anon;
grant execute on function public.marketplace_refund_text_v1(uuid) to authenticated, service_role;

-- Las dos búsquedas de conductor respetan la exclusión. Se parte de la función vigente y se añade una condición.
do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.ride_dispatch_candidates(public.ride_requests,numeric,numeric)'::regprocedure);
  if position('service_driver_exclusions' in d) = 0 then
    n := replace(d, 'and dp.id <> p_request.passenger_id', 'and dp.id <> p_request.passenger_id
    and not exists (select 1 from public.service_driver_exclusions sx where sx.service_id = p_request.id and sx.driver_id = dp.id)');
    if n = d then raise exception 'ride_dispatch_candidates cambió'; end if;
    execute n;
  end if;
  d := pg_get_functiondef('public.delivery_fixed_dispatch_candidates_v1(public.delivery_requests,numeric)'::regprocedure);
  if position('service_driver_exclusions' in d) = 0 then
    n := replace(d, 'and dp.id <> p_delivery.customer_id', 'and dp.id <> p_delivery.customer_id
    and not exists (select 1 from public.service_driver_exclusions sx where sx.service_id = p_delivery.id and sx.driver_id = dp.id)');
    if n = d then raise exception 'delivery_fixed_dispatch_candidates_v1 cambió'; end if;
    execute n;
  end if;
  d := pg_get_functiondef('public.marketplace_order_status_notification()'::regprocedure);
  if position('Express canceló tu pedido' in d) = 0 then
    n := replace(d, 'else ''El pedido fue cancelado.'' end', 'when new.cancelled_by = ''admin''
      then ''Express canceló tu pedido. Motivo: '' || coalesce(new.cancel_reason, ''sin motivo'') || ''.'' || public.marketplace_refund_text_v1(new.id)
      else ''El pedido fue cancelado.'' end');
    if n = d then raise exception 'marketplace_order_status_notification cambió'; end if;
    execute n;
  end if;
end $$;

-- Quien soporte liberó no puede volver a ofertar ni tomar ese mismo servicio por su cuenta.
create or replace function public.service_driver_exclusion_guard_v1() returns trigger
language plpgsql security definer set search_path to 'public' as $$
declare v_service uuid; v_driver uuid;
begin
  if tg_table_name = 'driver_offers' then v_service := new.ride_request_id; v_driver := new.driver_id;
  elsif tg_table_name = 'delivery_driver_offers' then v_service := new.delivery_id; v_driver := new.driver_id;
  else v_service := new.id; v_driver := new.courier_id; end if;
  if v_driver is not null and auth.uid() = v_driver and exists (
    select 1 from public.service_driver_exclusions x where x.service_id = v_service and x.driver_id = v_driver) then
    raise exception 'Soporte asignará este servicio a otra persona';
  end if;
  return new;
end $$;
revoke all on function public.service_driver_exclusion_guard_v1() from public, anon, authenticated;
drop trigger if exists service_exclusion_guard on public.driver_offers;
create trigger service_exclusion_guard before insert on public.driver_offers
  for each row execute function public.service_driver_exclusion_guard_v1();
drop trigger if exists service_exclusion_guard on public.delivery_driver_offers;
create trigger service_exclusion_guard before insert on public.delivery_driver_offers
  for each row execute function public.service_driver_exclusion_guard_v1();
drop trigger if exists service_exclusion_guard on public.delivery_requests;
create trigger service_exclusion_guard before update of courier_id on public.delivery_requests
  for each row when (new.courier_id is distinct from old.courier_id) execute function public.service_driver_exclusion_guard_v1();

-- Fila común. kind: ride (viaje o envío), order (restaurante o súper), delivery (envío anterior).
create or replace function public.admin_service_rows_v1(p_channel text, p_zone uuid, p_from timestamptz, p_to timestamptz, p_id uuid default null)
returns table(row_data jsonb) language sql stable security definer set search_path to 'public' as $$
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
$$;
revoke all on function public.admin_service_rows_v1(text,uuid,timestamptz,timestamptz,uuid) from public, anon, authenticated;

-- Acciones posibles para quien pregunta, según el estado y su permiso.
create or replace function public.admin_service_can_v1(r jsonb, p_zone uuid) returns jsonb
language sql stable security definer set search_path to 'public' as $$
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
$$;
revoke all on function public.admin_service_can_v1(jsonb,uuid) from public, anon, authenticated;

create or replace function public.admin_services_list_v1(p_channel text, p_zone_id uuid, p_from timestamptz default null, p_to timestamptz default null)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_channel text := public.admin_assert_environment(p_channel); v_zone uuid := public.admin_effective_zone_id(p_zone_id);
begin
  return (select coalesce(jsonb_agg(q.row_data || jsonb_build_object('can', public.admin_service_can_v1(q.row_data, v_zone))), '[]'::jsonb)
    from (select s.row_data from public.admin_service_rows_v1(v_channel, v_zone, coalesce(p_from, date_trunc('day', now())), coalesce(p_to, now() + interval '1 day')) s limit 600) q);
end $$;

-- Acepta el id del viaje, la solicitud, el pedido o la entrega (los avisos al teléfono traen cualquiera).
create or replace function public.admin_service_locate_v1(p_id uuid, out kind text, out id uuid, out zone uuid, out channel text)
language plpgsql stable security definer set search_path to 'public' as $$
declare v uuid := p_id; v_order uuid;
begin
  select t.ride_request_id into v from public.trips t where t.id = p_id;
  select 'ride', r.id, r.zone_id, r.channel into kind, id, zone, channel from public.ride_requests r where r.id = coalesce(v, p_id);
  if id is not null then return; end if;
  select d.marketplace_order_id into v_order from public.delivery_requests d where d.id = p_id;
  select 'order', o.id, o.zone_id, o.channel into kind, id, zone, channel from public.marketplace_orders o where o.id = coalesce(v_order, p_id);
  if id is not null then return; end if;
  select 'delivery', d.id, public.service_zone_id_for_point(d.pickup_latitude::numeric, d.pickup_longitude::numeric), d.channel
    into kind, id, zone, channel from public.delivery_requests d where d.id = p_id;
  if id is null then raise exception 'No se encontró este pedido o viaje'; end if;
end $$;
revoke all on function public.admin_service_locate_v1(uuid) from public, anon, authenticated;

create or replace function public.admin_service_status_text_v1(p_status text, p_trip boolean) returns text
language sql immutable set search_path to 'public' as $$
  select case p_status when 'driver_assigned' then 'Conductor asignado' when 'driver_arriving' then 'Va al punto de partida' when 'driver_waiting' then 'Llegó al punto de partida'
    when 'passenger_on_way' then 'El pasajero va saliendo' when 'in_progress' then case when p_trip then 'Empezó el recorrido' else 'En camino' end when 'completed' then 'Completado'
    when 'searching' then 'Buscando repartidor' when 'accepted' then 'Repartidor asignado' when 'picked_up' then 'Retiró el pedido' when 'in_transit' then 'En camino al cliente'
    when 'delivered' then 'Entregado' when 'cancelled' then 'Cancelado' when 'emergency' then 'Emergencia SOS' else p_status end;
$$;
revoke all on function public.admin_service_status_text_v1(text,boolean) from public, anon, authenticated;

create or replace function public.admin_service_detail_v1(p_channel text, p_id uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_channel text := public.admin_assert_environment(p_channel); l record; r jsonb; v_points jsonb; v_items jsonb := '[]'; v_log jsonb; v_merchant jsonb;
begin
  select * into l from public.admin_service_locate_v1(p_id);
  if l.channel is distinct from v_channel then raise exception 'Pertenece a otro entorno'; end if;
  perform public.admin_effective_zone_id(l.zone);
  select s.row_data into r from public.admin_service_rows_v1(v_channel, l.zone, now(), now(), l.id) s where s.row_data->>'kind' = l.kind;
  if r is null then raise exception 'No autorizado'; end if;
  if l.kind = 'ride' then
    select jsonb_build_object('pickup_lat', q.pickup_latitude, 'pickup_lng', q.pickup_longitude, 'drop_lat', q.destination_latitude, 'drop_lng', q.destination_longitude) into v_points
    from public.ride_requests q where q.id = l.id;
  elsif l.kind = 'order' then
    select jsonb_build_object('pickup_lat', coalesce(o.pickup_latitude, m.latitude), 'pickup_lng', coalesce(o.pickup_longitude, m.longitude), 'drop_lat', o.dropoff_latitude, 'drop_lng', o.dropoff_longitude),
      jsonb_build_object('name', m.name, 'address', m.address, 'phone', (select u.phone from public.marketplace_merchant_users mu join public.users u on u.id = mu.user_id
         where mu.merchant_id = m.id and mu.active and nullif(trim(u.phone), '') is not null limit 1)) into v_points, v_merchant
    from public.marketplace_orders o join public.marketplace_merchants m on m.id = o.merchant_id where o.id = l.id;
    select coalesce(jsonb_agg(jsonb_build_object('name', i.product_name, 'quantity', i.quantity, 'total', i.line_total, 'note', i.customer_note) order by i.id), '[]') into v_items
    from public.marketplace_order_items i where i.order_id = l.id;
  else
    select jsonb_build_object('pickup_lat', d.pickup_latitude, 'pickup_lng', d.pickup_longitude, 'drop_lat', d.dropoff_latitude, 'drop_lng', d.dropoff_longitude) into v_points
    from public.delivery_requests d where d.id = l.id;
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('at', h.at, 'who', h.who, 'text', h.txt) order by h.at desc), '[]') into v_log from (
    select a.created_at as at, u.full_name as who, a.details->>'text' as txt from public.admin_audit_log a left join public.users u on u.id = a.admin_user_id
     where a.entity_type = 'service' and a.entity_id = l.id::text and a.details ? 'text'
    union all
    select h.created_at, u.full_name, public.admin_service_status_text_v1(h.status, true) from public.trip_status_history h left join public.users u on u.id = h.changed_by
     where h.trip_id = (r->>'trip_id')::uuid and not exists (select 1 from public.admin_audit_log a where a.entity_type = 'service' and a.entity_id = l.id::text and a.created_at = h.created_at)
    union all
    select h.created_at, u.full_name, public.admin_service_status_text_v1(h.status, false) || coalesce(' · ' || h.reason, '') from public.delivery_status_history h left join public.users u on u.id = h.changed_by
     where h.delivery_id = (r->>'delivery_id')::uuid and not exists (select 1 from public.admin_audit_log a where a.entity_type = 'service' and a.entity_id = l.id::text and a.created_at = h.created_at)
    union all
    select (r->>'created_at')::timestamptz, r->>'customer_name', 'Hizo el pedido'
    union all
    select v.at, coalesce(r->>'merchant_name', 'Local'), v.txt from public.marketplace_orders o, lateral (values (o.accepted_at, 'Aceptó el pedido'), (o.preparing_at, 'Empezó a preparar'), (o.transfer_submitted_at, 'El cliente subió el comprobante')) v(at, txt)
     where o.id = l.id and v.at is not null and o.status <> 'cancelled') h;
  return r || jsonb_build_object('can', public.admin_service_can_v1(r, l.zone), 'zone_id', l.zone, 'points', v_points, 'items', v_items, 'log', v_log, 'merchant', v_merchant,
    'receipt_url', (select o.transfer_receipt_url from public.marketplace_orders o where o.id = l.id),
    'driver', (select jsonb_build_object('lat', p.latitude, 'lng', p.longitude, 'rating', p.rating, 'vehicle', p.vehicle_summary, 'at', p.location_updated_at) from public.driver_profiles p where p.id = (r->>'driver_id')::uuid),
    'refund_info', (select jsonb_build_object('status', f.status, 'amount', f.amount, 'error', f.error, 'decided_at', f.decided_at) from public.marketplace_order_refunds f where f.order_id = l.id));
end $$;

create or replace function public.admin_service_drivers_v1(p_channel text, p_id uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_channel text := public.admin_assert_environment(p_channel); l record; v_lat numeric; v_lng numeric; r jsonb; v_key text;
begin
  select * into l from public.admin_service_locate_v1(p_id);
  if l.channel is distinct from v_channel then raise exception 'Pertenece a otro entorno'; end if;
  perform public.admin_effective_zone_id(l.zone);
  select s.row_data into r from public.admin_service_rows_v1(v_channel, l.zone, now(), now(), l.id) s where s.row_data->>'kind' = l.kind;
  if r is null then raise exception 'No autorizado'; end if;
  v_key := case when l.kind = 'order' then 'market' when r->>'service' = 'envio' then 'parcel' end;
  -- Después del retiro manda la posición de quien lleva el pedido.
  if r->>'state' = 'curso' then select p.latitude, p.longitude into v_lat, v_lng from public.driver_profiles p where p.id = (r->>'driver_id')::uuid; end if;
  if v_lat is null then
    if l.kind = 'ride' then select q.pickup_latitude, q.pickup_longitude into v_lat, v_lng from public.ride_requests q where q.id = l.id;
    elsif l.kind = 'order' then select m.latitude, m.longitude into v_lat, v_lng from public.marketplace_orders o join public.marketplace_merchants m on m.id = o.merchant_id where o.id = l.id;
    else select d.pickup_latitude, d.pickup_longitude into v_lat, v_lng from public.delivery_requests d where d.id = l.id; end if;
  end if;
  return (select coalesce(jsonb_agg(to_jsonb(q) order by q.busy, q.distance_km nulls last), '[]') from (
    select p.id, coalesce(nullif(trim(u.full_name), ''), 'Conductor') as name, p.rating, p.vehicle_summary as vehicle,
      round(public.geo_distance_km(v_lat, v_lng, p.latitude::numeric, p.longitude::numeric)::numeric, 1) as distance_km,
      (p.online_status = 'busy' or public.driver_has_active_trip(p.id) or exists (select 1 from public.delivery_requests d where d.courier_id = p.id and d.status not in ('delivered','cancelled'))) as busy
    from public.driver_profiles p join public.users u on u.id = p.id
    where p.zone_id = l.zone and p.approval_status = 'approved' and p.online_status in ('online','busy') and u.account_status = 'active'
      and p.id is distinct from (r->>'driver_id')::uuid and p.id is distinct from (r->>'customer_id')::uuid
      and public.admin_user_runtime_environment(p.id) = v_channel
      and (v_key is null or public.driver_work_permission_allowed(p.id, v_key, v_channel))
      and (l.kind <> 'ride' or public.fixed_dispatch_vehicle_ok(p.id, (select q2.category from public.ride_requests q2 where q2.id = l.id)))
    order by 6, 5 nulls last limit 60) q);
end $$;

do $$
declare f text;
begin
  foreach f in array array['admin_services_list_v1(text,uuid,timestamptz,timestamptz)','admin_service_detail_v1(text,uuid)','admin_service_drivers_v1(text,uuid)'] loop
    execute 'revoke all on function public.' || f || ' from public, anon';
    execute 'grant execute on function public.' || f || ' to authenticated';
  end loop;
end $$;
