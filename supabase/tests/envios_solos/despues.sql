select t.ok(t.modulos() = 'delivery', 'el inicio de Iquique muestra Envíos');
select t.ok(t.panel_ve('parcel'), 'el panel sigue viendo Envíos activo');
select t.ok(t.pide('parcel', 'motorcycle') = 'ok', 'el servidor acepta el envío');
select t.ok(t.pide('taxi', 'motorcycle') = 'Este servicio todavía no está disponible', 'el viaje en moto sigue solo en Prueba');
select t.ok(t.marca('motorcycle', 'production') and t.marca('parcel', 'preview'), 'no se tocan Viajes ni Prueba');

-- Otra ciudad en el mismo caso: se arregla sola al guardar en el panel.
update public.zone_service_catalog_base set preview_only = true where service_key = 'parcel' and channel = 'production';
select t.ok(not t.panel_ve('parcel'), 'el panel ve apagado lo que el público no recibe');
select t.ok(t.pide('parcel', 'motorcycle') <> 'ok', 'Envíos solo de Prueba no se pide en Producción');
select public.admin_set_zone_service_env_v1('production', '00000000-0000-0000-0000-000000000001', 'motorcycle', true, false, true, true, true, true, 1);
select t.ok(t.marca('motorcycle', 'production'), 'guardar un servicio oculto no lo abre');
select public.admin_set_zone_service_env_v1('preview', '00000000-0000-0000-0000-000000000001', 'parcel', true, true, true, true, true, true, 1);
select t.ok(t.marca('parcel', 'production'), 'guardar en Prueba no abre Producción');
select public.admin_set_zone_service_env_v1('production', '00000000-0000-0000-0000-000000000001', 'parcel', true, true, true, true, true, true, 1);
select t.ok(not t.marca('parcel', 'production') and t.modulos() = 'delivery', 'encenderlo en el panel lo muestra a todos');
