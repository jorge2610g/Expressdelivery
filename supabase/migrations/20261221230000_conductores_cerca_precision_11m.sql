-- «Cerca de ti»: la posición de los conductores en línea pasa de 3 a 4 decimales
-- (de unos 110 m a unos 11 m), para que se vean sobre la calle. Decisión del
-- propietario, 2026-12-21 (D23). Es la definición vigente; solo cambia el redondeo.
-- Sigue sin entregar identificador, nombre ni datos del conductor.

create or replace function public.nearby_online_driver_markers(
  p_lat numeric,
  p_lng numeric,
  p_radius_km numeric default 5,
  p_vehicle_type text default null::text
)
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

  select exists(
    select 1
    from public.audit_test_group_members m
    join public.audit_test_groups g on g.id=m.group_id
    where m.user_id=v_uid and m.enabled=true and g.active=true
  ) into v_audit;
  if v_audit then v_limit:=250; end if;

  with candidates as(
    select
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
    order by distance_km
    limit v_limit
  ) q;

  return v_result;
end;
$function$;

revoke all on function public.nearby_online_driver_markers(numeric,numeric,numeric,text) from public, anon;
grant execute on function public.nearby_online_driver_markers(numeric,numeric,numeric,text) to authenticated, service_role;
