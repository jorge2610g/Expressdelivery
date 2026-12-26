-- Precio fijo un poco más barato que el ofertado (propietario, 2026-12-26). Moto en Iquique:
-- se intercambian las dos tarifas. `fare_rules` es compartida: vale para Prueba y para Producción. Ofertado: 1000 + 200/km, mínimo 1200. Fijo: 900 + 200/km, mínimo 1000.
do $swap$
declare z uuid; o public.fare_rules%rowtype; f public.fare_rules%rowtype;
begin
  select id into strict z from public.service_zones where zone_key = 'iquique';
  select * into strict o from public.fare_rules
   where scope_type = 'zone_service' and zone_id = z and service_key = 'motorcycle' and price_mode = 'offer' for update;
  select * into strict f from public.fare_rules
   where scope_type = 'zone_service' and zone_id = z and service_key = 'motorcycle' and price_mode = 'fixed' for update;
  -- Si alguien ya las cambió desde el panel, no se pisan.
  if f.base_fare <= o.base_fare then
    raise notice 'El precio fijo de Iquique ya es el más barato; no se cambia nada';
    return;
  end if;
  update public.fare_rules set base_fare = f.base_fare, per_km = f.per_km, per_minute = f.per_minute,
         minimum_fare = f.minimum_fare where id = o.id;
  update public.fare_rules set base_fare = o.base_fare, per_km = o.per_km, per_minute = o.per_minute,
         minimum_fare = o.minimum_fare where id = f.id;
end $swap$;
