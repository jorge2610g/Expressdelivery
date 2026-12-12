-- Reserva de viajes programados: solo el servidor asigna o libera al conductor reservado.
--
-- Problema: la cuenta del pasajero (rol authenticated) tiene INSERT/UPDATE sobre toda
-- la tabla ride_requests y las políticas solo comprueban passenger_id = auth.uid().
-- Así un pasajero podía escribir reserved_driver_id en su propia solicitud programada y
-- activate_scheduled_reservations_v1 le creaba el viaje a ese conductor sin que aceptara.
--
-- Arreglo: un disparador BEFORE que corre primero (nombre "a000_") y, cuando quien escribe
-- es la app (authenticated o anon), descarta los campos de reserva que mande el cliente:
--   * INSERT: reserved_driver_id, reserved_at y scheduled_published_at quedan en null
--     (mark_scheduled_ride_published, que corre después, pone scheduled_published_at
--     cuando corresponde).
--   * UPDATE: se conservan los valores que ya tenía la fila.
-- Las funciones del servidor que manejan la reserva son SECURITY DEFINER (dueño postgres),
-- así que dentro de ellas current_user no es authenticated y siguen funcionando igual.
-- service_role (Edge Functions) tampoco se ve afectado. No cambia ningún interruptor.

create or replace function public.guard_ride_reservation_fields()
returns trigger
language plpgsql
set search_path to ''
as $function$
begin
  if current_user not in ('authenticated', 'anon') then
    return new;
  end if;
  if tg_op = 'INSERT' then
    new.reserved_driver_id := null;
    new.reserved_at := null;
    new.scheduled_published_at := null;
  else
    new.reserved_driver_id := old.reserved_driver_id;
    new.reserved_at := old.reserved_at;
    new.scheduled_published_at := old.scheduled_published_at;
  end if;
  return new;
end;
$function$;

revoke all on function public.guard_ride_reservation_fields() from public, anon, authenticated;

drop trigger if exists a000_guard_ride_reservation_fields on public.ride_requests;
create trigger a000_guard_ride_reservation_fields
  before insert or update on public.ride_requests
  for each row execute function public.guard_ride_reservation_fields();
