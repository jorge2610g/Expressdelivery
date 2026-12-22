-- «En curso» en el inicio: viajes, envíos y pedidos activos en una sola lista
-- (aprobado por el propietario, 2026-12-22).
create or replace function public.passenger_active_services_v1(p_channel text default 'production')
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid:=auth.uid();
  v_channel text:=public.normalize_runtime_channel(p_channel);
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;
  return coalesce((
    select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
      -- Viajes y envíos pedidos por la vía de viajes.
      select 'ride' as kind, r.id,
        case when r.service_mode='parcel' then 'delivery' else 'ride' end as service,
        r.category, coalesce(t.status,'searching') as status, null::text as payment_status,
        r.destination_address as label, r.scheduled_for,
        case when t.id is null then (
          select count(*) from public.driver_offers o
          join public.driver_profiles od on od.id=o.driver_id and od.online_status='online'
          where o.ride_request_id=r.id and o.channel=v_channel and o.status='pending'
            and coalesce(o.expires_at,now()+interval '1 second')>now()
        ) else 0 end as offers,
        dp.latitude as driver_latitude, dp.longitude as driver_longitude,
        dp.location_updated_at,
        case when t.status in ('driver_assigned','driver_arriving') then r.pickup_latitude
          else r.destination_latitude end as target_latitude,
        case when t.status in ('driver_assigned','driver_arriving') then r.pickup_longitude
          else r.destination_longitude end as target_longitude,
        r.created_at
      from public.ride_requests r
      left join public.trips t on t.ride_request_id=r.id and t.passenger_id=v_uid
        and t.channel=v_channel and t.status not in ('completed','cancelled')
      left join public.driver_profiles dp on dp.id=t.driver_id
      where r.passenger_id=v_uid and r.channel=v_channel and not r.merchant_courier
        and (t.id is not null
          or (r.status in ('searching','offers_received')
            and r.expires_at>now()-interval '30 seconds'))
      union all
      -- Envíos de la vía anterior.
      select 'delivery', d.id, 'delivery', null, d.status, null,
        d.dropoff_address, null, 0,
        dp.latitude, dp.longitude, dp.location_updated_at,
        case when d.status='accepted' then d.pickup_latitude else d.dropoff_latitude end,
        case when d.status='accepted' then d.pickup_longitude else d.dropoff_longitude end,
        d.created_at
      from public.delivery_requests d
      left join public.driver_profiles dp on dp.id=d.courier_id
      where d.customer_id=v_uid and d.channel=v_channel and d.marketplace_order_id is null
        and d.status not in ('delivered','cancelled')
      union all
      -- Pedidos de Restaurante y Súper.
      select 'order', o.id,
        case when m.category_key='markets' then 'markets' else 'restaurants' end,
        null, o.status, o.payment_status, m.name, null, 0,
        dp.latitude, dp.longitude, dp.location_updated_at,
        o.dropoff_latitude, o.dropoff_longitude, o.created_at
      from public.marketplace_orders o
      join public.marketplace_merchants m on m.id=o.merchant_id
      left join public.driver_profiles dp on dp.id=o.assigned_driver_id
      where o.customer_id=v_uid and o.channel=v_channel
        and o.status not in ('delivered','cancelled')
    ) x),'[]'::jsonb);
end;
$function$;
revoke all on function public.passenger_active_services_v1(text) from public,anon;
grant execute on function public.passenger_active_services_v1(text) to authenticated,service_role;

-- Con varias búsquedas a la vez, las ofertas en vivo son las de la solicitud
-- que la persona abrió; si ya no existe, las de la más reciente, como siempre.
create or replace function public.passenger_live_offer_state_v2(p_channel text, p_focus_ride_request_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid:=auth.uid();
  v_channel text:=public.normalize_runtime_channel(p_channel);
  v_ride public.ride_requests%rowtype;
  v_offers jsonb:='[]'::jsonb;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;

  select * into v_ride
  from public.ride_requests r
  where r.passenger_id=v_uid
    and not r.merchant_courier
    and r.channel=v_channel
    and r.status in ('searching','offers_received')
    and r.expires_at>now()-interval '30 seconds'
  order by (r.id is not distinct from p_focus_ride_request_id) desc, r.created_at desc
  limit 1;

  if v_ride.id is not null then
    select coalesce(
      jsonb_agg(
        to_jsonb(o)||
        jsonb_build_object(
          'driver_profiles',jsonb_build_object(
            'id',dp.id,'rating',dp.rating,
            'completed_trips',dp.completed_trips,
            'vehicle_summary',dp.vehicle_summary,
            'city',dp.city,'approval_status',dp.approval_status,
            'online_status',dp.online_status,
            'profile_photo_path',
              case when public.can_view_driver_profile_photo(
                dp.id,dp.profile_photo_path)
              then dp.profile_photo_path else null end
          ),
          'driver_user',jsonb_build_object(
            'id',u.id,'full_name',u.full_name,'avatar_url',u.avatar_url
          )
        )
        order by o.created_at asc
      ),
      '[]'::jsonb
    )
    into v_offers
    from public.driver_offers o
    left join public.driver_profiles dp on dp.id=o.driver_id
    left join public.users u on u.id=o.driver_id
    where o.ride_request_id=v_ride.id
      and o.channel=v_channel
      and o.status='pending'
      and dp.online_status='online'
      and coalesce(o.expires_at,now()+interval '1 second')>now();
  end if;

  return jsonb_build_object(
    'ride',case when v_ride.id is null then null else to_jsonb(v_ride) end,
    'offers',v_offers,
    'server_now',now()
  );
end;
$function$;
revoke all on function public.passenger_live_offer_state_v2(text,uuid) from public,anon;
grant execute on function public.passenger_live_offer_state_v2(text,uuid) to authenticated,service_role;
