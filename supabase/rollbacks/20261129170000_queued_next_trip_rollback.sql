-- Reversión de 20261129170000_queued_next_trip.
-- Restaura las funciones originales desde backup_20261129.function_defs
-- (copia tomada antes de aplicar la migración) y quita lo añadido.
-- Antes de ejecutar: cancelar o liberar reservas abiertas
--   update public.ride_requests set queued_driver_id = null, queued_trip_id = null, queued_at = null
--   where queued_driver_id is not null;

drop trigger if exists trg_promote_queued_trip on public.trips;

do $rollback$
declare r record;
begin
  for r in select definition from backup_20261129.function_defs loop
    execute r.definition;
  end loop;
end
$rollback$;

drop function if exists public.promote_queued_trip_v1();
drop function if exists public.driver_queued_offer_v1();
drop function if exists public.driver_accept_queued_dispatch_v1(uuid, text);
drop function if exists public.queued_dispatch_release_v1(uuid, text);
drop function if exists public.queued_dispatch_candidates_v1(public.ride_requests);
drop function if exists public.queued_dispatch_enabled_v1(text);

alter table public.ride_dispatch_attempts drop column if exists queued;
alter table public.ride_requests
  drop column if exists queued_driver_id,
  drop column if exists queued_trip_id,
  drop column if exists queued_at;
alter table public.app_settings
  drop constraint if exists app_settings_queued_dispatch_mode_check,
  drop column if exists queued_dispatch_mode,
  drop column if exists queued_dispatch_end_km,
  drop column if exists queued_dispatch_pickup_km,
  drop column if exists queued_dispatch_wait_minutes;
