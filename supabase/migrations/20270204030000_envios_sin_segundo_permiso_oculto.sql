-- Un conductor con «Envíos» aprobado no recibía ninguno si nadie le había dado
-- además, a mano en el panel, el tipo de envío de su vehículo. Ahora, sin nada
-- marcado para ese vehículo, vale lo que el vehículo puede llevar. Lo que el
-- panel haya marcado (encendido o apagado) se sigue respetando igual.
create or replace function public.parcel_driver_can_carry(p_driver_id uuid, p_ride_id uuid)
returns boolean
language sql
stable security definer
set search_path to 'public'
as $function$
  select exists(
    select 1
      from public.ride_requests r
      join public.driver_profiles dp
        on dp.id=p_driver_id and dp.zone_id=r.zone_id
      join public.driver_vehicles dv
        on dv.driver_id=dp.id and dv.is_active=true
      join public.driver_work_permissions wp
        on wp.driver_id=dp.id and wp.zone_id=dp.zone_id
        and wp.channel=r.channel and wp.service_key='parcel'
        and wp.status='approved'
     where r.id=p_ride_id and r.service_mode='parcel'
       and r.parcel_kind in ('moto','auto','carga')
       and public.admin_user_runtime_environment(dp.id)=r.channel
       and public.parcel_vehicle_capacity(dv.vehicle_type)
           >= public.parcel_kind_capacity(r.parcel_kind)
       and (
         exists(
           select 1 from public.driver_parcel_vehicle_grants g
            where g.driver_id=dp.id and g.vehicle_id=dv.id
              and g.zone_id=dp.zone_id and g.channel=r.channel
              and g.enabled
              and public.parcel_kind_capacity(g.parcel_kind)
                  >= public.parcel_kind_capacity(r.parcel_kind))
         or not exists(
           select 1 from public.driver_parcel_vehicle_grants g
            where g.driver_id=dp.id and g.vehicle_id=dv.id
              and g.zone_id=dp.zone_id and g.channel=r.channel)
       )
  );
$function$;
