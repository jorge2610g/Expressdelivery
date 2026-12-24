-- Punto de recogida comprobado por el servidor (CAMBIOS_PENDIENTES, punto 4). La app manda el
-- tipo de punto y, si el origen salió del GPS, la ubicación del teléfono. Solo en viajes
-- inmediatos y puntos «corner», «mid_block» o «manual» se exige estar a 250 m o menos (la app
-- permite 200; se deja margen). Sin datos (versiones instaladas, web sin ubicación, programados,
-- envíos, WhatsApp u orígenes elegidos por dirección) se acepta como antes.
-- La ubicación del teléfono no se guarda: el disparador la borra después de comprobarla.

alter table public.ride_requests
  add column if not exists pickup_point_kind text
    check (pickup_point_kind in ('corner','mid_block','manual','place')),
  add column if not exists pickup_device_latitude numeric,
  add column if not exists pickup_device_longitude numeric;

grant insert (pickup_point_kind, pickup_device_latitude, pickup_device_longitude)
  on public.ride_requests to authenticated;
grant select (pickup_point_kind, pickup_device_latitude, pickup_device_longitude)
  on public.ride_requests to authenticated;

create or replace function public.ride_pickup_near_guard_v1()
returns trigger language plpgsql security definer set search_path=public as $f$
begin
  if new.pickup_point_kind in ('corner','mid_block','manual')
     and new.scheduled_for is null
     and coalesce(new.service_mode,'taxi')<>'parcel'
     and public.geo_distance_km(
       new.pickup_device_latitude::numeric, new.pickup_device_longitude::numeric,
       new.pickup_latitude::numeric, new.pickup_longitude::numeric) > 0.25 then
    raise exception 'El punto de recogida está muy lejos de ti. Elige uno más cerca.';
  end if;
  new.pickup_device_latitude:=null;
  new.pickup_device_longitude:=null;
  return new;
end $f$;
revoke all on function public.ride_pickup_near_guard_v1() from public, anon, authenticated;

drop trigger if exists a1_ride_pickup_near on public.ride_requests;
create trigger a1_ride_pickup_near
before insert on public.ride_requests
for each row execute function public.ride_pickup_near_guard_v1();
