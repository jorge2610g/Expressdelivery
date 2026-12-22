-- Cupones solo con precio fijo (orden del propietario, 2026-12-22).
-- * El precio ofertado nunca lleva cupón: el servidor lo rechaza y no ofrece cupones en un
--   servicio que solo tiene precio ofertado (validate_benefit_coupon la usan también la lista
--   de cupones y el cupón automático de primer viaje).
-- * El descuento se calcula sobre la tarifa fija del servicio, no sobre la del ofertado.
-- * Un viaje programado respeta el precio fijo elegido (antes volvía a ofertado).
-- * Con billetera y «Precio fijo» elegido se cobra la tarifa fija.
-- * Mototaxi queda con los dos precios en Trinidad (Pruebas y Producción) y en Iquique solo en
--   Pruebas. Producción de Iquique no cambia.
-- Cada función se cambia sobre su definición actual; si el texto esperado no está, falla y no
-- se aplica nada.
create or replace function pg_temp.cambiar(p_fn text, p_antes text, p_despues text)
returns void language plpgsql as $t$
declare v text;
begin
  select pg_get_functiondef(p.oid) into strict v from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname = p_fn;
  if (length(v) - length(replace(v, p_antes, ''))) <> length(p_antes) then
    raise exception 'No se encontró una sola vez el texto a cambiar en %', p_fn;
  end if;
  execute replace(v, p_antes, p_despues);
end $t$;

select pg_temp.cambiar('apply_service_fixed_price',
  'declare v_mode text; v_quote jsonb;',
  'declare v_mode text; v_quote jsonb; v_offer jsonb;');
select pg_temp.cambiar('apply_service_fixed_price',
  'or new.zone_id is null or new.scheduled_for is not null then',
  'or new.zone_id is null then');
select pg_temp.cambiar('apply_service_fixed_price',
$a$  new.proposed_fare := v_fare; new.base_fare := v_fare;$a$,
$b$  -- Las apps instaladas calculan el cupón sobre la tarifa base del ofertado. Si esa es la que
  -- vio el pasajero, se le respeta: no paga más de lo que confirmó, ni menos que esa base.
  if new.benefit_coupon_code is not null and coalesce(new.proposed_fare, 0) > 0 and new.proposed_fare < v_fare then
    v_offer := public.dynamic_pricing_quote_internal(new.category, new.route_distance_km, coalesce(new.route_duration_minutes, 0),
      new.pickup_latitude, new.pickup_longitude, new.channel, new.destination_latitude, new.destination_longitude, 'offer');
    v_fare := least(v_fare, greatest(
      public.fare_round_value(new.proposed_fare, v_increment),
      coalesce(public.fare_round_value((v_offer->>'minimum_allowed_fare')::numeric, v_increment), v_fare)));
  end if;
  new.proposed_fare := v_fare; new.base_fare := v_fare;$b$);

select pg_temp.cambiar('apply_wallet_fixed_price',
  'new.pickup_latitude, new.pickup_longitude, new.channel);',
  'new.pickup_latitude, new.pickup_longitude, new.channel,
      new.destination_latitude, new.destination_longitude,
      case when new.pricing_mode = ''fixed'' then ''fixed'' else ''offer'' end);');

select pg_temp.cambiar('apply_benefit_coupon_fixed_price',
$a$  v_zone_id := coalesce($a$,
$b$  -- Regla del propietario (2026-12-22): el precio ofertado nunca lleva cupón.
  if coalesce(new.pricing_mode, 'offer') <> 'fixed' then
    raise exception 'Los cupones son solo para viajes con precio fijo. Elige «Precio fijo» o quita el cupón.';
  end if;

  v_zone_id := coalesce($b$);
-- La tarifa fija ya la calculó apply_service_fixed_price: no se vuelve a cotizar como ofertado.
select pg_temp.cambiar('apply_benefit_coupon_fixed_price',
$a$  if new.special_fare_zone_id is null
     and new.pickup_latitude is not null$a$,
$b$  if coalesce(new.proposed_fare, 0) <= 0
     and new.pickup_latitude is not null$b$);

select pg_temp.cambiar('validate_benefit_coupon',
$a$  if not public.coupon_window_open_for_v1($a$,
$b$  if not exists(select 1 from public.zone_service_catalog zs
      where zs.zone_id=v_zone and zs.service_key=p_category and zs.price_mode in ('fixed','both')) then
    return jsonb_build_object('valid',false,'message','Los cupones son solo para viajes con precio fijo');
  end if;
  if not public.coupon_window_open_for_v1($b$);

update public.zone_service_catalog_base b
   set price_mode = 'both', updated_at = now()
  from public.service_zones z
 where z.id = b.zone_id
   and b.service_key in ('motorcycle', 'motorcycle_comfort')
   and b.price_mode = 'offer'
   and (z.name = 'Trinidad' or (z.name = 'Iquique' and b.channel = 'preview'));
