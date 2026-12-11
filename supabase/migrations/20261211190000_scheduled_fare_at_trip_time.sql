-- La tarifa de un viaje programado se calcula con la hora del viaje, no con la hora de ahora.
-- (Antes, programar de madrugada un viaje para las 15:00 cobraba la tarifa nocturna.)
--
-- * fare_quote_at_v1(): hora con la que se busca la tarifa por horario; usa la hora del viaje si el
--   llamador la fijó (app.fare_at) y, si no, now().
-- * quote_service_fare_for_location_base usa fare_quote_at_v1() en vez de now().
-- * Triggers de ride_requests: al insertar/actualizar fijan app.fare_at = scheduled_for para que todos los
--   cálculos del servidor (precio fijo, billetera, cupón, mínimo recomendado) usen la misma hora que la app.
-- * quote_service_fare_for_location_at_v1(..., p_at): cotización de la app para una hora programada.
-- Los viajes no programados no cambian. No toca demanda dinámica ni recargo de lluvia (siguen siendo de «ahora»).

create or replace function public.fare_quote_at_v1()
returns timestamptz
language sql
stable
as $function$
  select coalesce(nullif(current_setting('app.fare_at', true), '')::timestamptz, now());
$function$;

do $$
declare v_def text; v_new text;
begin
  select pg_get_functiondef('public.quote_service_fare_for_location_base(text,numeric,numeric,numeric,numeric,numeric,numeric,text)'::regprocedure)
    into v_def;
  v_new := replace(v_def, 'v_zone_id, now(), p_price_mode', 'v_zone_id, public.fare_quote_at_v1(), p_price_mode');
  if v_new = v_def then raise exception 'No se encontró la llamada a effective_fare_rule_at con now()'; end if;
  execute v_new;
end $$;

create or replace function public.quote_service_fare_for_location_at_v1(
  p_service_key text, p_distance_km numeric, p_duration_minutes numeric, p_lat numeric, p_lng numeric,
  p_dest_lat numeric default null, p_dest_lng numeric default null, p_price_mode text default 'offer',
  p_at timestamptz default null)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare v_out jsonb;
begin
  if auth.uid() is null then raise exception 'No autenticado'; end if;
  perform set_config('app.fare_at', coalesce(p_at::text, ''), true);
  v_out := public.quote_service_fare_for_location(
    p_service_key, p_distance_km, p_duration_minutes, p_lat, p_lng, p_dest_lat, p_dest_lng, p_price_mode);
  perform set_config('app.fare_at', '', true);
  return v_out;
exception when others then
  perform set_config('app.fare_at', '', true);
  raise;
end $function$;
revoke all on function public.quote_service_fare_for_location_at_v1(text,numeric,numeric,numeric,numeric,numeric,numeric,text,timestamptz) from public, anon;
grant execute on function public.quote_service_fare_for_location_at_v1(text,numeric,numeric,numeric,numeric,numeric,numeric,text,timestamptz) to authenticated;

create or replace function public.set_ride_fare_at()
returns trigger
language plpgsql
as $function$
begin
  perform set_config('app.fare_at', coalesce(new.scheduled_for::text, ''), true);
  return new;
end $function$;

create or replace function public.clear_ride_fare_at()
returns trigger
language plpgsql
as $function$
begin
  perform set_config('app.fare_at', '', true);
  return null;
end $function$;

drop trigger if exists a00_set_fare_at on public.ride_requests;
create trigger a00_set_fare_at
  before insert or update of category, pickup_latitude, pickup_longitude, route_distance_km, route_duration_minutes, proposed_fare, channel, scheduled_for
  on public.ride_requests for each row execute function public.set_ride_fare_at();

drop trigger if exists zzzzzzzzz_clear_fare_at on public.ride_requests;
create trigger zzzzzzzzz_clear_fare_at
  after insert or update of category, pickup_latitude, pickup_longitude, route_distance_km, route_duration_minutes, proposed_fare, channel, scheduled_for
  on public.ride_requests for each row execute function public.clear_ride_fare_at();
