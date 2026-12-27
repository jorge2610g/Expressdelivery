-- Los disparadores que la fase B toca o que un viaje sin destino atraviesa.
create trigger ride_requests_validate_payment_method before insert or update of payment_method, zone_id, channel
  on public.ride_requests for each row execute function public.validate_ride_payment_method();
create trigger trip_integrity_on_complete after update of status on public.trips for each row
  when (new.status = 'completed' and old.status is distinct from 'completed')
  execute function public.trip_integrity_on_complete();
