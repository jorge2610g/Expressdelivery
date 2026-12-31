-- Aviso de seguimiento del viaje: fuera de Chile siempre decía «Bs» y usaba la hora de La Paz.
-- Ahora usa la moneda del viaje y la hora de su ciudad. Bolivia y Chile quedan igual.
create or replace function public.trip_tracking_money(p_amount numeric, p_currency text)
returns text
language sql
immutable
set search_path to 'public'
as $function$
  select case
    when p_amount is null or p_amount <= 0 then ''
    when upper(coalesce(p_currency, '')) = 'CLP' then
      '$ ' || regexp_replace(round(p_amount)::bigint::text, '(\d)(?=(\d{3})+$)', '\1.', 'g')
    else (case when upper(coalesce(p_currency, '')) in ('', 'BOB') then 'Bs ' else upper(p_currency) || ' ' end)
      || (case when p_amount = trunc(p_amount) then trunc(p_amount)::bigint::text
               else to_char(p_amount, 'FM999999990.00') end)
  end
$function$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.trip_tracking_payload(uuid)'::regprocedure);
  v_old text := 'v_tz := case when';
  v_new text := 'v_tz := coalesce((select z.timezone from public.service_zones z where z.id = v_ride.zone_id), case when';
  v_end_old text := 'else ''America/La_Paz'' end;';
  v_end_new text := 'else ''America/La_Paz'' end);';
begin
  if position('z.timezone' in v_def) > 0 then return; end if;
  if (length(v_def) - length(replace(v_def, v_old, ''))) <> length(v_old)
     or (length(v_def) - length(replace(v_def, v_end_old, ''))) <> length(v_end_old) then
    raise exception 'trip_tracking_payload cambió: revisar la migración';
  end if;
  execute replace(replace(v_def, v_old, v_new), v_end_old, v_end_new);
end $patch$;
