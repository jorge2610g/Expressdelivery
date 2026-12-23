-- El panel ve el PIN del cliente en la ficha, por si se queda sin internet.
-- Lo ve quien ya puede iniciar el viaje o completar la entrega sin PIN. Viaje: el PIN de
-- abordaje, hasta que empieza. Restaurante y Súper: el código de entrega; si el cliente
-- todavía no abrió su pedido, se crea aquí y su app muestra este mismo.
-- No toca updated_at: de ahí salen los avisos «Sin repartidor hace…».
create or replace function public.admin_service_pin_v1(p_channel text, p_id uuid) returns jsonb
language plpgsql volatile security definer set search_path to 'public' as $$
declare
  v_channel text := public.admin_assert_environment(p_channel);
  l record;
  v_order public.marketplace_orders%rowtype;
  v_code text;
begin
  select * into l from public.admin_service_locate_v1(p_id);
  if l.channel is distinct from v_channel then raise exception 'Pertenece a otro entorno'; end if;
  perform public.admin_effective_zone_id(l.zone);

  if l.kind = 'ride' then
    if not public.admin_can('trips.start', l.zone) then return null; end if;
    select nullif(trim(t.boarding_pin), '') into v_code
    from public.ride_requests r join public.trips t on t.ride_request_id = r.id
    where r.id = l.id and r.service_mode is distinct from 'parcel' and not coalesce(r.merchant_courier, false)
      and t.status in ('driver_assigned', 'driver_arriving', 'driver_waiting')
    order by t.created_at desc limit 1;
    return case when v_code is not null then jsonb_build_object('kind', 'boarding', 'code', v_code) end;
  end if;

  if l.kind <> 'order' or not public.admin_can('delivery.complete', l.zone) then return null; end if;
  select * into v_order from public.marketplace_orders where id = l.id for update;
  if v_order.status in ('delivered', 'cancelled', 'rejected', 'expired') or v_order.delivery_verified_at is not null
    or not exists (select 1 from public.delivery_requests d where d.id = v_order.delivery_request_id
                    and d.courier_id is not null and d.status in ('accepted', 'picked_up', 'in_transit')) then
    return null;
  end if;

  select c.code into v_code from public.marketplace_order_delivery_codes c where c.order_id = l.id;
  if v_code is null or v_order.delivery_code_hash is distinct from encode(extensions.digest(v_code, 'sha256'), 'hex') then
    v_code := lpad(((('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint & 4294967295) % 1000000)::text, 6, '0');
    update public.marketplace_orders set delivery_code_hash = encode(extensions.digest(v_code, 'sha256'), 'hex') where id = l.id;
    insert into public.marketplace_order_delivery_codes(order_id, code) values (l.id, v_code)
    on conflict (order_id) do update set code = excluded.code, wrong_attempts = 0, last_wrong_at = null, created_at = now();
  end if;
  return jsonb_build_object('kind', 'delivery', 'code', v_code);
end $$;
revoke all on function public.admin_service_pin_v1(text, uuid) from public, anon;
grant execute on function public.admin_service_pin_v1(text, uuid) to authenticated;
