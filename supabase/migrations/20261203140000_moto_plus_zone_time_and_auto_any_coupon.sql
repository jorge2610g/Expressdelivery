-- 1) Moto Plus (6:00 a 18:00) con la hora de la zona de cada viaje o conductor.
--    Sin zona conocida se mantiene la hora de La Paz.
create or replace function public.moto_comfort_hours_ok_for_v1(p_zone_id uuid)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select extract(hour from (now() at time zone coalesce(
           (select z.timezone from public.service_zones z where z.id = p_zone_id),
           'America/La_Paz'))) >= 6
     and extract(hour from (now() at time zone coalesce(
           (select z.timezone from public.service_zones z where z.id = p_zone_id),
           'America/La_Paz'))) < 18;
$$;

create or replace function public.moto_comfort_window_open_for_v1(p_zone_id uuid)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select public.moto_comfort_hours_ok_for_v1(p_zone_id)
    or exists(select 1 from public.account_runtime_bindings b
              where b.user_id = auth.uid() and b.environment = 'preview');
$$;

revoke all on function public.moto_comfort_hours_ok_for_v1(uuid) from public, anon;
revoke all on function public.moto_comfort_window_open_for_v1(uuid) from public, anon;
grant execute on function public.moto_comfort_hours_ok_for_v1(uuid) to authenticated;
grant execute on function public.moto_comfort_window_open_for_v1(uuid) to authenticated;

do $mig$
declare v_def text;
begin
  -- Al pedir el viaje
  v_def := pg_get_functiondef('public.guard_moto_comfort_window()'::regprocedure);
  if position('moto_comfort_window_open_for_v1' in v_def) = 0 then
    v_def := replace(v_def, 'public.moto_comfort_window_open_v1()',
      'public.moto_comfort_window_open_for_v1(new.zone_id)');
    if position('moto_comfort_window_open_for_v1' in v_def) = 0 then
      raise exception 'No se pudo parchar guard_moto_comfort_window';
    end if;
    execute v_def;
  end if;

  -- Servicios que ve el pasajero
  v_def := pg_get_functiondef('public.app_zone_context_v2(numeric,numeric,text,text)'::regprocedure);
  if position('moto_comfort_window_open_for_v1' in v_def) = 0 then
    v_def := replace(v_def, 'public.moto_comfort_window_open_v1()',
      'public.moto_comfort_window_open_for_v1(v_zone_id)');
    if position('moto_comfort_window_open_for_v1' in v_def) = 0 then
      raise exception 'No se pudo parchar app_zone_context_v2';
    end if;
    execute v_def;
  end if;

  -- Estado del modo moto del conductor
  v_def := pg_get_functiondef('public.driver_moto_mode_status_v1()'::regprocedure);
  if position('moto_comfort_window_open_for_v1' in v_def) = 0 then
    v_def := replace(v_def, 'public.moto_comfort_window_open_v1()',
      'public.moto_comfort_window_open_for_v1(dp.zone_id)');
    if position('moto_comfort_window_open_for_v1' in v_def) = 0 then
      raise exception 'No se pudo parchar driver_moto_mode_status_v1';
    end if;
    execute v_def;
  end if;

  -- Si el conductor puede tomar Moto Plus ahora
  v_def := pg_get_functiondef('public.moto_driver_can_take_comfort(uuid)'::regprocedure);
  if position('moto_comfort_hours_ok_for_v1' in v_def) = 0 then
    v_def := replace(v_def, 'public.moto_comfort_hours_ok_v1()',
      'public.moto_comfort_hours_ok_for_v1((select dp0.zone_id from public.driver_profiles dp0 where dp0.id = p_driver_id))');
    if position('moto_comfort_hours_ok_for_v1' in v_def) = 0 then
      raise exception 'No se pudo parchar moto_driver_can_take_comfort';
    end if;
    execute v_def;
  end if;

  -- 2) Aplicación automática para cualquier cupón con «Aplicar automáticamente»,
  --    no solo los de primer viaje. Cada cupón sigue validando sus propias reglas.
  v_def := pg_get_functiondef('public.auto_first_trip_coupon_v1(text,numeric,numeric,text,numeric,text)'::regprocedure);
  if position('first_ride_only' in v_def) > 0 then
    v_def := replace(v_def,
      E'      and coalesce(p.config->>''first_ride_only'', ''false'') = ''true''\n', '');
    if position('first_ride_only' in v_def) > 0 then
      raise exception 'No se pudo parchar auto_first_trip_coupon_v1';
    end if;
    execute v_def;
  end if;
end
$mig$;
