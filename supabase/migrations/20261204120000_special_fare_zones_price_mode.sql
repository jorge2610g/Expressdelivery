-- Sectores especiales con precio distinto según el modo de precio del viaje:
-- '*' = ofertado y precio fijo (como hasta ahora), 'offer' = solo ofertado,
-- 'fixed' = solo precio fijo. Las filas existentes quedan en '*'; no cambia
-- ningún precio hasta que el administrador separe los modos en el panel.

alter table public.fare_special_zones
  add column if not exists price_mode text not null default '*';
alter table public.fare_special_zones
  drop constraint if exists fare_special_zones_price_mode_check;
alter table public.fare_special_zones
  add constraint fare_special_zones_price_mode_check
  check (price_mode in ('*','offer','fixed'));

drop function if exists public.special_fare_for_route(uuid, text, numeric, numeric, numeric, numeric);
create or replace function public.special_fare_for_route(
  p_zone_id uuid, p_service_key text,
  p_pickup_lat numeric, p_pickup_lng numeric,
  p_destination_lat numeric, p_destination_lng numeric,
  p_price_mode text default null)
returns jsonb language sql stable security definer set search_path to 'public' as $$
  select to_jsonb(x) from (
    select s.id, s.zone_id, s.name, s.zone_type, s.service_key, s.price_mode, s.fixed_fare, s.per_km, s.priority,
      case when p_pickup_lat is not null and p_pickup_lng is not null
            and public.point_in_json_polygon(p_pickup_lat,p_pickup_lng,s.polygon) then true else false end as pickup_inside,
      case when p_destination_lat is not null and p_destination_lng is not null
            and public.point_in_json_polygon(p_destination_lat,p_destination_lng,s.polygon) then true else false end as destination_inside
    from public.fare_special_zones s
    where s.active=true and s.zone_id=p_zone_id
      and (s.service_key=p_service_key or s.service_key='*')
      and (p_price_mode is null or s.price_mode in ('*',p_price_mode))
      and ((p_pickup_lat is not null and p_pickup_lng is not null and public.point_in_json_polygon(p_pickup_lat,p_pickup_lng,s.polygon))
        or (p_destination_lat is not null and p_destination_lng is not null and public.point_in_json_polygon(p_destination_lat,p_destination_lng,s.polygon)))
    order by s.priority desc, (s.price_mode <> '*') desc, (s.service_key <> '*') desc, s.fixed_fare desc, s.created_at
    limit 1
  ) x;
$$;
revoke all on function public.special_fare_for_route(uuid,text,numeric,numeric,numeric,numeric,text) from public, anon;
grant execute on function public.special_fare_for_route(uuid,text,numeric,numeric,numeric,numeric,text) to authenticated, service_role;

do $$
declare v_def text; v_new text;
begin
  -- Cotización: usa el modo de precio de la solicitud.
  v_def := pg_get_functiondef('public.quote_service_fare_for_location_base(text,numeric,numeric,numeric,numeric,numeric,numeric,text)'::regprocedure);
  v_new := replace(v_def,
    'special_fare_for_route(v_zone_id, p_service_key, p_lat, p_lng, p_dest_lat, p_dest_lng)',
    'special_fare_for_route(v_zone_id, p_service_key, p_lat, p_lng, p_dest_lat, p_dest_lng, p_price_mode)');
  if v_new = v_def then raise exception 'quote_service_fare_for_location_base: no se encontró la llamada'; end if;
  execute v_new;

  -- Disparador que anota el sector aplicado en la solicitud.
  v_def := pg_get_functiondef('public.apply_special_fixed_fare()'::regprocedure);
  v_new := replace(v_def,
    'new.destination_latitude,new.destination_longitude);',
    'new.destination_latitude,new.destination_longitude,new.pricing_mode);');
  if v_new = v_def then raise exception 'apply_special_fixed_fare: no se encontró la llamada'; end if;
  execute v_new;

  -- Consulta del pasajero: modo de precio opcional.
  v_def := pg_get_functiondef('public.special_fare_for_my_route(text,numeric,numeric,numeric,numeric)'::regprocedure);
  v_new := replace(replace(v_def,
    'p_destination_lat numeric, p_destination_lng numeric)',
    'p_destination_lat numeric, p_destination_lng numeric, p_price_mode text DEFAULT NULL::text)'),
    'p_destination_lat,p_destination_lng
 );',
    'p_destination_lat,p_destination_lng,p_price_mode
 );');
  if v_new = v_def then raise exception 'special_fare_for_my_route: no se pudo actualizar'; end if;
  drop function public.special_fare_for_my_route(text,numeric,numeric,numeric,numeric);
  execute v_new;
end $$;
revoke all on function public.special_fare_for_my_route(text,numeric,numeric,numeric,numeric,text) from public, anon;
grant execute on function public.special_fare_for_my_route(text,numeric,numeric,numeric,numeric,text) to authenticated, service_role;

-- Panel: guardar el modo de precio del sector (null = conservar / '*' al crear).
drop function if exists public.admin_upsert_special_fare_zone(uuid,uuid,text,text,text,jsonb,numeric,integer,boolean,numeric);
create or replace function public.admin_upsert_special_fare_zone(
  p_id uuid, p_zone_id uuid, p_name text, p_zone_type text, p_service_key text,
  p_polygon jsonb, p_fixed_fare numeric, p_priority integer, p_active boolean,
  p_per_km numeric default null, p_price_mode text default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_row public.fare_special_zones%rowtype;
begin
  perform public.admin_assert_environment('production');
  perform public.is_admin();
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  if p_zone_type not in ('airport','terminal','custom') then
    raise exception 'Tipo de zona especial inválido';
  end if;
  if p_price_mode is not null and p_price_mode not in ('*','offer','fixed') then
    raise exception 'Modo de precio inválido';
  end if;
  if p_fixed_fare is null or p_fixed_fare<=0 then
    raise exception 'La tarifa base debe ser mayor a cero';
  end if;
  if p_per_km is not null and p_per_km<0 then
    raise exception 'El precio por kilómetro no puede ser negativo';
  end if;
  if jsonb_typeof(coalesce(p_polygon,'[]'::jsonb))<>'array'
     or jsonb_array_length(coalesce(p_polygon,'[]'::jsonb))<3 then
    raise exception 'El polígono debe tener al menos 3 puntos';
  end if;
  if p_id is null then
    insert into public.fare_special_zones(
      zone_id,name,zone_type,service_key,price_mode,polygon,fixed_fare,per_km,priority,active)
    values(
      p_zone_id,trim(p_name),p_zone_type,p_service_key,coalesce(p_price_mode,'*'),p_polygon,
      p_fixed_fare,p_per_km,coalesce(p_priority,100),coalesce(p_active,true))
    returning * into v_row;
  else
    update public.fare_special_zones
    set zone_id=p_zone_id, name=trim(p_name), zone_type=p_zone_type,
        service_key=p_service_key, price_mode=coalesce(p_price_mode,price_mode),
        polygon=p_polygon, fixed_fare=p_fixed_fare, per_km=p_per_km,
        priority=coalesce(p_priority,100), active=coalesce(p_active,true), updated_at=now()
    where id=p_id
    returning * into v_row;
    if not found then raise exception 'Zona especial no encontrada'; end if;
  end if;
  perform public.admin_log_action(
    'upsert_special_fare_zone','special_fare_zone',v_row.id::text,
    jsonb_build_object('zone_id',v_row.zone_id,'name',v_row.name,
      'zone_type',v_row.zone_type,'service_key',v_row.service_key,
      'price_mode',v_row.price_mode,'fixed_fare',v_row.fixed_fare,'per_km',v_row.per_km,
      'priority',v_row.priority,'active',v_row.active));
  return to_jsonb(v_row);
end;
$$;
revoke all on function public.admin_upsert_special_fare_zone(uuid,uuid,text,text,text,jsonb,numeric,integer,boolean,numeric,text) from public, anon;
grant execute on function public.admin_upsert_special_fare_zone(uuid,uuid,text,text,text,jsonb,numeric,integer,boolean,numeric,text) to authenticated, service_role;
