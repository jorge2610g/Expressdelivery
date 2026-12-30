-- Lo mínimo para probar la función real app_zone_context_v3, con datos inventados.
set check_function_bodies = off;
create role anon; create role authenticated; create role service_role;
create schema auth; create schema t;
create function auth.uid() returns uuid language sql stable as $$ select '00000000-0000-0000-0000-0000000000aa'::uuid $$;
create table public.account_runtime_bindings(user_id uuid, environment text);
create table public.service_catalog(service_key text primary key, name text, description text, icon_key text, vehicle_type text);
insert into public.service_catalog(service_key, name) values ('motorcycle','Moto Express'), ('parcel','Envíos'), ('delivery','Delivery'),
  ('parcel_moto','Envío · Moto'), ('parcel_auto','Envío · Auto'), ('parcel_carga','Envío · Carga');
create table public.zone_service_catalog(zone_id uuid, service_key text, enabled boolean, passenger_visible boolean, driver_visible boolean,
  coming_soon boolean default false, preview_only boolean default false);
insert into public.zone_service_catalog values
  ('00000000-0000-0000-0000-000000000001','motorcycle',true,false,true), ('00000000-0000-0000-0000-000000000001','parcel',true,true,true),
  ('00000000-0000-0000-0000-000000000001','delivery',true,true,true), ('00000000-0000-0000-0000-000000000001','parcel_moto',true,false,false),
  ('00000000-0000-0000-0000-000000000002','motorcycle',true,true,true), ('00000000-0000-0000-0000-000000000002','parcel',true,true,true),
  ('00000000-0000-0000-0000-000000000002','delivery',true,true,true), ('00000000-0000-0000-0000-000000000002','parcel_moto',true,false,false);
create function public.zone_ride_payment_methods(uuid, text) returns jsonb language sql as $$ select '[{"provider_key":"cash"}]'::jsonb $$;
-- p_lat elige la ciudad: 1 Iquique (solo Envíos), 2 Trinidad (Viajes y Envíos).
create function public.app_zone_context_v2(p_lat numeric, p_lng numeric, p_for text, p_channel text) returns jsonb language sql stable as $$
  select jsonb_build_object('inside_coverage', true, 'zone', jsonb_build_object('id', z),
    'services', coalesce((select jsonb_agg(jsonb_build_object('service_key', q.service_key, 'enabled', q.enabled,
      'passenger_visible', q.passenger_visible) order by q.service_key) from public.zone_service_catalog q
      where q.zone_id = z and q.enabled and case when p_for = 'driver' then q.driver_visible else q.passenger_visible end), '[]'::jsonb))
  from (select ('00000000-0000-0000-0000-00000000000' || p_lat::int)::uuid z) x $$;
create table public.ride_requests(category text, service_mode text, parcel_kind text);
create function t.ok(p boolean, p_que text) returns void language plpgsql as $$
begin if p is distinct from true then raise exception 'FALLA: %', p_que; end if; raise notice 'ok: %', p_que; end $$;
-- Lo que hace la app 1.6.30 al confirmar un envío (video_style_home.dart 2032 a 2161 y 6366 a 6392;
-- express_service.dart 2049 a 2066). Devuelve la categoría que envía o el aviso que muestra.
create function t.app_1630(p_ciudad int, p_categoria text default 'motorcycle') returns text language plpgsql as $$
declare s jsonb := public.app_zone_context_v3(p_ciudad, 0, 'passenger', 'production')->'services'; viajes jsonb; cat text := p_categoria;
begin
  if not exists (select 1 from jsonb_array_elements(s) e where e->>'service_key' = 'parcel' and (e->>'enabled')::boolean and (e->>'passenger_visible')::boolean) then
    return 'sin envíos'; end if;
  select coalesce(jsonb_agg(e), '[]') into viajes from jsonb_array_elements(s) e
   where e->>'passenger_visible' is distinct from 'false' and e->>'service_key' not in ('delivery', 'parcel');
  if jsonb_array_length(viajes) = 0 then return 'fuera de una zona activa'; end if;
  if not exists (select 1 from jsonb_array_elements(viajes) e where e->>'service_key' = cat and e->>'enabled' is distinct from 'false') then
    cat := viajes->0->>'service_key'; end if;
  if not exists (select 1 from jsonb_array_elements(s) e where e->>'service_key' = cat and e->>'enabled' is distinct from 'false'
      and e->>'passenger_visible' is distinct from 'false') then return 'servicio no disponible'; end if;
  return cat; end $$;
create function t.guarda(p_cat text, p_modo text, p_tipo text) returns text language plpgsql as $$
declare v text; begin
  insert into public.ride_requests values (p_cat, p_modo, p_tipo) returning category into v; return v;
exception when others then return sqlerrm; end $$;
create table t.antes as select 1 c, '{}'::jsonb pasajero, '{}'::jsonb conductor limit 0;
