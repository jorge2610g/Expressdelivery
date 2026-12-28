-- El mapa del pasajero mostraba motos que no pueden tomar su envío. Una sola
-- regla dice quién puede llevar envíos y la usan el despacho y el mapa.
create or replace function public.driver_carries_parcels_v1(
  p_driver_id uuid, p_zone_id uuid, p_channel text, p_kind text)
returns boolean
language sql
stable security definer
set search_path to 'public'
as $function$
  select exists(
    select 1
      from public.driver_profiles dp
      join public.driver_vehicles dv
        on dv.driver_id=dp.id and dv.is_active=true
      join public.driver_work_permissions wp
        on wp.driver_id=dp.id and wp.zone_id=dp.zone_id
        and wp.channel=p_channel and wp.service_key='parcel'
        and wp.status='approved'
     where dp.id=p_driver_id and dp.zone_id=p_zone_id
       and p_kind in ('moto','auto','carga')
       and public.admin_user_runtime_environment(dp.id)=p_channel
       and public.parcel_vehicle_capacity(dv.vehicle_type)
           >= public.parcel_kind_capacity(p_kind)
       and (
         exists(
           select 1 from public.driver_parcel_vehicle_grants g
            where g.driver_id=dp.id and g.vehicle_id=dv.id
              and g.zone_id=dp.zone_id and g.channel=p_channel
              and g.enabled
              and public.parcel_kind_capacity(g.parcel_kind)
                  >= public.parcel_kind_capacity(p_kind))
         or not exists(
           select 1 from public.driver_parcel_vehicle_grants g
            where g.driver_id=dp.id and g.vehicle_id=dv.id
              and g.zone_id=dp.zone_id and g.channel=p_channel)
       )
  );
$function$;
revoke all on function public.driver_carries_parcels_v1(uuid,uuid,text,text) from public, anon, authenticated;

create or replace function public.parcel_driver_can_carry(p_driver_id uuid, p_ride_id uuid)
returns boolean
language sql
stable security definer
set search_path to 'public'
as $function$
  select exists(
    select 1 from public.ride_requests r
     where r.id=p_ride_id and r.service_mode='parcel'
       and public.driver_carries_parcels_v1(p_driver_id,r.zone_id,r.channel,r.parcel_kind)
  );
$function$;

-- p_vehicle_type admite además «parcel», «parcel_moto», «parcel_auto» y
-- «parcel_carga». Con un envío buscando se filtra solo, también para las apps
-- que todavía no mandan ese valor.
create or replace function public.nearby_online_driver_markers(p_lat numeric, p_lng numeric, p_radius_km numeric default 5, p_vehicle_type text default null::text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_result jsonb;
  v_requested text:=nullif(lower(trim(coalesce(p_vehicle_type,''))),'');
  v_uid uuid:=auth.uid();
  v_audit boolean:=false;
  v_limit integer:=16;
  v_zone_id uuid;
  v_parcel text;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;

  if p_lat is null or p_lng is null
     or p_lat < -90 or p_lat > 90
     or p_lng < -180 or p_lng > 180 then
    raise exception 'Coordenadas inválidas';
  end if;

  v_zone_id:=public.service_zone_id_for_point(p_lat,p_lng);

  select r.parcel_kind into v_parcel
    from public.ride_requests r
   where r.passenger_id=v_uid and r.service_mode='parcel'
     and r.status in ('searching','offers_received') and r.expires_at>now()
   order by r.created_at desc limit 1;
  if v_parcel is null and v_requested in ('parcel','parcel_moto','parcel_auto','parcel_carga') then
    v_parcel:=case v_requested when 'parcel' then 'moto' else split_part(v_requested,'_',2) end;
  end if;
  if v_parcel is not null then v_requested:=null; end if;

  select exists(
    select 1
    from public.audit_test_group_members m
    join public.audit_test_groups g on g.id=m.group_id
    where m.user_id=v_uid and m.enabled=true and g.active=true
  ) into v_audit;
  if v_audit then v_limit:=250; end if;

  with candidates as(
    select
      dp.id,
      dp.zone_id,
      round(dp.latitude::numeric,4) latitude,
      round(dp.longitude::numeric,4) longitude,
      coalesce(dp.heading_degrees,0) heading_degrees,
      coalesce(
        (
          select dv.vehicle_type
          from public.driver_vehicles dv
          where dv.driver_id=dp.id and dv.is_active=true
          order by dv.updated_at desc
          limit 1
        ),
        case
          when lower(coalesce(dp.vehicle_summary,'')) like '%moto%' then 'motorcycle'
          when lower(coalesce(dp.vehicle_summary,'')) like '%xl%' then 'xl'
          else 'car'
        end
      ) vehicle_type,
      public.geo_distance_km(
        p_lat,p_lng,dp.latitude,dp.longitude
      ) distance_km
    from public.driver_profiles dp
    where dp.approval_status='approved'
      and dp.online_status='online'
      and dp.latitude is not null
      and dp.longitude is not null
      and dp.location_updated_at>=now()-interval '3 minutes'
      and public.same_operational_scope(v_uid,dp.id)
      and (v_zone_id is null or dp.zone_id is null or dp.zone_id=v_zone_id)
  )
  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'latitude',latitude,
        'longitude',longitude,
        'vehicle_type',vehicle_type,
        'heading_degrees',heading_degrees,
        'distance_km',round(distance_km::numeric,1)
      )
      order by distance_km
    ),
    '[]'::jsonb
  )
  into v_result
  from(
    select *
    from candidates
    where distance_km<=greatest(0.5,least(coalesce(p_radius_km,5),20))
      and (v_requested is null or vehicle_type=v_requested)
      and (v_parcel is null or (
        public.driver_work_service_on(id,'parcel')
        and public.driver_carries_parcels_v1(
          id,zone_id,public.admin_user_runtime_environment(v_uid),v_parcel)))
    order by distance_km
    limit v_limit
  ) q;

  return v_result;
end;
$function$;
