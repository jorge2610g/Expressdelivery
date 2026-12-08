-- Panel: estado de la lluvia (lectura). Solo muestra lo que ya existe: el último
-- dato del clima, si el adicional por lluvia está encendido en Prueba y Producción
-- y si hoy se cobraría. No cambia tarifas ni interruptores.
create or replace function public.admin_rain_status_v1()
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_context jsonb;
  w record;
  s record;
  v_age numeric;
  v_stale boolean;
  v_rules jsonb;
begin
  if auth.uid() is null or not public.is_admin() then raise exception 'No autorizado'; end if;
  v_context := public.admin_access_context();
  if coalesce(v_context->>'role','') not in ('super_admin','zone_monitor') then
    raise exception 'Requiere rol administrativo central';
  end if;

  select * into w from public.weather_status where id = true;
  select rain_surcharge_per_km, rain_surcharge_max into s from public.app_settings where id = true;

  v_age := case when w.checked_at is null then null
                else round(extract(epoch from (now() - w.checked_at)) / 60.0, 1) end;
  v_stale := w.checked_at is null or w.checked_at < now() - interval '30 minutes';

  select coalesce(jsonb_agg(jsonb_build_object(
           'key', f.switch_key, 'environment', f.environment,
           'country_code', f.country_code, 'zone_id', f.zone_id,
           'zone_name', z.name, 'enabled', f.enabled)
         order by f.switch_key, f.environment), '[]'::jsonb)
    into v_rules
    from public.feature_switch_scopes f
    left join public.service_zones z on z.id = f.zone_id
   where f.switch_key in ('rain_surcharge_enabled', 'rain_simulation_iquique_enabled');

  return jsonb_build_object(
    'weather', jsonb_build_object(
      'raining_now', coalesce(w.raining_now, false),
      'rain_soon', coalesce(w.rain_soon, false),
      'precipitation_mm', w.precipitation_mm,
      'checked_at', w.checked_at,
      'age_minutes', v_age,
      'stale', v_stale,
      'source', w.source),
    'surcharge_per_km', s.rain_surcharge_per_km,
    'surcharge_max', s.rain_surcharge_max,
    'rules', v_rules,
    'charging_now_if_enabled', (coalesce(w.raining_now, false) and not v_stale));
end;
$function$;

revoke all on function public.admin_rain_status_v1() from public, anon;
grant execute on function public.admin_rain_status_v1() to authenticated;
