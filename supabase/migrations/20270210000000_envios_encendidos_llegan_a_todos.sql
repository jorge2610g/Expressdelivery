-- Iquique, 2026-12-29: con solo Envíos encendido en Producción, la app decía «Aún no hay
-- servicios aquí». Envíos son dos filas (`delivery` y `parcel`) y `parcel` conservaba la marca
-- «solo Prueba» (`preview_only`), de antes de separar los servicios por entorno. El panel no la
-- muestra ni la cambia: veía Envíos activo y no lo volvía a guardar.

-- 1. El panel recibe como apagado lo que en Producción nadie ve por esa marca.
do $mig$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.admin_zone_service_list_env_v1(uuid,text)'::regprocedure);
  v_new := replace(v_def,
    '''passenger_visible'',coalesce(zs.passenger_visible,false),',
    '''passenger_visible'',coalesce(zs.passenger_visible,false)
            and not (v_channel=''production'' and coalesce(zs.preview_only,false)),');
  if v_new = v_def then raise exception 'No se encontró passenger_visible en la lista del panel'; end if;
  execute v_new;

  -- 2. Encender un servicio para los pasajeros en Producción le quita la marca.
  v_def := pg_get_functiondef(
    'public.admin_set_zone_service_env_v1(text,uuid,text,boolean,boolean,boolean,boolean,boolean,boolean,integer)'::regprocedure);
  v_new := replace(v_def,
    'sort_order=excluded.sort_order, updated_at=now()',
    'sort_order=excluded.sort_order,
    preview_only=zone_service_catalog_base.preview_only
      and not (excluded.channel=''production'' and excluded.enabled and excluded.passenger_visible),
    updated_at=now()');
  if v_new = v_def then raise exception 'No se encontró el guardado de servicios'; end if;
  execute v_new;
end $mig$;

-- 3. Un envío lleva la categoría del vehículo («motorcycle»). Con los viajes en «solo Prueba»,
--    el servidor rechazaba también el envío: ahora se mira la fila de Envíos.
create or replace function public.guard_moto_comfort_window()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
begin
  if new.channel <> 'preview' and exists(
    select 1 from public.zone_service_catalog z
    where z.zone_id=new.zone_id
      and z.service_key=case when new.service_mode='parcel' then 'parcel' else new.category end
      and z.preview_only) then
    raise exception 'Este servicio todavía no está disponible';
  end if;
  if new.category = 'motorcycle_comfort' and not public.moto_comfort_window_open_for_v1(new.zone_id) then
    raise exception 'Moto Plus está disponible de 6:00 a 18:00';
  end if;
  return new;
end $function$;

-- 4. Envíos de Iquique en Producción, como lo dejó el propietario en el panel. Viajes no cambia.
update public.zone_service_catalog_base b
   set preview_only=false, updated_at=now()
  from public.service_zones z
 where z.id=b.zone_id and z.zone_key='iquique' and b.channel='production'
   and b.service_key='parcel' and b.enabled and b.passenger_visible and b.preview_only;
