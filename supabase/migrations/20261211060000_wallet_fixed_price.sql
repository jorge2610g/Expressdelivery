-- Viajes pagados con la Billetera Express = precio fijo (orden del propietario, 2026-12-11).
--
-- La billetera es una compensación que carga Express (el pasajero no la recarga). En modo oferta el
-- conductor podía cobrar más de lo que el pasajero tenía y el cobro quedaba pendiente. Con precio
-- fijo la tarifa la calcula el servidor (como en los cupones y en las zonas de precio fijo), el
-- despacho es secuencial y la revisión de saldo (wallet_balance_check_enabled) compara contra esa
-- misma tarifa.
--
-- Interruptor por alcance (entorno + país + zona): wallet_fixed_price_enabled.
-- Nace ENCENDIDO solo en Prueba; en Producción apagado (sin regla = apagado) hasta orden del propietario.
-- Si el saldo no alcanza para la tarifa fija pero hay saldo, y el pago mixto está encendido en la zona
-- (mixed_wallet_payment_enabled), el viaje se convierte en pago mixto: la billetera cubre lo que tiene y el
-- resto se paga al conductor en efectivo. Si la billetera cubre todo, el conductor ve «no cobrar».
-- No aplica a envíos, viajes adicionales, viajes programados ni viajes con cupón.

create or replace function public.feature_switch_scoped_keys_v1()
returns text[]
language sql
immutable
as $function$
  select array[
    'coupon_sequential_dispatch_enabled','coupons_window_enforced',
    'driver_floating_offer_enabled','driver_zone_policy_enabled',
    'passenger_available_coupons_enabled',
    'simulated_drivers_move_enabled','auto_trip_messages_enabled',
    'driver_phone_test_enabled','extra_moto_trips_enabled',
    'motocar_coming_soon_enabled','auto_coming_soon_enabled','driver_in_app_navigation_enabled',
    'whatsapp_verification_enabled','whatsapp_verification_critical_enabled',
    'driver_vector_map_test_enabled','luxand_face_pilot_enabled',
    'doc_review_shadow_enabled','doc_review_enforce_enabled',
    'auto_approval_shadow_enabled','auto_approval_real_enabled',
    'passenger_identity_verification_enabled','rain_surcharge_enabled','rain_simulation_iquique_enabled',
    'didit_id_reader_enabled','zego_calls_enabled',
    'call_normal_enabled','call_whatsapp_enabled',
    'mixed_wallet_payment_enabled','gift_coupons_bulk_enabled',
    'wallet_balance_check_enabled','wallet_fixed_price_enabled'
  ]
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('wallet_fixed_price_enabled', 'preview', true)
on conflict do nothing;

create or replace function public.apply_wallet_fixed_price()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_quote jsonb;
  v_increment numeric;
  v_fare numeric;
  v_country text;
  v_available numeric;
begin
  if coalesce(new.payment_method, '') <> 'wallet'
     or new.service_mode = 'parcel'
     or coalesce(new.extra_trip, false)
     or new.scheduled_for is not null
     or new.benefit_coupon_code is not null
     or new.zone_id is null then
    return new;
  end if;
  if not public.feature_switch_enabled_v1('wallet_fixed_price_enabled', new.passenger_id, new.zone_id, new.channel) then
    return new;
  end if;
  if new.special_fare_zone_id is null then
    if new.pickup_latitude is null or new.pickup_longitude is null
       or coalesce(new.route_distance_km, 0) <= 0 then
      raise exception 'Faltan los datos de la ruta para calcular el precio fijo';
    end if;
    v_quote := public.dynamic_pricing_quote_internal(
      new.category, new.route_distance_km, coalesce(new.route_duration_minutes, 0),
      new.pickup_latitude, new.pickup_longitude, new.channel);
    v_increment := public.fare_rounding_increment(
      coalesce(v_quote->>'currency', new.currency), new.channel);
    v_fare := public.fare_round_value(
      coalesce((v_quote->>'minimum_allowed_fare')::numeric,
               (v_quote->>'amount')::numeric), v_increment);
    if v_fare is null or v_fare <= 0 then
      raise exception 'No se pudo calcular el precio fijo';
    end if;
    new.proposed_fare := v_fare;
    new.base_fare := v_fare;
    new.currency := coalesce(v_quote->>'currency', new.currency);
    new.fare_rounding_increment := v_increment;
    new.demand_multiplier := coalesce((v_quote->>'demand_multiplier')::numeric, 1);
    new.demand_level := coalesce(v_quote->>'demand_level', 'normal');
  end if;
  new.pricing_mode := 'fixed';
  new.dispatch_style := 'sequential';

  -- Saldo menor que la tarifa fija: se paga lo que alcance con billetera y el resto en efectivo.
  select z.country_code into v_country from public.service_zones z where z.id = new.zone_id;
  if v_country is not null
     and public.feature_switch_enabled_v1('mixed_wallet_payment_enabled', new.passenger_id, new.zone_id, new.channel) then
    v_available := greatest(public.wallet_free_balance_v1(new.passenger_id, v_country, new.channel), 0);
    if v_available > 0 and v_available < coalesce(new.proposed_fare, 0) then
      new.payment_method := 'cash';
      new.wallet_apply_requested := true;
    end if;
  end if;
  return new;
end;
$$;
revoke all on function public.apply_wallet_fixed_price() from public, anon, authenticated;
drop trigger if exists zy_wallet_fixed_price on public.ride_requests;
create trigger zy_wallet_fixed_price before insert on public.ride_requests
  for each row execute function public.apply_wallet_fixed_price();

-- La app pregunta aquí si este viaje con billetera será de precio fijo.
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
  v_fixed boolean := false;
  v_mixed boolean := false;
begin
  if v_uid is null then return jsonb_build_object('enabled', false); end if;
  v_channel := public.feature_switch_env_v1(v_uid);
  if p_zone is not null and exists (select 1 from public.service_zones z where z.id = p_zone and z.active) then
    v_zone := p_zone;
  else
    v_zone := public.feature_switch_zone_v1(v_uid);
  end if;
  if v_zone is not null then
    v_fixed := public.feature_switch_enabled_v1('wallet_fixed_price_enabled', v_uid, v_zone, v_channel);
  end if;
  if v_zone is null
     or not public.feature_switch_enabled_v1('wallet_balance_check_enabled', v_uid, v_zone, v_channel) then
    return jsonb_build_object('enabled', false, 'fixed_price', v_fixed);
  end if;
  select z.country_code, z.currency_code into v_country, v_currency
    from public.service_zones z where z.id = v_zone;
  if v_country is null then return jsonb_build_object('enabled', false, 'fixed_price', v_fixed); end if;
  v_available := greatest(public.wallet_free_balance_v1(v_uid, v_country, v_channel), 0);
  v_mixed := v_fixed and v_available > 0
    and public.feature_switch_enabled_v1('mixed_wallet_payment_enabled', v_uid, v_zone, v_channel);
  return jsonb_build_object(
    'enabled', true,
    'fixed_price', v_fixed,
    'mixed', v_mixed,
    'available', v_available,
    'currency', v_currency,
    'sufficient', case when p_fare is null then v_available > 0
                       else v_available >= greatest(p_fare, 0) end
  );
end;
$$;
revoke all on function public.passenger_wallet_balance_v1(numeric, uuid) from public, anon;
grant execute on function public.passenger_wallet_balance_v1(numeric, uuid) to authenticated;
