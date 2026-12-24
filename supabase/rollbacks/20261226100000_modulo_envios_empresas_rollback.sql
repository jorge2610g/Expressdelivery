-- Rollback de 20261226100000_modulo_envios_empresas. Restaura las funciones reemplazadas y borra lo
-- nuevo. OJO: borra direcciones, contadores y los datos propios de los envíos creados (las
-- solicitudes y los viajes se conservan). Antes se ejecuta el rollback de 20261226110000.
drop function if exists public.merchant_shipment_quote_v1(uuid,text,uuid,jsonb,numeric,numeric,numeric,numeric);
drop function if exists public.merchant_shipment_create_v1(uuid,text,jsonb);
drop function if exists public.merchant_shipments_v1(uuid,text,text,text,date,date,integer,timestamptz);
drop function if exists public.merchant_shipment_detail_v1(uuid,text,uuid);
drop function if exists public.merchant_shipment_addresses_v1(uuid,text);
drop function if exists public.merchant_shipment_address_save_v1(uuid,text,jsonb);
drop function if exists public.merchant_shipment_address_delete_v1(uuid,text,uuid);
drop function if exists public.merchant_shipment_report_v1(uuid,text,date,date);
drop function if exists public.marketplace_shipment_address_list_internal(uuid,text);
drop function if exists public.marketplace_shipment_rows_internal(uuid,text);
drop function if exists public.marketplace_shipment_stage_internal(text,text,timestamptz,text);
drop function if exists public.marketplace_shipment_fee_internal(uuid,text,jsonb,numeric,numeric,numeric,numeric);
drop function if exists public.marketplace_shipment_origin_internal(uuid,text,uuid,jsonb);
drop function if exists public.marketplace_shipment_merchant_internal(uuid,text);
drop table if exists public.shipment_photos;

create or replace function public.marketplace_merchant_cancel_courier(
  p_merchant_id uuid, p_channel text, p_request_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_ride uuid; v_status text;
begin
  perform public.marketplace_portal_role(p_merchant_id, p_channel);
  select cr.ride_request_id into v_ride from public.marketplace_courier_requests cr
   where cr.id = p_request_id and cr.merchant_id = p_merchant_id;
  if v_ride is null then raise exception 'Solicitud no encontrada'; end if;
  select status into v_status from public.ride_requests where id = v_ride for update;
  if v_status not in ('searching', 'offers_received') then
    raise exception 'Esta solicitud ya tiene un repartidor o terminó. Contacta a soporte si necesitas cancelarla.';
  end if;
  update public.ride_requests
     set status = 'cancelled', cancellation_reason = 'Cancelado por el restaurante', updated_at = now()
   where id = v_ride;
  return jsonb_build_object('ok', true);
end $$;
revoke all on function public.marketplace_merchant_cancel_courier(uuid, text, uuid) from public, anon;
grant execute on function public.marketplace_merchant_cancel_courier(uuid, text, uuid) to authenticated;

create or replace function public.marketplace_courier_live_v1(
  p_merchant_id uuid, p_ride_request_id uuid, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_trip public.trips%rowtype;
  v_ride public.ride_requests%rowtype;
  v_m public.marketplace_merchants%rowtype;
  v_drv public.driver_profiles%rowtype;
  v_u public.users%rowtype;
begin
  if not public.marketplace_courier_live_enabled_v1(p_merchant_id, p_channel) then
    return jsonb_build_object('feature_enabled', false, 'active', false);
  end if;
  if not exists (select 1 from public.marketplace_courier_requests cr
                  where cr.merchant_id = p_merchant_id and cr.ride_request_id = p_ride_request_id) then
    raise exception 'No autorizado';
  end if;
  select * into v_trip from public.trips t
   where t.ride_request_id = p_ride_request_id order by t.created_at desc limit 1;
  if not found or v_trip.status in ('completed', 'cancelled') or v_trip.driver_id is null then
    return jsonb_build_object('feature_enabled', true, 'active', false,
                              'trip_status', v_trip.status);
  end if;
  select * into v_ride from public.ride_requests where id = p_ride_request_id;
  select * into v_m from public.marketplace_merchants where id = p_merchant_id;
  select * into v_drv from public.driver_profiles where id = v_trip.driver_id;
  select * into v_u from public.users where id = v_trip.driver_id;
  return jsonb_build_object(
    'feature_enabled', true, 'active', true,
    'trip_id', v_trip.id, 'trip_status', v_trip.status,
    'can_chat', (v_trip.passenger_id = auth.uid()),
    'driver_name', nullif(trim(v_u.full_name), ''),
    'driver_rating', v_drv.rating,
    'vehicle_type', (select dv.vehicle_type from public.driver_vehicles dv
                      where dv.driver_id = v_trip.driver_id and dv.is_active
                      order by dv.created_at desc limit 1),
    'driver_latitude', v_drv.latitude, 'driver_longitude', v_drv.longitude,
    'driver_heading', v_drv.heading_degrees, 'driver_updated_at', v_drv.location_updated_at,
    'store_latitude', coalesce(v_m.latitude, v_ride.pickup_latitude),
    'store_longitude', coalesce(v_m.longitude, v_ride.pickup_longitude),
    'destination_latitude', v_ride.destination_latitude,
    'destination_longitude', v_ride.destination_longitude);
end $$;
revoke all on function public.marketplace_courier_live_v1(uuid, uuid, text) from public, anon;
grant execute on function public.marketplace_courier_live_v1(uuid, uuid, text) to authenticated;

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

drop table if exists public.marketplace_shipment_addresses;
drop table if exists public.marketplace_shipment_counters;
alter table public.marketplace_courier_requests
  drop column if exists code_number,
  drop column if exists payer,
  drop column if exists package_value,
  drop column if exists description,
  drop column if exists size,
  drop column if exists dest_reference,
  drop column if exists dest_latitude,
  drop column if exists dest_longitude,
  drop column if exists origin_title,
  drop column if exists origin_address,
  drop column if exists origin_latitude,
  drop column if exists origin_longitude,
  drop column if exists origin_contact,
  drop column if exists origin_phone,
  drop column if exists distance_km,
  drop column if exists duration_min,
  drop column if exists client_id;
alter table public.ride_requests drop column if exists merchant_shipment;
