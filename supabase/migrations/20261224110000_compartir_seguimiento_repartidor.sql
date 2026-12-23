-- «Compartir seguimiento» de Solicitar repartidor (propietario, 2026-12-23): el comercio manda
-- a su cliente un enlace con el repartidor en vivo. Usa los mismos enlaces temporales de los
-- viajes compartidos (trip_share_links): 12 horas, sin teléfonos ni montos.

create or replace function public.marketplace_merchant_share_courier(
  p_merchant_id uuid,
  p_channel text,
  p_request_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_trip public.trips%rowtype;
  v_token text;
begin
  perform public.marketplace_portal_role(p_merchant_id, p_channel);

  if not exists (
    select 1 from public.app_settings s
    where s.id = true and coalesce(s.share_trip_enabled, true)
  ) then
    raise exception 'Compartir seguimiento está deshabilitado';
  end if;

  select t.* into v_trip
  from public.marketplace_courier_requests cr
  join public.trips t on t.ride_request_id = cr.ride_request_id
  where cr.id = p_request_id
    and cr.merchant_id = p_merchant_id
    and cr.channel = p_channel;

  if v_trip.id is null then
    raise exception 'Todavía no hay un repartidor asignado';
  end if;
  if v_trip.status not in (
    'driver_assigned', 'driver_arriving', 'driver_waiting', 'in_progress', 'emergency'
  ) then
    raise exception 'Este pedido ya terminó';
  end if;

  v_token := encode(extensions.gen_random_bytes(32), 'hex');
  insert into public.trip_share_links (trip_id, passenger_id, channel, token_hash, expires_at)
  values (
    v_trip.id, v_trip.passenger_id, v_trip.channel,
    encode(extensions.digest(v_token, 'sha256'), 'hex'),
    now() + interval '12 hours'
  );
  return jsonb_build_object('token', v_token);
end $$;

revoke all on function public.marketplace_merchant_share_courier(uuid, text, uuid)
  from public, anon;
grant execute on function public.marketplace_merchant_share_courier(uuid, text, uuid)
  to authenticated;

-- Igual que antes, más `kind` y `merchant_name` cuando el repartidor lo pidió un comercio.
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
    r.merchant_courier,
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

  -- Repartidor pedido por un comercio: la página habla del pedido, no de un viaje.
  if v_row.merchant_courier then
    v_courier := jsonb_build_object(
      'kind', 'courier', 'merchant_name', v_row.parcel_sender_name);
  end if;

  v_is_active := v_row.status in (
    'driver_assigned',
    'driver_arriving',
    'driver_waiting',
    'in_progress',
    'emergency'
  );

  if not v_is_active then
    return jsonb_build_object(
      'ok', true,
      'active', false,
      'reason', 'ended',
      'status', v_row.status
    ) || v_courier;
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
