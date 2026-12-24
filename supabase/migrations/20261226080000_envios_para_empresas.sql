-- «Solicitar repartidor» para empresas de envíos.
--
-- 1) El precio «por distancia» cotizaba el servicio 'economy' (auto). Con 'economy' apagado en
--    Trinidad e Iquique, el portal respondía «Servicio no disponible en esta zona» y solo
--    funcionaba la tarifa fija. Ahora cotiza Envíos a precio fijo, igual que un envío normal
--    (`apply_service_fixed_price`): la tarifa de moto si la zona la tiene; si no, la general.
--    La tarifa fija por local no cambia.
-- 2) Tipo de local «Empresas de envíos» (`companies`), oculto para los clientes en Prueba y en
--    Producción: solo sirve para crear la empresa en el panel y que su portal diga «empresa»,
--    «paquete» y «destinatario».
-- 3) Los mensajes de error dicen «local» en vez de «restaurante».

create or replace function public.marketplace_courier_fee_internal(
  p_merchant_id uuid, p_channel text, p_dest_lat numeric, p_dest_lng numeric,
  p_distance_km numeric, p_duration_min numeric)
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to 'public'
as $function$
declare m public.marketplace_merchants%rowtype; v_zone uuid; v_currency text;
  v_quote jsonb; v_increment numeric; v_fare numeric; v_service text;
begin
  select * into m from public.marketplace_merchants where id = p_merchant_id;
  if m.id is null or m.latitude is null or m.longitude is null then
    raise exception 'Tu local no tiene una ubicación guardada. Márcala en «Perfil» o escríbenos desde Soporte.';
  end if;
  v_zone := public.service_zone_id_for_point(m.latitude, m.longitude);
  if v_zone is null then
    raise exception 'Tu local está fuera de una zona de servicio de Express.';
  end if;
  select z.currency_code into v_currency from public.service_zones z where z.id = v_zone;
  if m.courier_pricing = 'flat' and coalesce(m.courier_flat_fare, 0) > 0 then
    v_increment := public.fare_rounding_increment(v_currency, p_channel);
    return jsonb_build_object('fee', public.fare_round_value(m.courier_flat_fare, v_increment),
                              'currency', v_currency, 'pricing', 'flat');
  end if;
  if coalesce(p_distance_km, 0) <= 0 then
    raise exception 'Faltan los datos de la ruta para calcular el precio';
  end if;
  v_service := case when exists (
      select 1 from public.fare_rules f
       where f.scope_type = 'zone_service' and f.zone_id = v_zone and f.active
         and f.service_key = 'parcel_moto')
    then 'parcel_moto' else 'parcel' end;
  v_quote := public.dynamic_pricing_quote_internal(v_service, p_distance_km, coalesce(p_duration_min, 0),
    m.latitude, m.longitude, p_channel, p_dest_lat, p_dest_lng, 'fixed');
  v_increment := public.fare_rounding_increment(coalesce(v_quote->>'currency', v_currency), p_channel);
  v_fare := public.fare_round_value(
    coalesce((v_quote->>'minimum_allowed_fare')::numeric, (v_quote->>'amount')::numeric), v_increment);
  if v_fare is null or v_fare <= 0 then raise exception 'No se pudo calcular el precio'; end if;
  return jsonb_build_object('fee', v_fare, 'currency', coalesce(v_quote->>'currency', v_currency),
                            'pricing', 'zone');
end $function$;

insert into public.marketplace_categories(
  category_key, name, icon_key, active, preview_visible, production_visible, sort_order)
values ('companies', 'Empresas de envíos', 'local_shipping', true, false, false, 70)
on conflict (category_key) do nothing;

do $$
declare
  v_fn regprocedure; v_def text; v_new text;
begin
  foreach v_fn in array array[
    'public.marketplace_merchant_request_courier(uuid,text,text,text,text,numeric,numeric,numeric,numeric,text,numeric,text,numeric,integer,text,text)'::regprocedure,
    'public.marketplace_merchant_courier_quote(uuid,text,numeric,numeric,numeric,numeric)'::regprocedure
  ] loop
    v_def := pg_get_functiondef(v_fn);
    v_new := replace(v_def, 'Restaurante no disponible', 'Local no disponible');
    v_new := replace(v_new, 'no está habilitado para tu restaurante', 'no está habilitado para tu local');
    v_new := replace(v_new, 'Teléfono del restaurante no válido', 'Teléfono de contacto no válido');
    if v_new <> v_def then execute v_new; end if;
  end loop;
end $$;
