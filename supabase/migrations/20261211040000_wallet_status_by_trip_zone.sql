-- El saldo de billetera que ve el pasajero se calcula con la zona del VIAJE (punto de recogida), no
-- con la última zona guardada en su cuenta: una cuenta guardada en Trinidad que pide en Iquique veía
-- «Saldo insuficiente · tienes Bs 8» en un viaje en pesos. Aplica a la revisión de saldo y al pago
-- mixto. Ya aplicada en la base (2026-12-11).

drop function if exists public.passenger_wallet_balance_v1(numeric);
create or replace function public.passenger_wallet_balance_v1(p_fare numeric default null, p_zone uuid default null)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_channel text;
  v_zone uuid;
  v_country text;
  v_currency text;
  v_available numeric;
begin
  if v_uid is null then return jsonb_build_object('enabled', false); end if;
  v_channel := public.feature_switch_env_v1(v_uid);
  if p_zone is not null and exists (select 1 from public.service_zones z where z.id = p_zone and z.active) then
    v_zone := p_zone;
  else
    v_zone := public.feature_switch_zone_v1(v_uid);
  end if;
  if v_zone is null
     or not public.feature_switch_enabled_v1('wallet_balance_check_enabled', v_uid, v_zone, v_channel) then
    return jsonb_build_object('enabled', false);
  end if;
  select z.country_code, z.currency_code into v_country, v_currency
    from public.service_zones z where z.id = v_zone;
  if v_country is null then return jsonb_build_object('enabled', false); end if;
  v_available := greatest(public.wallet_free_balance_v1(v_uid, v_country, v_channel), 0);
  return jsonb_build_object(
    'enabled', true,
    'available', v_available,
    'currency', v_currency,
    'sufficient', case when p_fare is null then v_available > 0
                       else v_available >= greatest(p_fare, 0) end
  );
end;
$$;
revoke all on function public.passenger_wallet_balance_v1(numeric, uuid) from public, anon;
grant execute on function public.passenger_wallet_balance_v1(numeric, uuid) to authenticated;

drop function if exists public.passenger_mixed_wallet_status_v1(numeric);
create or replace function public.passenger_mixed_wallet_status_v1(p_fare numeric default null, p_zone uuid default null)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_channel text;
  v_zone uuid;
  v_country text;
  v_enabled boolean;
  v_available numeric := 0;
begin
  if v_uid is null then return jsonb_build_object('enabled', false); end if;
  v_channel := public.feature_switch_env_v1(v_uid);
  if p_zone is not null and exists (select 1 from public.service_zones z where z.id = p_zone and z.active) then
    v_zone := p_zone;
  else
    v_zone := public.feature_switch_zone_v1(v_uid);
  end if;
  v_enabled := public.feature_switch_enabled_v1('mixed_wallet_payment_enabled', v_uid, v_zone, v_channel);
  if not v_enabled or v_zone is null then return jsonb_build_object('enabled', false); end if;
  select z.country_code into v_country from public.service_zones z where z.id = v_zone;
  if v_country is null then return jsonb_build_object('enabled', false); end if;
  v_available := greatest(public.extra_trip_available_balance_v1(v_uid, v_country, v_channel), 0);
  return jsonb_build_object(
    'enabled', true,
    'available', v_available,
    'apply', case when p_fare is null then v_available else least(v_available, greatest(p_fare, 0)) end
  );
end;
$$;
revoke all on function public.passenger_mixed_wallet_status_v1(numeric, uuid) from public, anon;
grant execute on function public.passenger_mixed_wallet_status_v1(numeric, uuid) to authenticated;
