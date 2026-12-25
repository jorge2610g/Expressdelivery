-- Los envíos van solo a precio fijo, sin ofertar y sin cupones (orden del propietario, 2026-12-25).
-- El servidor calcula la tarifa fija de la ciudad (apply_service_fixed_price) y la cotización ya
-- entrega ese mismo monto a las apps instaladas. Los viajes no cambian.
update public.zone_service_catalog_base
   set price_mode = 'fixed', updated_at = now()
 where service_key in ('parcel', 'parcel_moto', 'parcel_auto', 'parcel_carga')
   and price_mode is distinct from 'fixed';
