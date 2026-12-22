-- La billetera solo paga viajes de precio fijo (orden del propietario, 2026-12-22).
--
-- En una oferta el conductor acepta un monto y no puede quedar duda de quién paga qué: ahí no hay
-- descuento de billetera ni de cupón. Vale para el pago mixto y para pagar todo con billetera.
-- No cambia envíos, viajes adicionales (siempre van a precio fijo) ni pedidos de locales, y no toca
-- viajes ya publicados: los dos avisos corren solo al crear la solicitud.

create or replace function public.mixed_wallet_guard()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_country text;
  v_available numeric;
  v_amount numeric(12,2);
begin
  new.wallet_apply_amount := 0;
  if not coalesce(new.wallet_apply_requested, false) then return new; end if;
  new.wallet_apply_requested := false;

  if new.service_mode = 'parcel'
     or coalesce(new.extra_trip, false)
     or new.scheduled_for is not null
     or coalesce(new.payment_method, '') not in ('cash', 'driver_qr') then
    return new;
  end if;
  if new.benefit_coupon_code is not null and new.benefit_original_fare is null then
    return new;
  end if;
  if not public.feature_switch_enabled_v1('mixed_wallet_payment_enabled', new.passenger_id, new.zone_id, new.channel) then
    return new;
  end if;
  if new.pricing_mode is distinct from 'fixed' then
    raise exception 'La billetera solo se puede usar con precio fijo. Elige «Precio fijo» o apaga «Usar mi billetera».'
      using errcode = 'P0001';
  end if;

  select z.country_code into v_country from public.service_zones z where z.id = new.zone_id;
  if v_country is null then return new; end if;
  v_available := greatest(public.extra_trip_available_balance_v1(new.passenger_id, v_country, new.channel), 0);
  v_amount := round(least(v_available, greatest(coalesce(new.proposed_fare, 0), 0)), 2);
  if v_amount <= 0 then return new; end if;

  new.wallet_apply_requested := true;
  new.wallet_apply_amount := v_amount;
  return new;
end;
$function$;

create or replace function public.wallet_balance_guard()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_country text;
  v_available numeric;
  v_fare numeric;
begin
  if coalesce(new.payment_method, '') <> 'wallet' or coalesce(new.extra_trip, false) then
    return new;
  end if;
  if new.service_mode is distinct from 'parcel'
     and not coalesce(new.merchant_courier, false)
     and new.pricing_mode is distinct from 'fixed' then
    raise exception 'La billetera solo se puede usar con precio fijo. Elige «Precio fijo» o paga en efectivo.'
      using errcode = 'P0001';
  end if;
  if new.benefit_coupon_code is not null or new.benefit_user_coupon_id is not null
     or new.benefit_coupon_program_id is not null then
    return new;
  end if;
  if not public.feature_switch_enabled_v1('wallet_balance_check_enabled', new.passenger_id, new.zone_id, new.channel) then
    return new;
  end if;
  select z.country_code into v_country from public.service_zones z where z.id = new.zone_id;
  if v_country is null then return new; end if;

  v_fare := greatest(coalesce(new.proposed_fare, 0), 0);
  v_available := public.wallet_free_balance_v1(new.passenger_id, v_country, new.channel);
  if v_available < v_fare then
    raise exception 'Saldo insuficiente en tu Billetera Express. Recárgala o elige efectivo o QR del conductor.'
      using errcode = 'P0001';
  end if;
  return new;
end;
$function$;
