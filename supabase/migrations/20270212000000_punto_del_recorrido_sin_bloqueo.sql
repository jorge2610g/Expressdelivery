-- El punto del recorrido ya no espera a un viaje bloqueado.
-- Al liberar, cancelar o avanzar un viaje, el servidor bloquea la fila de trips y luego
-- actualiza driver_profiles. Si a la vez el teléfono enviaba su ubicación (ya con la fila
-- de driver_profiles tomada), la clave foránea de trip_location_points pedía la del viaje
-- y las dos transacciones se quedaban esperándose (deadlock).

create or replace function public.record_driver_trip_point()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_trip uuid; v_status text; v_last timestamptz;
begin
  begin
    if new.latitude is null or new.longitude is null then return new; end if;
    select t.id, t.status into v_trip, v_status
      from public.trips t
     where t.driver_id = new.id
       and t.status not in ('completed','cancelled')
     order by t.created_at desc limit 1;
    if v_trip is null then return new; end if;
    select max(recorded_at) into v_last from public.trip_location_points where trip_id = v_trip;
    if v_last is not null and v_last > now() - interval '3 seconds' then return new; end if;
    -- Si otra operación tiene bloqueado el viaje, no se espera: se pierde solo este punto
    -- del recorrido y el siguiente llega en segundos.
    perform 1 from public.trips where id = v_trip for key share skip locked;
    if not found then return new; end if;
    insert into public.trip_location_points(trip_id, driver_id, trip_status, latitude, longitude, heading_degrees)
    values (v_trip, new.id, v_status, new.latitude, new.longitude, new.heading_degrees);
  exception when others then
    null; -- guardar el recorrido nunca debe bloquear la ubicación del conductor
  end;
  return new;
end $function$;
revoke all on function public.record_driver_trip_point() from public, anon, authenticated;
