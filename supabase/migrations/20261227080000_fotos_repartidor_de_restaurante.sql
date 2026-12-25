-- El repartidor que pide un restaurante también toma las fotos de recogida y de entrega
-- (propietario, 2026-12-24). Antes solo los envíos de empresa y los pedidos en la app.
-- Quién las ve en ese caso: la de entrega, el cliente (enlace de seguimiento) y el local;
-- las dos, solo el administrador. Envíos de empresa y de la app no cambian.
-- `shared_shipment_proof_path_v1` y `my_shipment_delivery_photo_v1` ya sirven sin cambios.
-- Requiere 20261226110000.

-- 1. El conductor.
create or replace function public.driver_shipment_photo_v1(
  p_trip_id uuid, p_stage text, p_path text default null, p_skip_reason text default null)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_trip public.trips%rowtype;
  v_path text := nullif(trim(coalesce(p_path, '')), '');
  v_reason text := nullif(left(trim(coalesce(p_skip_reason, '')), 200), '');
begin
  if auth.uid() is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  if p_stage is null or p_stage not in ('pickup', 'delivery') then raise exception 'Etapa no válida'; end if;
  select * into v_trip from public.trips where id = p_trip_id for update;
  if v_trip.id is null or v_trip.driver_id is distinct from auth.uid()
     or public.admin_user_runtime_environment(auth.uid()) is distinct from v_trip.channel then
    raise exception 'No autorizado';
  end if;
  if not exists (select 1 from public.ride_requests r
                  where r.id = v_trip.ride_request_id and r.channel = v_trip.channel
                    and r.service_mode = 'parcel') then
    raise exception 'Este viaje no es un envío';
  end if;

  if p_stage = 'pickup' then
    if v_trip.status not in ('driver_assigned', 'driver_arriving', 'driver_waiting') then
      raise exception 'La foto de recogida ya no se puede cambiar';
    end if;
  elsif not (v_trip.status in ('in_progress', 'emergency')
      -- Si la red falló: poco después de terminar, solo cuando no quedó foto.
      or (v_trip.status = 'completed' and v_trip.completed_at > now() - interval '30 minutes'
          and not exists (select 1 from public.shipment_photos sp
            where sp.ride_request_id = v_trip.ride_request_id and sp.delivery_path is not null))) then
    raise exception 'La foto de entrega ya no se puede cambiar';
  end if;

  if v_path is null then
    if v_reason is null then raise exception 'Indica por qué no puedes tomar la foto'; end if;
  -- Tiene que ser de este conductor y de este viaje, y existir en el bucket.
  elsif strpos(v_path, auth.uid()::text || '/shipment-proof/' || p_trip_id::text || '-' || p_stage || '-') <> 1
     or not exists (select 1 from storage.objects o
                     where o.bucket_id = 'parcel-evidence' and o.name = v_path) then
    raise exception 'La foto no es válida';
  end if;

  insert into public.shipment_photos(ride_request_id, channel)
  values (v_trip.ride_request_id, v_trip.channel)
  on conflict (ride_request_id) do nothing;
  -- Un motivo nunca borra una foto ya guardada.
  if p_stage = 'pickup' then
    update public.shipment_photos
       set pickup_path = coalesce(v_path, pickup_path), pickup_at = now(),
           pickup_skip_reason = case when v_path is null then v_reason end
     where ride_request_id = v_trip.ride_request_id and (v_path is not null or pickup_path is null);
  else
    update public.shipment_photos
       set delivery_path = coalesce(v_path, delivery_path), delivery_at = now(),
           delivery_skip_reason = case when v_path is null then v_reason end
     where ride_request_id = v_trip.ride_request_id and (v_path is not null or delivery_path is null);
  end if;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.driver_shipment_photo_v1(uuid, text, text, text) from public, anon;
grant execute on function public.driver_shipment_photo_v1(uuid, text, text, text) to authenticated;

-- 2. El panel.
create or replace function public.admin_shipment_photos_v1(p_channel text, p_ride_request_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_channel text := public.admin_assert_environment(p_channel);
  r public.ride_requests%rowtype;
  sp public.shipment_photos%rowtype;
begin
  select * into r from public.ride_requests x
   where x.id = p_ride_request_id and x.channel = v_channel and x.service_mode = 'parcel';
  if r.id is null or not public.shipment_photo_admin_ok_internal(v_channel, r.zone_id) then
    raise exception 'No autorizado';
  end if;
  select * into sp from public.shipment_photos x where x.ride_request_id = r.id;
  -- Repartidor de restaurante ya cerrado y sin registro (de antes o app vieja): sin sección,
  -- para que la ficha no diga «No se tomó».
  if sp.ride_request_id is null and coalesce(r.merchant_courier, false) and r.merchant_shipment is null
     and (r.status in ('cancelled', 'expired')
       or (select t.status from public.trips t where t.ride_request_id = r.id
            order by t.created_at desc limit 1) = 'completed') then
    return null;
  end if;
  return jsonb_build_object(
    'pickup', jsonb_build_object('path', sp.pickup_path, 'at', sp.pickup_at,
      'skip_reason', sp.pickup_skip_reason),
    'delivery', jsonb_build_object('path', sp.delivery_path, 'at', sp.delivery_at,
      'skip_reason', sp.delivery_skip_reason),
    'driver_name', (select u.full_name from public.trips t join public.users u on u.id = t.driver_id
                     where t.ride_request_id = r.id order by t.created_at desc limit 1));
end $$;
revoke all on function public.admin_shipment_photos_v1(text, uuid) from public, anon;
grant execute on function public.admin_shipment_photos_v1(text, uuid) to authenticated;

-- 3. Lectura de los archivos en `parcel-evidence`.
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
$$;
revoke all on function public.shipment_photo_readable_v1(text) from public, anon;
grant execute on function public.shipment_photo_readable_v1(text) to authenticated;

-- 4. Seguimiento por enlace.
create or replace function trip_share_private.get_shared_trip_impl(
  p_token text
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_hash text;
  v_row record;
  v_is_active boolean;
  v_courier jsonb := '{}'::jsonb;
  v_merchant text;
  v_proof boolean;
  v_recipient text;
  v_fee numeric;
  v_currency text;
  v_collect numeric;
begin
  if p_token is null or p_token !~ '^[0-9a-fA-F]{64}$' then
    return jsonb_build_object(
      'ok', false,
      'active', false,
      'reason', 'invalid'
    );
  end if;

  v_hash := encode(
    extensions.digest(lower(p_token), 'sha256'),
    'hex'
  );

  select
    l.expires_at,
    t.status,
    t.completed_at,
    t.ride_request_id,
    r.merchant_courier,
    r.merchant_shipment,
    r.service_mode,
    r.parcel_sender_name,
    r.pickup_address,
    r.pickup_latitude,
    r.pickup_longitude,
    r.destination_address,
    r.destination_latitude,
    r.destination_longitude,
    coalesce(nullif(trim(du.full_name), ''), 'Conductor Express') as driver_name,
    dp.latitude as driver_latitude,
    dp.longitude as driver_longitude,
    dp.location_updated_at,
    dv.brand as vehicle_brand,
    dv.model as vehicle_model,
    dv.color as vehicle_color,
    dv.plate as vehicle_plate
  into v_row
  from public.trip_share_links l
  join public.trips t on t.id = l.trip_id
  join public.ride_requests r on r.id = t.ride_request_id
  join public.driver_profiles dp on dp.id = t.driver_id
  join public.users du on du.id = t.driver_id
  left join lateral (
    select
      v.brand,
      v.model,
      v.color,
      v.plate
    from public.driver_vehicles v
    where v.driver_id = t.driver_id
      and v.is_active = true
    order by v.updated_at desc, v.created_at desc
    limit 1
  ) dv on true
  where l.token_hash = v_hash
    and l.revoked_at is null
  limit 1;

  if not found then
    return jsonb_build_object(
      'ok', false,
      'active', false,
      'reason', 'invalid'
    );
  end if;

  if v_row.expires_at <= now() then
    return jsonb_build_object(
      'ok', true,
      'active', false,
      'reason', 'expired'
    );
  end if;

  v_is_active := v_row.status in (
    'driver_assigned',
    'driver_arriving',
    'driver_waiting',
    'in_progress',
    'emergency'
  );

  if v_row.merchant_shipment is not null then
    select m.name, exists (select 1 from public.shipment_photos sp
             where sp.ride_request_id = v_row.ride_request_id and sp.delivery_path is not null), cr.customer_name, cr.delivery_fee, cr.currency,
           coalesce(cr.package_value, 0) + case when cr.payer = 'recipient' then cr.delivery_fee else 0 end
      into v_merchant, v_proof, v_recipient, v_fee, v_currency, v_collect
      from public.marketplace_courier_requests cr
      join public.marketplace_merchants m on m.id = cr.merchant_id
     where cr.ride_request_id = v_row.ride_request_id
     limit 1;
    return jsonb_strip_nulls(jsonb_build_object(
      'ok', true,
      'active', v_is_active,
      'reason', case when not v_is_active then 'ended' end,
      'status', v_row.status,
      'kind', 'courier',
      'shipment', true,
      'merchant_name', v_merchant,
      'recipient_name', v_recipient,
      'collect_amount', case when v_collect > 0 then v_collect end,
      'currency', v_currency,
      -- Solo nombre e inicial del repartidor.
      'driver_name', split_part(v_row.driver_name, ' ', 1) || coalesce(
         ' ' || nullif(left(split_part(v_row.driver_name, ' ', 2), 1), '') || '.', ''),
      'vehicle', jsonb_strip_nulls(jsonb_build_object(
        'brand', v_row.vehicle_brand, 'model', v_row.vehicle_model,
        'color', v_row.vehicle_color, 'plate', v_row.vehicle_plate)),
      'driver_location', case when v_is_active then jsonb_strip_nulls(jsonb_build_object(
        'latitude', v_row.driver_latitude, 'longitude', v_row.driver_longitude,
        'updated_at', v_row.location_updated_at)) end,
      'pickup', jsonb_strip_nulls(jsonb_build_object(
        'latitude', v_row.pickup_latitude, 'longitude', v_row.pickup_longitude)),
      'destination', jsonb_strip_nulls(jsonb_build_object(
        'address', v_row.destination_address,
        'latitude', v_row.destination_latitude, 'longitude', v_row.destination_longitude)),
      'delivered_at', case when v_row.status = 'completed' then v_row.completed_at end,
      'has_proof', v_row.status = 'completed' and v_proof
    ));
  end if;

  -- Repartidor pedido por un comercio: la página habla del pedido, no de un viaje.
  if v_row.merchant_courier then
    v_courier := jsonb_build_object(
      'kind', 'courier', 'merchant_name', v_row.parcel_sender_name);
  end if;

  if not v_is_active then
    return jsonb_build_object(
      'ok', true,
      'active', false,
      'reason', 'ended',
      'status', v_row.status
    ) || v_courier
    -- Envío pedido en la app o repartidor de restaurante: quien lo recibe ve la foto de
    -- entrega al terminar.
    || case when v_row.service_mode = 'parcel'
          and v_row.status = 'completed' and exists (select 1 from public.shipment_photos sp
            where sp.ride_request_id = v_row.ride_request_id and sp.delivery_path is not null)
        then jsonb_build_object('has_proof', true, 'delivered_at', v_row.completed_at)
        else '{}'::jsonb end;
  end if;

  return jsonb_build_object(
    'ok', true,
    'active', true,
    'status', v_row.status,
    'driver_name', v_row.driver_name,
    'vehicle', jsonb_strip_nulls(
      jsonb_build_object(
        'brand', v_row.vehicle_brand,
        'model', v_row.vehicle_model,
        'color', v_row.vehicle_color,
        'plate', v_row.vehicle_plate
      )
    ),
    'driver_location', jsonb_strip_nulls(
      jsonb_build_object(
        'latitude', v_row.driver_latitude,
        'longitude', v_row.driver_longitude,
        'updated_at', v_row.location_updated_at
      )
    ),
    'pickup', jsonb_strip_nulls(
      jsonb_build_object(
        'address', v_row.pickup_address,
        'latitude', v_row.pickup_latitude,
        'longitude', v_row.pickup_longitude
      )
    ),
    'destination', jsonb_strip_nulls(
      jsonb_build_object(
        'address', v_row.destination_address,
        'latitude', v_row.destination_latitude,
        'longitude', v_row.destination_longitude
      )
    )
  ) || v_courier;
end;
$$;
revoke execute on function trip_share_private.get_shared_trip_impl(text)
  from public;
grant execute on function trip_share_private.get_shared_trip_impl(text)
  to anon, authenticated, service_role;

-- 5. «Mis solicitudes» del local, con la foto de entrega.
create or replace function public.marketplace_merchant_courier_requests(p_merchant_id uuid, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
begin
  perform public.marketplace_portal_role(p_merchant_id, p_channel);
  return (select coalesce(jsonb_agg(jsonb_build_object(
      'id', cr.id, 'ride_request_id', cr.ride_request_id, 'created_at', cr.created_at,
      'service_type', cr.service_type, 'customer_name', cr.customer_name,
      'customer_phone', cr.customer_phone, 'destination_address', cr.destination_address,
      'collect_amount', cr.collect_amount, 'delivery_fee', cr.delivery_fee, 'currency', cr.currency,
      'prep_minutes', cr.prep_minutes,
      'status', r.status, 'expires_at', r.expires_at,
      'trip_status', (select t.status from public.trips t where t.ride_request_id = r.id
                       order by t.created_at desc limit 1),
      'driver_name', (select nullif(trim(u.full_name), '') from public.trips t
                        join public.users u on u.id = t.driver_id
                       where t.ride_request_id = r.id order by t.created_at desc limit 1),
      -- Solo la foto de entrega; la de recogida nunca sale por aquí.
      'delivery_photo', (select jsonb_build_object('path', sp.delivery_path, 'at', sp.delivery_at,
                            'skip_reason', sp.delivery_skip_reason)
                           from public.shipment_photos sp
                          where sp.ride_request_id = cr.ride_request_id and sp.channel = p_channel
                            and (sp.delivery_path is not null or sp.delivery_skip_reason is not null)
                            and (select t.status from public.trips t where t.ride_request_id = r.id
                                  order by t.created_at desc limit 1) = 'completed'))
      order by cr.created_at desc), '[]'::jsonb)
    from (select * from public.marketplace_courier_requests
           where merchant_id = p_merchant_id order by created_at desc limit 50) cr
    left join public.ride_requests r on r.id = cr.ride_request_id);
end $$;
revoke all on function public.marketplace_merchant_courier_requests(uuid, text) from public, anon;
grant execute on function public.marketplace_merchant_courier_requests(uuid, text) to authenticated;
