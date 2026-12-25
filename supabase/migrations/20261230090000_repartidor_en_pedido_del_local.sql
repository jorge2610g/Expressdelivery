-- «Gestionar pedido» del local: quién reparte el pedido y por dónde va (propietario, 2026-12-24).
-- Solo los miembros activos del local. El teléfono, como en `merchant_shipment_detail_v1`:
-- con el pedido activo y las llamadas encendidas. Las coordenadas, solo con el pedido activo y
-- el interruptor `marketplace_courier_live_map_enabled` de la zona del local (no cambia su valor).

create or replace function public.marketplace_order_courier_v1(p_order_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_order public.marketplace_orders%rowtype;
  v_delivery public.delivery_requests%rowtype;
  v_m public.marketplace_merchants%rowtype;
  v_drv public.driver_profiles%rowtype;
  v_local boolean;
  v_active boolean;
  v_live boolean;
  v_driver jsonb;
  v_events jsonb := '[]'::jsonb;
  v_position jsonb;
begin
  if auth.uid() is null then raise exception 'No autorizado'; end if;
  select * into v_order from public.marketplace_orders where id = p_order_id;
  -- Las mismas condiciones que `marketplace_portal_role`.
  v_local := exists (
    select 1 from public.marketplace_merchant_users mu
    join public.account_runtime_bindings b
      on b.user_id = mu.user_id and b.environment = v_order.channel
    join public.marketplace_merchants m on m.id = mu.merchant_id and m.active
    where mu.merchant_id = v_order.merchant_id and mu.user_id = auth.uid() and mu.active);
  if v_order.id is null or not v_local then raise exception 'No autorizado'; end if;

  if v_order.assigned_driver_id is null or v_order.status in ('cancelled', 'rejected') then
    return jsonb_build_object('status', v_order.status, 'driver', null);
  end if;
  v_active := v_order.status in ('driver_assigned', 'picked_up', 'delivering');

  select jsonb_build_object(
      'name', coalesce(nullif(trim(u.full_name), ''), 'Repartidor'),
      'rating', d.rating,
      'vehicle_type', v.vehicle_type,
      'vehicle', nullif(concat_ws(' ', v.color, v.brand, v.model), ''),
      'plate', v.plate,
      'phone', case when v_active and (
           public.feature_switch_enabled_v1('call_normal_enabled', auth.uid())
           or public.feature_switch_enabled_v1('call_whatsapp_enabled', auth.uid()))
         then nullif(trim(u.phone), '') end)
    into v_driver
    from public.users u
    left join public.driver_profiles d on d.id = u.id
    left join lateral (
      select dv.vehicle_type, dv.color, dv.brand, dv.model, dv.plate from public.driver_vehicles dv
       where dv.driver_id = u.id and dv.is_active
       order by dv.created_at desc limit 1) v on true
   where u.id = v_order.assigned_driver_id;

  select * into v_delivery from public.delivery_requests x
   where x.marketplace_order_id = v_order.id
   order by (x.id is not distinct from v_order.delivery_request_id) desc, x.created_at desc
   limit 1;

  -- Los estados que guarda `delivery_status_history`; la llegada al local no se registra.
  -- La última asignación vale: un repartidor liberado deja la suya atrás.
  select coalesce(jsonb_agg(jsonb_build_object('key', e.key, 'at', e.at) order by e.n), '[]'::jsonb)
    into v_events
    from (values
      (1, 'assigned', (select max(h.created_at) from public.delivery_status_history h
          where h.delivery_id = v_delivery.id and h.status = 'accepted')),
      (2, 'picked_up', case when v_order.status in ('picked_up', 'delivering', 'delivered') then
         (select max(h.created_at) from public.delivery_status_history h
           where h.delivery_id = v_delivery.id and h.status = 'picked_up') end),
      (3, 'delivered', case when v_order.status = 'delivered' then coalesce(
         (select max(h.created_at) from public.delivery_status_history h
           where h.delivery_id = v_delivery.id and h.status = 'delivered'),
         v_order.completed_at) end)
    ) e(n, key, at)
   where e.at is not null;

  v_live := public.marketplace_courier_live_enabled_v1(v_order.merchant_id, v_order.channel);
  if v_live and v_active then
    select * into v_m from public.marketplace_merchants where id = v_order.merchant_id;
    select * into v_drv from public.driver_profiles where id = v_order.assigned_driver_id;
    v_position := jsonb_build_object(
      'driver_latitude', v_drv.latitude, 'driver_longitude', v_drv.longitude,
      'driver_heading', v_drv.heading_degrees, 'driver_updated_at', v_drv.location_updated_at,
      'store_latitude', coalesce(v_m.latitude, v_delivery.pickup_latitude),
      'store_longitude', coalesce(v_m.longitude, v_delivery.pickup_longitude),
      'destination_latitude', v_delivery.dropoff_latitude,
      'destination_longitude', v_delivery.dropoff_longitude);
  end if;

  return jsonb_build_object(
    'status', v_order.status, 'driver', v_driver, 'events', v_events,
    'live_enabled', v_live, 'live', v_position);
end $$;
revoke all on function public.marketplace_order_courier_v1(uuid) from public, anon;
grant execute on function public.marketplace_order_courier_v1(uuid) to authenticated;
