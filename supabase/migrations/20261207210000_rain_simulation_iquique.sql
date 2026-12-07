-- Prueba: lluvia simulada en Iquique solo para cuentas de Prueba. Interruptor propio, APAGADO por defecto.
-- Mientras esté encendido (y el adicional por lluvia también), un viaje de una cuenta de Prueba cuyo punto de
-- recogida esté a menos de 40 km de Iquique lleva el adicional como si lloviera. Producción no se toca.
alter table public.app_settings
  add column if not exists rain_simulation_iquique_enabled boolean not null default false;

do $do$
declare v_keys text[]; v_sql text;
begin
  v_keys := public.app_feature_switch_keys_v1();
  select array(select distinct k from unnest(v_keys || array['rain_simulation_iquique_enabled']) k order by k)
    into v_keys;
  v_sql := 'create or replace function public.app_feature_switch_keys_v1() returns text[] '
        || 'language sql immutable as $f$ select ' || quote_literal(v_keys::text) || '::text[] $f$';
  execute v_sql;
end $do$;

create or replace function public.rain_simulation_iquique_near_v1(p_lat numeric, p_lng numeric)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select p_lat is not null and p_lng is not null
    and coalesce((select s.rain_simulation_iquique_enabled from public.app_settings s where s.id = true), false)
    and 6371000 * 2 * asin(sqrt(
          power(sin(radians((p_lat - (-20.2141)) / 2)), 2)
        + cos(radians(-20.2141)) * cos(radians(p_lat::double precision))
          * power(sin(radians((p_lng - (-70.1524)) / 2)), 2))) <= 40000;
$$;
revoke all on function public.rain_simulation_iquique_near_v1(numeric, numeric) from public, anon, authenticated;
grant execute on function public.rain_simulation_iquique_near_v1(numeric, numeric) to service_role;

-- Para el aviso en la app: ¿esta cuenta (de Prueba) está en Iquique con la simulación encendida?
create or replace function public.rain_simulation_iquique_v1(p_lat numeric, p_lng numeric)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select public.rain_surcharge_account_ok_v1(auth.uid())
    and public.rain_simulation_iquique_near_v1(p_lat, p_lng);
$$;
revoke all on function public.rain_simulation_iquique_v1(numeric, numeric) from public, anon;
grant execute on function public.rain_simulation_iquique_v1(numeric, numeric) to authenticated, service_role;

-- El monto: Iquique simulado (solo se llama para cuentas de Prueba) o lluvia real cerca de Trinidad.
create or replace function public.rain_surcharge_amount_v1(p_lat numeric, p_lng numeric, p_km numeric)
returns numeric
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  s record;
  w record;
  v_dist_m double precision;
begin
  if p_lat is null or p_lng is null or coalesce(p_km, 0) <= 0 then return 0; end if;
  select rain_surcharge_enabled, rain_surcharge_per_km, rain_surcharge_max
    into s from public.app_settings where id = true;
  if not found or s.rain_surcharge_enabled is not true then return 0; end if;
  if public.rain_simulation_iquique_near_v1(p_lat, p_lng) then
    return round(least(s.rain_surcharge_per_km * p_km, s.rain_surcharge_max), 2);
  end if;
  select raining_now, checked_at into w from public.weather_status where id = true;
  if not found or w.raining_now is not true or w.checked_at < now() - interval '30 minutes' then return 0; end if;
  v_dist_m := 6371000 * 2 * asin(sqrt(
      power(sin(radians((p_lat - (-14.8333)) / 2)), 2)
    + cos(radians(-14.8333)) * cos(radians(p_lat::double precision))
      * power(sin(radians((p_lng - (-64.9)) / 2)), 2)));
  if v_dist_m > 40000 then return 0; end if;
  return round(least(s.rain_surcharge_per_km * p_km, s.rain_surcharge_max), 2);
end;
$function$;
