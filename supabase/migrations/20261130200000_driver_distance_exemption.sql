-- Excepción de distancia para solicitudes de viaje.
-- Las cuentas de esta tabla reciben y pueden ofertar solicitudes de su zona sin
-- el límite de radio/distancia (aviso inicial, lista disponible y oferta).
-- Todas las demás conservan los límites. Tabla solo editable desde la base.
create table if not exists public.driver_distance_exemptions (
  user_id uuid primary key references auth.users(id) on delete cascade,
  note text,
  created_at timestamptz not null default now()
);
alter table public.driver_distance_exemptions enable row level security;
revoke all on public.driver_distance_exemptions from anon, authenticated;

-- 1) Candidatos del despacho (aviso inicial y precio fijo).
create or replace function public.ride_dispatch_candidates(p_request ride_requests, p_min_km numeric, p_max_km numeric)
returns table(driver_id uuid, distance_km numeric)
language plpgsql
stable
security definer
set search_path to 'public'
as $$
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
      -- Cuenta exenta: sin límite de distancia (solo en el primer aviso, no en cada anillo).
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
$$;

-- 2) Oferta: una cuenta exenta puede ofertar fuera del radio.
create or replace function public.guard_driver_offer_within_ring()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_req public.ride_requests%rowtype;
  v_lat numeric;
  v_lng numeric;
  v_km numeric;
begin
  select * into v_req
  from public.ride_requests
  where id = new.ride_request_id;

  if not found or v_req.dispatch_ring_km is null then
    return new;
  end if;

  if exists (select 1 from public.driver_distance_exemptions x where x.user_id = new.driver_id) then
    return new;
  end if;

  select latitude, longitude into v_lat, v_lng
  from public.driver_profiles
  where id = new.driver_id;

  if v_lat is null or v_lng is null
     or v_req.pickup_latitude is null or v_req.pickup_longitude is null then
    raise exception 'Necesitas ubicación activa para ofertar en esta solicitud.';
  end if;

  v_km := public.geo_distance_km(
    v_req.pickup_latitude, v_req.pickup_longitude, v_lat, v_lng);
  if v_km > v_req.dispatch_ring_km + 0.2 then
    raise exception 'Esta solicitud no está en tu radio actual.';
  end if;
  return new;
end
$$;

-- 3) Lista de solicitudes disponibles del conductor.
create or replace function public.available_ride_requests_for_driver()
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid(); v_result jsonb;
  v_scheduled_before integer := 30; v_visible_seconds integer := 180; v_max_visible integer := 20; v_radius numeric := 15;
  v_lat numeric; v_lng numeric; v_zone_id uuid; v_audit boolean := false; v_limit integer := 20;
  v_exempt boolean := false;
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  if not (
    public.driver_work_permission_allowed(v_uid,'ride',public.admin_user_runtime_environment(v_uid))
    or public.driver_work_permission_allowed(v_uid,'parcel',public.admin_user_runtime_environment(v_uid))
  ) then return '[]'::jsonb; end if;
  if not public.is_approved_online_driver(v_uid) then return '[]'::jsonb; end if;
  select coalesce(scheduled_publish_before_minutes,30), coalesce(request_visible_seconds,180), coalesce(max_visible_requests_driver,20), coalesce(max_driver_request_radius_km,15)
    into v_scheduled_before, v_visible_seconds, v_max_visible, v_radius from public.app_settings where id=true;
  select exists(select 1 from public.audit_test_group_members m join public.audit_test_groups g on g.id=m.group_id where m.user_id=v_uid and m.enabled=true and g.active=true) into v_audit;
  select exists(select 1 from public.driver_distance_exemptions x where x.user_id=v_uid) into v_exempt;
  v_limit := case when v_audit then 250 else least(greatest(v_max_visible,1),100) end;
  select latitude, longitude, zone_id into v_lat, v_lng, v_zone_id from public.driver_profiles where id=v_uid limit 1;
  if v_zone_id is null or not public.driver_subscription_allows_dispatch(v_uid) then return '[]'::jsonb; end if;
  if v_lat is null or v_lng is null then return '[]'::jsonb; end if;
  select coalesce(
    jsonb_agg((to_jsonb(x) - 'parcel_sender_name' - 'parcel_sender_phone' - 'parcel_recipient_name' - 'parcel_recipient_phone' - 'parcel_photo_paths')
      order by x.pickup_distance_sort asc, x.created_at asc), '[]'::jsonb)
  into v_result
  from (
    select r.*,
      public.geo_distance_km(v_lat,v_lng,r.pickup_latitude,r.pickup_longitude) as pickup_distance_sort,
      (select a.expires_at from public.ride_dispatch_attempts a where a.ride_request_id=r.id and a.driver_id=v_uid and a.status='pending' and a.expires_at>now() limit 1) as fixed_attempt_expires_at
    from public.ride_requests r
    where r.status in ('searching','offers_received')
      and r.expires_at > now()
      and r.passenger_id <> v_uid
      and r.zone_id = v_zone_id
      and public.same_operational_scope(r.passenger_id,v_uid)
      and (r.service_mode <> 'parcel' or public.parcel_driver_can_carry(v_uid,r.id))
      and public.driver_vehicle_supports_ride(v_uid,r.id)
      and (r.dispatch_style = 'bidding'
           or exists(select 1 from public.ride_dispatch_attempts a where a.ride_request_id=r.id and a.driver_id=v_uid and a.status='pending' and a.expires_at>now()))
      and (r.scheduled_for is null or r.scheduled_for <= now()+make_interval(mins=>least(greatest(v_scheduled_before,5),1440)))
      and (r.scheduled_for is not null or r.dispatch_ring_km is not null or r.dispatch_style = 'sequential'
           or r.created_at > now()-make_interval(secs=>least(greatest(v_visible_seconds,30),1800)))
      and exists(select 1 from public.zone_service_catalog zs where zs.zone_id=v_zone_id and zs.service_key=r.category and zs.enabled=true and zs.driver_visible=true)
      and case when r.service_mode='parcel' then
        public.driver_work_permission_allowed(v_uid,'parcel',public.admin_user_runtime_environment(v_uid))
        and public.express_parcel_zone_available(v_zone_id,r.channel,'driver')
      else public.driver_work_permission_allowed(v_uid,'ride',public.admin_user_runtime_environment(v_uid)) end
      and r.pickup_latitude is not null and r.pickup_longitude is not null
      and (v_exempt or public.geo_distance_km(v_lat,v_lng,r.pickup_latitude,r.pickup_longitude) <= least(greatest(coalesce(r.dispatch_ring_km, v_radius),1),100))
    order by pickup_distance_sort asc, r.created_at asc
    limit v_limit
  ) x;
  return v_result;
end $$;

insert into public.driver_distance_exemptions(user_id, note)
select u.id, 'Cuenta de soporte del propietario: sin límite de distancia para recibir solicitudes'
from auth.users u where u.id = '8e6c652c-3fb3-4a24-9809-a2cc500bbe5a' and u.email = 'expressdelivery.soporte@gmail.com'
on conflict (user_id) do nothing;
