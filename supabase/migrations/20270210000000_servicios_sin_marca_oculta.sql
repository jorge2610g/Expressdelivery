-- Regla del propietario (2026-12-29): cada servicio está en Prueba y en Producción, y en
-- Producción sale apagado hasta que él lo encienda. Nada de marcas ocultas.
-- Había una: `preview_only` («solo Prueba»), en 6 servicios de Iquique. El panel no la mostraba
-- ni la cambiaba: Envíos se veía activo y la app decía «Aún no hay servicios aquí».
-- Desde el 2026-12-18 cada entorno tiene sus filas, así que sobra: manda el interruptor.

-- Lo que hacía la marca con los viajes en las pantallas del conductor lo hace ahora el
-- interruptor de verdad: sin ningún viaje encendido para los pasajeros, no salen. Cada tipo de
-- viaje sigue teniendo además su «Lo ven los conductores». Envíos no depende de los viajes.
create or replace function public.zone_service_open_v1(p_zone_id uuid, p_service_key text, p_channel text)
returns boolean language sql stable security definer set search_path to 'public' as $function$
  select p_service_key = 'delivery' or p_service_key like 'parcel%' or exists (
    select 1 from public.zone_service_catalog_base b
    where b.zone_id = p_zone_id and b.channel = p_channel
      and b.service_key <> 'delivery' and b.service_key not like 'parcel%'
      and b.enabled and b.passenger_visible)
$function$;
revoke all on function public.zone_service_open_v1(uuid, text, text) from public, anon, authenticated;

do $mig$
declare v_def text; x record; v_pos int;
begin
  for x in select * from (values
    ('public.app_zone_context(numeric,numeric,text)',
     'where not q.preview_only or exists(',
     'where public.zone_service_open_v1(q.zone_id,q.service_key,q.channel) or exists('),
    ('public.driver_onboarding_catalog(text,uuid,numeric,numeric)',
     'where not q.preview_only or exists(',
     'where public.zone_service_open_v1(q.zone_id,q.service_key,q.channel) or exists('),
    ('public.submit_driver_onboarding(uuid,text,text[],text,text,text,text,text,integer,text,text[],jsonb)',
     'where not q.preview_only or exists(',
     'where public.zone_service_open_v1(q.zone_id,q.service_key,q.channel) or exists('),
    ('public.update_my_driver_vehicle_services_for_review(text,text,text,text,text,integer,text[],text[])',
     'where not q.preview_only or exists(',
     'where public.zone_service_open_v1(q.zone_id,q.service_key,q.channel) or exists('),
    ('public.driver_moto_mode_status_v1()',
     '(not z.preview_only or exists(',
     '(public.zone_service_open_v1(z.zone_id,z.service_key,z.channel) or exists('),
    ('public.work_permission_service_enabled(uuid,text,text)',
     'or not zc.preview_only)',
     'or zc.passenger_visible)')
  ) t(funcion, antes, despues) loop
    v_def := pg_get_functiondef(x.funcion::regprocedure);
    -- Solo la primera: la segunda de app_zone_context es la lista «Muy pronto», que no cambia.
    v_pos := position(x.antes in v_def);
    if v_pos = 0 then raise exception 'No se encontró lo esperado en %', x.funcion; end if;
    execute overlay(v_def placing x.despues from v_pos for length(x.antes));
  end loop;
end $mig$;

-- Un envío lleva la categoría del vehículo («motorcycle»); con la moto marcada, el servidor
-- rechazaba también el envío. Los envíos los controla `guard_ride_request_parcel_mode`.
create or replace function public.guard_moto_comfort_window()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
begin
  if new.channel <> 'preview' and new.zone_id is not null
     and coalesce(new.service_mode,'taxi') <> 'parcel' and new.status is distinct from 'cancelled'
     and not public.zone_service_open_v1(new.zone_id, new.category, new.channel) then
    raise exception 'Este servicio todavía no está disponible';
  end if;
  if new.category = 'motorcycle_comfort' and not public.moto_comfort_window_open_for_v1(new.zone_id) then
    raise exception 'Moto Plus está disponible de 6:00 a 18:00';
  end if;
  return new;
end $function$;

-- Lo que el público no recibía por la marca queda apagado a la vista en Producción: Envíos de
-- Iquique. `delivery` es su segunda fila y va igual, pero sigue para el registro de
-- repartidores. No se enciende nada.
update public.zone_service_catalog_base b
   set passenger_visible = false, driver_visible = b.driver_visible and b.service_key = 'delivery',
       updated_at = now()
 where b.channel = 'production' and b.passenger_visible
   and (b.preview_only or (b.service_key = 'delivery' and exists (
     select 1 from public.zone_service_catalog_base p
     where p.zone_id = b.zone_id and p.channel = b.channel and p.service_key = 'parcel' and p.preview_only)));

update public.zone_service_catalog_base set preview_only = false, updated_at = now() where preview_only;

-- La columna se queda porque la nombran funciones y apps instaladas, pero ya no se puede usar.
alter table public.zone_service_catalog_base
  add constraint zone_service_sin_marca_oculta check (not preview_only);
