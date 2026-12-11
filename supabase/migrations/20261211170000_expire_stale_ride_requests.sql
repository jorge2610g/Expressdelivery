-- Solicitudes vencidas que se quedaban en «searching»/«offers_received» (p. ej. una del 16/11 en Producción)
-- seguían apareciendo como activas en el panel aunque los conductores ya no podían aceptarlas.
-- Se cierran con un trabajo cada minuto (2 min de margen sobre el vencimiento; la app del pasajero cierra a los 30 s).
create or replace function public.expire_stale_ride_requests_v1()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_count integer;
begin
  update public.driver_offers o set status = 'declined'
   where o.status = 'pending'
     and exists (select 1 from public.ride_requests r
                  where r.id = o.ride_request_id and r.status in ('searching','offers_received')
                    and r.expires_at <= now() - interval '2 minutes' and r.reserved_driver_id is null);
  update public.ride_dispatch_attempts a set status = 'cancelled', responded_at = now()
   where a.status = 'pending'
     and exists (select 1 from public.ride_requests r
                  where r.id = a.ride_request_id and r.status in ('searching','offers_received')
                    and r.expires_at <= now() - interval '2 minutes' and r.reserved_driver_id is null);
  update public.ride_requests
     set status = 'cancelled', cancellation_reason = coalesce(cancellation_reason, 'Tiempo de búsqueda vencido'), updated_at = now()
   where status in ('searching','offers_received')
     and expires_at <= now() - interval '2 minutes'
     and reserved_driver_id is null;
  get diagnostics v_count = row_count;
  return v_count;
end; $function$;
revoke all on function public.expire_stale_ride_requests_v1() from public, anon, authenticated;

do $$
begin
  if not exists (select 1 from cron.job where jobname = 'expire-stale-ride-requests') then
    perform cron.schedule('expire-stale-ride-requests', '* * * * *', 'select public.expire_stale_ride_requests_v1()');
  end if;
end $$;
select public.expire_stale_ride_requests_v1();
