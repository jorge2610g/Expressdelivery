-- Métodos de cobro del conductor respetados en todos los pedidos.
--
-- Antes: solo la lista de pedidos con oferta filtraba efectivo/QR y dejaba
-- pasar siempre la Billetera Express; el envío de precio fijo (secuencial),
-- el siguiente viaje en cola, los avisos push y los programados no miraban
-- `driver_profiles.accepted_payment_methods`.
-- Ahora: un conductor solo recibe (y solo puede ofertar en) pedidos cuyo
-- método de pago aceptó. Sin selección guardada = acepta todo (como antes).
-- Los viajes extra de un viaje en curso siguen exentos.

create or replace function public.driver_accepts_ride_payment_v1(
  p_driver_id uuid,
  p_request public.ride_requests
)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $function$
  select coalesce(p_request.extra_trip, false)
      or p_request.payment_method is null
      or coalesce((
           select d.accepted_payment_methods is null
               or cardinality(d.accepted_payment_methods) = 0
               or p_request.payment_method = any(d.accepted_payment_methods)
             from public.driver_profiles d
            where d.id = p_driver_id
         ), true);
$function$;

revoke all on function public.driver_accepts_ride_payment_v1(uuid, public.ride_requests) from public, anon, authenticated;

-- Candidatos de envío (precio fijo, anillos, avisos push, programados).
create or replace function public.ride_dispatch_candidates(p_request ride_requests, p_min_km numeric, p_max_km numeric)
 returns table(driver_id uuid, distance_km numeric)
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
begin
  return query
  select dp.id,
         public.geo_distance_km(
           p_request.pickup_latitude, p_request.pickup_longitude,
           dp.latitude, dp.longitude)::numeric
  from public.driver_profiles dp
  join public.users u on u.id = dp.id
  where dp.approval_status = 'approved'
    and dp.online_status = 'online'
    and u.account_status = 'active'
    and u.active_mode = 'driver'
    and dp.id <> p_request.passenger_id
    and dp.zone_id = p_request.zone_id
    and public.same_operational_scope(dp.id, p_request.passenger_id)
    and public.driver_accepts_ride_payment_v1(dp.id, p_request)
    and (p_request.service_mode <> 'parcel' or public.parcel_driver_can_carry(dp.id, p_request.id))
    and public.driver_subscription_allows_dispatch(dp.id)
    and (p_request.service_mode <> 'parcel' or (
      public.express_parcel_zone_available(p_request.zone_id, p_request.channel, 'driver')
      and public.admin_user_runtime_environment(dp.id) = p_request.channel
      and exists (
        select 1 from public.driver_work_permissions g
        where g.driver_id = dp.id and g.zone_id = dp.zone_id
          and g.channel = p_request.channel and g.service_key = 'parcel'
          and g.status = 'approved'
      )
    ))
    and exists (
      select 1 from public.zone_service_catalog zs
      where zs.zone_id = p_request.zone_id
        and zs.service_key = p_request.category
        and zs.enabled = true
        and zs.driver_visible = true
    )
    and dp.location_updated_at is not null
    and dp.location_updated_at > now() - interval '3 minutes'
    and dp.latitude is not null
    and dp.longitude is not null
    and (
      (p_min_km <= 0 and exists (select 1 from public.driver_distance_exemptions x where x.user_id = dp.id))
      or (
        (p_min_km <= 0 or public.geo_distance_km(
              p_request.pickup_latitude, p_request.pickup_longitude,
              dp.latitude, dp.longitude) > p_min_km)
        and public.geo_distance_km(
              p_request.pickup_latitude, p_request.pickup_longitude,
              dp.latitude, dp.longitude) <= p_max_km
      )
    )
  order by 2 asc, dp.updated_at desc nulls last;
end
$function$;

-- Siguiente viaje en cola (conductor terminando otro viaje).
create or replace function public.queued_dispatch_candidates_v1(p_ride ride_requests)
 returns table(driver_id uuid, distance_km numeric)
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare
  v_end numeric; v_pickup numeric; v_preview boolean := p_ride.channel = 'preview';
begin
  if p_ride.service_mode = 'parcel'
     or p_ride.pickup_latitude is null or p_ride.pickup_longitude is null
     or not public.queued_dispatch_enabled_v1(p_ride.channel) then
    return;
  end if;
  select coalesce(queued_dispatch_end_km, 1), coalesce(queued_dispatch_pickup_km, 2)
    into v_end, v_pickup from public.app_settings where id = true;
  return query
  select dp.id,
         (public.geo_distance_km(dp.latitude, dp.longitude, r1.destination_latitude, r1.destination_longitude)
          + public.geo_distance_km(r1.destination_latitude, r1.destination_longitude,
                                   p_ride.pickup_latitude, p_ride.pickup_longitude))::numeric
  from public.driver_profiles dp
  join public.users u on u.id = dp.id
  join public.trips t on t.driver_id = dp.id and t.status = 'in_progress'
  join public.ride_requests r1 on r1.id = t.ride_request_id
  where dp.approval_status = 'approved'
    and dp.online_status = 'busy'
    and u.account_status = 'active'
    and u.active_mode = 'driver'
    and dp.id <> p_ride.passenger_id
    and dp.zone_id = p_ride.zone_id
    and public.driver_accepts_ride_payment_v1(dp.id, p_ride)
    and r1.service_mode <> 'parcel'
    and r1.destination_latitude is not null and r1.destination_longitude is not null
    and dp.latitude is not null and dp.longitude is not null
    and exists (select 1 from public.driver_trip_view_presence vp
                where vp.driver_id = dp.id and vp.viewed_at > now() - interval '10 seconds')
    and dp.location_updated_at is not null
    and dp.location_updated_at > now() - interval '3 minutes'
    and public.same_operational_scope(dp.id, p_ride.passenger_id)
    and public.driver_subscription_allows_dispatch(dp.id)
    and (v_preview or public.geo_distance_km(dp.latitude, dp.longitude, r1.destination_latitude, r1.destination_longitude) <= v_end)
    and (v_preview or public.geo_distance_km(r1.destination_latitude, r1.destination_longitude,
                               p_ride.pickup_latitude, p_ride.pickup_longitude) <= v_pickup)
    and not exists (
      select 1 from public.ride_requests q
      where q.queued_driver_id = dp.id and q.status in ('searching','offers_received'));
end;
$function$;

-- Lista de pedidos con oferta: la Billetera Express ya no pasa siempre.
create or replace function public.available_ride_requests_for_driver_v3(p_channel text default 'production'::text)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare
  v_uid uuid:=auth.uid();
  v_base jsonb;
  v_result jsonb;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;

  if not exists(
    select 1
    from public.driver_profiles d
    join public.service_zones z on z.id=d.zone_id and z.active=true
    join public.service_countries c
      on c.country_code=upper(coalesce(z.country_code,''))
     and c.active=true
    where d.id=v_uid
      and d.approval_status='approved'
      and d.online_status='online'
      and d.latitude is not null
      and d.longitude is not null
      and (
        public.service_zone_id_for_point(
          d.latitude::numeric,d.longitude::numeric
        )=d.zone_id
        or exists (select 1 from public.driver_zone_lock_exemptions e where e.user_id=d.id)
      )
  ) then
    return '[]'::jsonb;
  end if;

  v_base:=public.available_ride_requests_for_driver_v2(p_channel);

  select coalesce(jsonb_agg(
           case when r.wallet_apply_amount>0
                then x.item||jsonb_build_object('wallet_apply_amount',r.wallet_apply_amount)
                else x.item end
           order by x.ord),'[]'::jsonb)
  into v_result
  from jsonb_array_elements(coalesce(v_base,'[]'::jsonb))
       with ordinality as x(item,ord)
  left join public.ride_requests r on r.id=nullif(x.item->>'id','')::uuid
  where r.id is null
     or public.driver_accepts_ride_payment_v1(v_uid, r);

  return coalesce(v_result,'[]'::jsonb);
end;
$function$;

-- Ofertas: el servidor rechaza ofertar en un pedido con un método no aceptado
-- (protege también a apps viejas o a la lista sin actualizar).
create or replace function public.guard_driver_offer_payment_method()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_request public.ride_requests%rowtype;
begin
  select * into v_request from public.ride_requests where id = new.ride_request_id;
  if found and not public.driver_accepts_ride_payment_v1(new.driver_id, v_request) then
    raise exception 'No aceptas este método de pago. Cámbialo en Métodos de cobro para recibir estos viajes.';
  end if;
  return new;
end;
$function$;

drop trigger if exists aa_guard_driver_offer_payment_method on public.driver_offers;
create trigger aa_guard_driver_offer_payment_method
  before insert on public.driver_offers
  for each row execute function public.guard_driver_offer_payment_method();
