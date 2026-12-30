select t.ok(t.app_1630(1) = 'parcel_moto', 'la 1.6.30 deja confirmar en Iquique, como «Envío · Moto»');
select t.ok(t.app_1630(1, 'parcel_moto') = 'parcel_moto' and t.app_1630(2, 'parcel_moto') = 'motorcycle', 'cambiar de ciudad elige bien');
select t.ok(t.guarda('parcel_moto', 'parcel', 'moto') = 'motorcycle', 'el envío se guarda y se reparte como siempre');
select t.ok(t.guarda('motorcycle', 'parcel', 'moto') = 'motorcycle' and t.guarda('motorcycle', 'taxi', null) = 'motorcycle', 'lo demás se guarda igual');
select t.ok(t.guarda('parcel_moto', 'taxi', null) = 'Este servicio todavía no está disponible', 'no sirve para pedir un viaje');
select t.ok(not exists (select 1 from jsonb_array_elements(public.app_zone_context_v3(1, 0, 'passenger', 'production')->'services') e
  where e->>'service_key' not like 'parcel%' and e->>'service_key' <> 'delivery'), 'en Iquique no aparece ningún viaje');
select t.ok(public.app_zone_context_v3(2, 0, 'passenger', 'production') = pasajero, 'Trinidad recibe exactamente lo mismo') from t.antes where c = 2;
select t.ok(public.app_zone_context_v3(c, 0, 'driver', 'production') = conductor, 'los conductores reciben lo mismo: ' || c) from t.antes;
update public.zone_service_catalog set passenger_visible = false where zone_id = '00000000-0000-0000-0000-000000000001' and service_key in ('parcel', 'delivery');
select t.ok(t.app_1630(1) = 'sin envíos' and jsonb_array_length(public.app_zone_context_v3(1, 0, 'passenger', 'production')->'services') = 0, 'apagar Envíos lo quita todo');
update public.zone_service_catalog set passenger_visible = true where zone_id = '00000000-0000-0000-0000-000000000001' and service_key in ('parcel', 'delivery');
