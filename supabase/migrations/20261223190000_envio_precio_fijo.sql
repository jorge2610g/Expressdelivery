-- Envíos con precio fijo de verdad (orden del propietario, 2026-12-22).
-- Antes, el servidor pasaba a «ofertado» todo envío pedido por un cliente, aunque la app mostrara
-- precio fijo. Ahora se respeta el modo de la ciudad (`parcel`): el servidor calcula el monto y
-- busca conductor uno a uno, igual que en un viaje. Las ciudades en «ofertado» no cambian.

CREATE OR REPLACE FUNCTION public.apply_service_fixed_price()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_mode text; v_quote jsonb; v_offer jsonb; v_increment numeric; v_fare numeric;
begin
  if new.merchant_courier then
    return new;
  end if;
  if new.zone_id is null then
    if new.pricing_mode = 'fixed' then new.pricing_mode := 'offer'; end if;
    return new;
  end if;
  if new.service_mode = 'parcel' then
    -- Un envío es de precio fijo si la ciudad lo tiene así, o si tiene los dos y el cliente eligió fijo.
    select zs.price_mode into v_mode from public.zone_service_catalog zs
     where zs.zone_id = new.zone_id and zs.service_key = 'parcel';
    v_mode := coalesce(v_mode, 'offer');
    if v_mode = 'offer' or (v_mode = 'both' and coalesce(new.pricing_mode, 'offer') <> 'fixed') then
      new.pricing_mode := 'offer';
      return new;
    end if;
    if new.pickup_latitude is null or new.pickup_longitude is null or coalesce(new.route_distance_km, 0) <= 0 then
      raise exception 'Faltan los datos de la ruta para calcular el precio fijo';
    end if;
    -- Misma tarifa que la cotización: la del tipo de vehículo si existe; si no, la general de envíos.
    v_quote := public.dynamic_pricing_quote_internal(
      case when exists (select 1 from public.fare_rules f
             where f.scope_type = 'zone_service' and f.zone_id = new.zone_id and f.active
               and f.service_key = 'parcel_' || coalesce(new.parcel_kind, ''))
        then 'parcel_' || new.parcel_kind else 'parcel' end,
      new.route_distance_km, coalesce(new.route_duration_minutes, 0),
      new.pickup_latitude, new.pickup_longitude, new.channel, new.destination_latitude, new.destination_longitude, 'fixed');
    v_increment := public.fare_rounding_increment(coalesce(v_quote->>'currency', new.currency), new.channel);
    v_fare := public.fare_round_value(coalesce((v_quote->>'minimum_allowed_fare')::numeric, (v_quote->>'amount')::numeric), v_increment);
    if v_fare is null or v_fare <= 0 then raise exception 'No se pudo calcular el precio fijo'; end if;
    new.proposed_fare := v_fare; new.base_fare := v_fare; new.pricing_mode := 'fixed'; new.dispatch_style := 'sequential';
    new.currency := coalesce(v_quote->>'currency', new.currency); new.fare_rounding_increment := v_increment;
    new.demand_multiplier := coalesce((v_quote->>'demand_multiplier')::numeric, 1);
    new.demand_level := coalesce(v_quote->>'demand_level', 'normal');
    return new;
  end if;
  select zs.price_mode into v_mode from public.zone_service_catalog zs where zs.zone_id = new.zone_id and zs.service_key = new.category;

  v_mode := coalesce(v_mode, 'offer');
  if new.whatsapp_preview_confirmed_fare is not null then
    if new.channel is distinct from 'preview'
       or new.passenger_id is distinct from public.whatsapp_chat_private_effective_passenger()
       or new.category is distinct from 'motorcycle'
       or new.service_mode is distinct from 'taxi'
       or new.status is distinct from 'searching'
       or new.payment_method is distinct from 'cash'
       or new.pricing_mode is distinct from 'fixed'
       or new.currency is distinct from 'CLP'
       or coalesce(new.wallet_apply_requested, false)
       or coalesce(new.extra_trip, false)
       or new.benefit_coupon_code is not null then
      raise exception 'Solicitud WhatsApp fuera del piloto de precio fijo';
    end if;
    v_quote := public.quote_whatsapp_preview_fixed_v1(
      new.route_distance_km, new.route_duration_minutes,
      new.pickup_latitude, new.pickup_longitude,
      new.destination_latitude, new.destination_longitude);
    if new.whatsapp_preview_confirmed_fare is distinct from (v_quote->>'amount')::numeric then
      raise exception 'La tarifa fija cambió. Revísala antes de confirmar.';
    end if;
    v_mode := 'fixed';
  end if;

  if v_mode = 'offer' or (v_mode = 'both' and coalesce(new.pricing_mode,'offer') <> 'fixed') then
    new.pricing_mode := 'offer';
    return new;
  end if;
  if new.pickup_latitude is null or new.pickup_longitude is null or coalesce(new.route_distance_km, 0) <= 0 then
    raise exception 'Faltan los datos de la ruta para calcular el precio fijo';
  end if;
  v_quote := public.dynamic_pricing_quote_internal(new.category, new.route_distance_km, coalesce(new.route_duration_minutes, 0),
    new.pickup_latitude, new.pickup_longitude, new.channel, new.destination_latitude, new.destination_longitude, 'fixed');
  v_increment := public.fare_rounding_increment(coalesce(v_quote->>'currency', new.currency), new.channel);
  v_fare := public.fare_round_value(coalesce((v_quote->>'minimum_allowed_fare')::numeric, (v_quote->>'amount')::numeric), v_increment);
  if v_fare is null or v_fare <= 0 then raise exception 'No se pudo calcular el precio fijo'; end if;
  -- Las apps instaladas calculan el cupón sobre la tarifa base del ofertado. Si esa es la que
  -- vio el pasajero, se le respeta: no paga más de lo que confirmó, ni menos que esa base.
  if new.benefit_coupon_code is not null and coalesce(new.proposed_fare, 0) > 0 and new.proposed_fare < v_fare then
    v_offer := public.dynamic_pricing_quote_internal(new.category, new.route_distance_km, coalesce(new.route_duration_minutes, 0),
      new.pickup_latitude, new.pickup_longitude, new.channel, new.destination_latitude, new.destination_longitude, 'offer');
    v_fare := least(v_fare, greatest(
      public.fare_round_value(new.proposed_fare, v_increment),
      coalesce(public.fare_round_value((v_offer->>'minimum_allowed_fare')::numeric, v_increment), v_fare)));
  end if;
  new.proposed_fare := v_fare; new.base_fare := v_fare; new.pricing_mode := 'fixed'; new.dispatch_style := 'sequential';
  new.currency := coalesce(v_quote->>'currency', new.currency); new.fare_rounding_increment := v_increment;
  new.demand_multiplier := coalesce((v_quote->>'demand_multiplier')::numeric, 1);
  new.demand_level := coalesce(v_quote->>'demand_level', 'normal');
  return new;
end; $function$;
