-- La app instalada (hasta la 1.6.31) solo deja confirmar un envío si `services` trae algún
-- servicio de viaje: en una ciudad con solo Envíos (Iquique) decía «Este punto de origen está
-- fuera de una zona activa de Express». Pedido del propietario: que lo resuelva el servidor.
-- Ahora el servidor entrega además los vehículos de Envíos de esa ciudad («Envío · Moto») como
-- servicios. Sale de lo que el panel ya muestra: no hay filas ni marcas nuevas, y no aparece
-- ningún viaje. Donde hay viajes encendidos la respuesta es exactamente la de antes.
create or replace function public.zone_services_with_parcels_v1(p_services jsonb, p_vehicles jsonb, p_for text)
returns jsonb language sql stable security definer set search_path to 'public' as $function$
  select case
    when lower(coalesce(p_for, 'passenger')) = 'driver'
      or not exists (select 1 from jsonb_array_elements(p_services) s where s->>'service_key' = 'parcel')
      or exists (select 1 from jsonb_array_elements(p_services) s
                 where s->>'service_key' <> 'delivery' and s->>'service_key' not like 'parcel%')
      then p_services
    else p_services || (
      -- Sin vehículos activos la app ofrece solo Moto.
      select jsonb_agg(jsonb_build_object(
          'service_key', c.service_key, 'name', c.name, 'description', c.description, 'icon_key', c.icon_key,
          'vehicle_type', case v.kind when 'auto' then 'car' when 'carga' then 'truck' else 'motorcycle' end,
          'enabled', true, 'passenger_visible', true, 'driver_visible', false,
          'allow_bidding', false, 'allow_fixed_price', true, 'scheduled_enabled', false,
          'sort_order', 100 + v.n) order by v.n)
      from jsonb_array_elements_text(
             case when jsonb_array_length(coalesce(p_vehicles, '[]')) > 0 then p_vehicles else '["moto"]' end)
           with ordinality v(kind, n)
      join public.service_catalog c on c.service_key = 'parcel_' || v.kind)
  end
$function$;
revoke all on function public.zone_services_with_parcels_v1(jsonb, jsonb, text) from public, anon, authenticated;

do $mig$
declare
  v_def text := pg_get_functiondef('public.app_zone_context_v3(numeric,numeric,text,text)'::regprocedure);
  v_antes constant text := '''parcel_vehicles'', v_parcel';
begin
  if (length(v_def) - length(replace(v_def, v_antes, ''))) / length(v_antes) <> 1 then
    raise exception 'No se encontró lo esperado en app_zone_context_v3';
  end if;
  execute replace(v_def, v_antes, v_antes || ',
    ''services'', public.zone_services_with_parcels_v1(coalesce(v_base->''services'', ''[]''::jsonb), v_parcel, p_for)');
end $mig$;

-- El envío se guarda con la categoría de siempre, la del vehículo: con ella se reparte y se cuenta.
create or replace function public.parcel_request_category_v1()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
begin
  if new.category not like 'parcel%' then return new; end if;
  if coalesce(new.service_mode, 'taxi') <> 'parcel' then
    raise exception 'Este servicio todavía no está disponible';
  end if;
  new.category := case new.parcel_kind when 'auto' then 'economy' when 'carga' then 'xl' else 'motorcycle' end;
  return new;
end $function$;
drop trigger if exists a0_parcel_request_category on public.ride_requests;
create trigger a0_parcel_request_category before insert on public.ride_requests
  for each row execute function public.parcel_request_category_v1();
