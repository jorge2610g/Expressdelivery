-- Las cuentas de Prueba no mueven dinero real: el viaje adicional no pide QR.
create or replace function public.passenger_extra_trip_status_v1(p_amount numeric default null)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_channel text;
  v_country text;
  v_enabled boolean;
  v_max integer;
  v_active integer;
  v_available numeric := 0;
begin
  if v_uid is null then raise exception 'Inicia sesión'; end if;
  select coalesce(s.extra_moto_trips_enabled,false), coalesce(s.extra_moto_trips_max,3)
    into v_enabled, v_max from public.app_settings s where s.id = true;
  v_channel := coalesce((select b.environment from public.account_runtime_bindings b where b.user_id = v_uid), 'production');
  v_active := public.extra_trip_active_count_v1(v_uid, v_channel);
  select z.country_code into v_country
    from public.users u join public.service_zones z on z.id = u.last_zone_id where u.id = v_uid;
  if v_country is not null then
    v_available := public.extra_trip_available_balance_v1(v_uid, v_country, v_channel);
  end if;
  return jsonb_build_object(
    'enabled', coalesce(v_enabled,false),
    'max', v_max,
    'channel', v_channel,
    'active_count', v_active,
    'needs_prepay', coalesce(v_enabled,false) and v_active >= 1 and v_channel = 'production',
    'can_request_more', coalesce(v_enabled,false) and v_active < v_max,
    'available_balance', greatest(v_available, 0),
    'shortfall', case
      when p_amount is null then null
      when v_channel <> 'production' then 0
      else greatest(p_amount - greatest(v_available,0), 0) end);
end;
$$;
revoke all on function public.passenger_extra_trip_status_v1(numeric) from public, anon;
grant execute on function public.passenger_extra_trip_status_v1(numeric) to authenticated;
