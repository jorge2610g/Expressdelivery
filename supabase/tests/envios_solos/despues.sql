select t.ok(t.foto(zona, cuenta) = foto, zona || ', ' || cuenta || ': nadie ve ni puede pedir nada distinto') from t.antes;
select t.ok(not exists(select 1 from public.zone_service_catalog_base where preview_only), 'no queda ninguna marca');
select t.zona('iquique'); select t.cuenta('publico');
select t.ok(not t.panel_ve('parcel') and not t.panel_ve('delivery'), 'el panel muestra Envíos apagado en Producción');
select t.ok(t.panel_ve('parcel', 'preview'), 'el panel muestra Envíos activo en Prueba');

select t.panel_pone('parcel', true); select t.panel_pone('delivery', true);
select t.ok(t.panel_ve('parcel') and t.modulos() = 'delivery', 'encender Envíos en el panel lo muestra en la app');
select t.ok(t.pide('parcel', 'motorcycle') = 'ok', 'el servidor acepta el envío con los viajes apagados');
select t.ok(t.pide('taxi', 'motorcycle') <> 'ok' and not (public.app_zone_context(0, 0, 'driver')->'services' ? 'motorcycle'), 'los viajes siguen apagados');
select t.panel_pone('parcel', false); select t.panel_pone('delivery', false);
select t.ok(t.modulos() = '', 'apagarlo lo quita');

update public.service_zones set passenger_landing_order = '["ride"]' where zone_key = 'iquique';
select t.panel_pone('motorcycle', true);
select t.ok(t.modulos() = 'ride' and t.pide('taxi', 'motorcycle') = 'ok' and public.work_permission_service_enabled(current_setting('test.zona')::uuid, 'ride', 'production')
  and public.app_zone_context(0, 0, 'driver')->'services' ? 'motorcycle', 'encender Viajes en el panel lo enciende para pasajeros y conductores');
do $$ begin
  update public.zone_service_catalog_base set preview_only = true where service_key = 'parcel';
  raise exception 'FALLA: se pudo volver a poner la marca';
exception when check_violation then raise notice 'ok: la marca ya no se puede volver a poner'; end $$;
