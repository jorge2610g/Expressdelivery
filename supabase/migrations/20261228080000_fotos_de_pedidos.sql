-- Fotos de recogida y de entrega en los pedidos que el cliente hace desde el menú de la app
-- (restaurante y súper: `marketplace_orders` con repartidor) (propietario, 2026-12-24).
-- El servidor no las exige (las apps viejas deben terminar) y hace cumplir quién ve cada una:
--   administrador con permiso: las dos;
--   cliente del pedido y local: solo la de entrega, con el pedido entregado.
-- Requiere 20261227080000.

create table if not exists public.marketplace_order_photos (
  order_id uuid primary key references public.marketplace_orders(id) on delete cascade,
  channel text not null,
  pickup_path text,
  pickup_at timestamptz,
  pickup_skip_reason text,
  delivery_path text,
  delivery_at timestamptz,
  delivery_skip_reason text
);
alter table public.marketplace_order_photos enable row level security;
revoke all on table public.marketplace_order_photos from public, anon, authenticated;
create index if not exists marketplace_order_photos_pickup_idx
  on public.marketplace_order_photos(pickup_path) where pickup_path is not null;
create index if not exists marketplace_order_photos_delivery_idx
  on public.marketplace_order_photos(delivery_path) where delivery_path is not null;

-- 1. El repartidor.
create or replace function public.driver_order_photo_v1(
  p_delivery_id uuid, p_stage text, p_path text default null, p_skip_reason text default null)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_delivery public.delivery_requests%rowtype;
  v_path text := nullif(trim(coalesce(p_path, '')), '');
  v_reason text := nullif(left(trim(coalesce(p_skip_reason, '')), 200), '');
begin
  if auth.uid() is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  if p_stage is null or p_stage not in ('pickup', 'delivery') then raise exception 'Etapa no válida'; end if;
  select * into v_delivery from public.delivery_requests where id = p_delivery_id for update;
  if v_delivery.id is null or v_delivery.courier_id is distinct from auth.uid()
     or public.admin_user_runtime_environment(auth.uid()) is distinct from v_delivery.channel then
    raise exception 'No autorizado';
  end if;
  if v_delivery.marketplace_order_id is null then
    raise exception 'Este delivery no es un pedido';
  end if;

  if p_stage = 'pickup' then
    if v_delivery.status <> 'accepted' then
      raise exception 'La foto de recogida ya no se puede cambiar';
    end if;
  elsif not (v_delivery.status in ('picked_up', 'in_transit')
      -- Si la red falló: poco después de entregar, solo cuando no quedó foto.
      or (v_delivery.status = 'delivered' and v_delivery.completed_at > now() - interval '30 minutes'
          and not exists (select 1 from public.marketplace_order_photos op
            where op.order_id = v_delivery.marketplace_order_id and op.delivery_path is not null))) then
    raise exception 'La foto de entrega ya no se puede cambiar';
  end if;

  if v_path is null then
    if v_reason is null then raise exception 'Indica por qué no puedes tomar la foto'; end if;
  -- Tiene que ser de este repartidor y de esta entrega, y existir en el bucket.
  elsif strpos(v_path, auth.uid()::text || '/order-proof/' || p_delivery_id::text || '-' || p_stage || '-') <> 1
     or not exists (select 1 from storage.objects o
                     where o.bucket_id = 'parcel-evidence' and o.name = v_path) then
    raise exception 'La foto no es válida';
  end if;

  insert into public.marketplace_order_photos(order_id, channel)
  values (v_delivery.marketplace_order_id, v_delivery.channel)
  on conflict (order_id) do nothing;
  -- Un motivo nunca borra una foto ya guardada.
  if p_stage = 'pickup' then
    update public.marketplace_order_photos
       set pickup_path = coalesce(v_path, pickup_path), pickup_at = now(),
           pickup_skip_reason = case when v_path is null then v_reason end
     where order_id = v_delivery.marketplace_order_id and (v_path is not null or pickup_path is null);
  else
    update public.marketplace_order_photos
       set delivery_path = coalesce(v_path, delivery_path), delivery_at = now(),
           delivery_skip_reason = case when v_path is null then v_reason end
     where order_id = v_delivery.marketplace_order_id and (v_path is not null or delivery_path is null);
  end if;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.driver_order_photo_v1(uuid, text, text, text) from public, anon;
grant execute on function public.driver_order_photo_v1(uuid, text, text, text) to authenticated;

-- 2. El cliente del pedido y el local: solo la de entrega, con el pedido entregado.
create or replace function public.marketplace_order_delivery_photo_v1(p_order_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_order public.marketplace_orders%rowtype;
  v_local boolean;
  op public.marketplace_order_photos%rowtype;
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
  if v_order.id is null or not (v_local or (
       v_order.customer_id = auth.uid() and public.is_account_active()
       and public.admin_user_runtime_environment(auth.uid()) = v_order.channel)) then
    raise exception 'No autorizado';
  end if;
  if v_order.status = 'delivered' then
    select * into op from public.marketplace_order_photos x where x.order_id = v_order.id;
  end if;
  return jsonb_build_object('path', op.delivery_path,
      'at', case when op.delivery_path is not null then op.delivery_at end)
    || case when v_local then jsonb_build_object('skip_reason', op.delivery_skip_reason)
         else '{}'::jsonb end;
end $$;
revoke all on function public.marketplace_order_delivery_photo_v1(uuid) from public, anon;
grant execute on function public.marketplace_order_delivery_photo_v1(uuid) to authenticated;

-- 3. El panel.
create or replace function public.admin_order_photos_v1(p_channel text, p_order_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_channel text := public.admin_assert_environment(p_channel);
  v_order public.marketplace_orders%rowtype;
  op public.marketplace_order_photos%rowtype;
begin
  select * into v_order from public.marketplace_orders x
   where x.id = p_order_id and x.channel = v_channel;
  if v_order.id is null or not public.shipment_photo_admin_ok_internal(v_channel, v_order.zone_id) then
    raise exception 'No autorizado';
  end if;
  select * into op from public.marketplace_order_photos x where x.order_id = v_order.id;
  -- Sin repartidor (retiro en el local), o ya cerrado y sin registro (de antes o app vieja):
  -- sin sección, para que la ficha no diga «No se tomó».
  if op.order_id is null and (v_order.status in ('delivered', 'cancelled')
       or not exists (select 1 from public.delivery_requests d
                       where d.marketplace_order_id = v_order.id and d.status <> 'cancelled')) then
    return null;
  end if;
  return jsonb_build_object(
    'pickup', jsonb_build_object('path', op.pickup_path, 'at', op.pickup_at,
      'skip_reason', op.pickup_skip_reason),
    'delivery', jsonb_build_object('path', op.delivery_path, 'at', op.delivery_at,
      'skip_reason', op.delivery_skip_reason),
    'driver_name', (select u.full_name from public.delivery_requests d
                      join public.users u on u.id = d.courier_id
                     where d.marketplace_order_id = v_order.id
                     order by d.created_at desc limit 1));
end $$;
revoke all on function public.admin_order_photos_v1(text, uuid) from public, anon;
grant execute on function public.admin_order_photos_v1(text, uuid) to authenticated;

-- 4. Lectura de los archivos en `parcel-evidence`: lo de 20261227080000 y los pedidos.
create or replace function public.shipment_photo_readable_v1(p_path text)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select exists (
    select 1 from public.shipment_photos sp
    join public.ride_requests r on r.id = sp.ride_request_id
   where (sp.pickup_path = p_path or sp.delivery_path = p_path)
     and (
       public.shipment_photo_admin_ok_internal(r.channel, r.zone_id)
       or exists (
         select 1 from public.marketplace_courier_requests cr
         join public.marketplace_merchants m on m.id = cr.merchant_id and m.active
         join public.marketplace_merchant_users mu
           on mu.merchant_id = cr.merchant_id and mu.user_id = auth.uid() and mu.active
         join public.account_runtime_bindings b
           on b.user_id = mu.user_id and b.environment = cr.channel
        where cr.ride_request_id = r.id
          -- Envío de empresa: las dos. Repartidor de restaurante: solo la de entrega, al terminar.
          and (cr.payer is not null
            or (r.merchant_courier and r.merchant_shipment is null and sp.delivery_path = p_path
              and exists (select 1 from public.trips t
                           where t.ride_request_id = r.id and t.status = 'completed'))))
       or (sp.delivery_path = p_path and r.passenger_id = auth.uid()
         and public.is_account_active()
         and public.admin_user_runtime_environment(auth.uid()) = r.channel
         and exists (select 1 from public.trips t
                      where t.ride_request_id = r.id and t.status = 'completed'))))
  or exists (
    select 1 from public.marketplace_order_photos op
    join public.marketplace_orders o on o.id = op.order_id
   where (op.pickup_path = p_path or op.delivery_path = p_path)
     and (
       public.shipment_photo_admin_ok_internal(o.channel, o.zone_id)
       or (op.delivery_path = p_path and o.status = 'delivered' and (
         exists (
           select 1 from public.marketplace_merchant_users mu
           join public.account_runtime_bindings b
             on b.user_id = mu.user_id and b.environment = o.channel
           join public.marketplace_merchants m on m.id = mu.merchant_id and m.active
          where mu.merchant_id = o.merchant_id and mu.user_id = auth.uid() and mu.active)
         or (o.customer_id = auth.uid() and public.is_account_active()
           and public.admin_user_runtime_environment(auth.uid()) = o.channel)))))
$$;
revoke all on function public.shipment_photo_readable_v1(text) from public, anon;
grant execute on function public.shipment_photo_readable_v1(text) to authenticated;
