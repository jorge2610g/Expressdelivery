-- Las funciones reales se cargan después de estas ayudas.
set check_function_bodies = off;
-- Lo mínimo de la base para probar las funciones reales, con datos inventados.
create role anon; create role authenticated; create role service_role;
create schema auth; create schema t;
create function auth.uid() returns uuid language sql stable as $$ select nullif(current_setting('test.uid', true), '')::uuid $$;
create table public.account_runtime_bindings(user_id uuid primary key, environment text);
create table public.service_zones(id uuid primary key, zone_key text, active boolean default true,
  passenger_landing_mode text default 'auto', passenger_default_module text default 'delivery',
  passenger_landing_title text, passenger_landing_subtitle text, passenger_landing_order jsonb, passenger_landing_order_preview jsonb);
create table public.service_catalog(id uuid default gen_random_uuid(), service_key text primary key, name text,
  description text, icon_key text, vehicle_type text, enabled boolean default true, allow_bidding boolean default true,
  allow_fixed_price boolean default true, scheduled_enabled boolean default true, sort_order int default 1);
create table public.zone_service_catalog_base(zone_id uuid, service_key text, enabled boolean default false,
  passenger_visible boolean default false, driver_visible boolean default false, allow_bidding boolean default true,
  allow_fixed_price boolean default true, scheduled_enabled boolean default true, sort_order int default 1,
  created_at timestamptz default now(), updated_at timestamptz default now(), price_mode text default 'offer',
  preview_only boolean not null default false, coming_soon boolean not null default false, channel text,
  primary key (zone_id, service_key, channel));
create function public.zone_catalog_channel_v1() returns text language sql stable as $$
  select coalesce((select environment from public.account_runtime_bindings where user_id = auth.uid()), 'production') $$;
create view public.zone_service_catalog as
  select * from public.zone_service_catalog_base where channel = public.zone_catalog_channel_v1();
create table public.marketplace_settings(id boolean primary key, production_enabled boolean, preview_enabled boolean);
create table public.marketplace_merchants(zone_id uuid, active boolean, production_visible boolean, preview_visible boolean);
create function public.moto_comfort_window_open_for_v1(uuid) returns boolean language sql as $$ select true $$;
-- Las siguientes son un resumen con las mismas líneas que cambia la migración.
create function public.app_zone_context(p_lat numeric, p_lng numeric, p_for text) returns jsonb language plpgsql stable as $f$
declare v_services jsonb; v_soon jsonb; v_zone uuid := nullif(current_setting('test.zona', true), '')::uuid;
begin
  select coalesce(jsonb_agg(zs.service_key order by zs.service_key), '[]'::jsonb) into v_services
  from (select q.* from public.zone_service_catalog q where not q.preview_only or exists(select 1 from public.account_runtime_bindings rb where rb.user_id=auth.uid() and rb.environment='preview')) zs
  where zs.zone_id = v_zone and zs.enabled and case when p_for = 'driver' then zs.driver_visible else zs.passenger_visible end;
  select coalesce(jsonb_agg(zs.service_key), '[]'::jsonb) into v_soon
  from (select q.* from public.zone_service_catalog q where not q.preview_only or exists(select 1 from public.account_runtime_bindings rb where rb.user_id=auth.uid() and rb.environment='preview')) zs
  where zs.zone_id = v_zone and zs.coming_soon;
  return jsonb_build_object('inside_coverage', true, 'zone', jsonb_build_object('id', v_zone), 'services', v_services, 'soon', v_soon);
end $f$;
create function public.driver_onboarding_catalog(text, uuid, numeric, numeric) returns jsonb language sql stable as $f$
  select jsonb_agg(zc.service_key order by zc.service_key)
  from (select q.* from public.zone_service_catalog q where not q.preview_only or exists(select 1 from public.account_runtime_bindings rb where rb.user_id=auth.uid() and rb.environment='preview')) zc
  where zc.zone_id = $2 and zc.enabled and zc.driver_visible $f$;
create function public.submit_driver_onboarding(uuid,text,text[],text,text,text,text,text,integer,text,text[],jsonb) returns boolean language sql stable as $f$
  select exists(select 1 from (select q.* from public.zone_service_catalog q where not q.preview_only or exists(select 1 from public.account_runtime_bindings rb where false)) zc) $f$;
create function public.update_my_driver_vehicle_services_for_review(text,text,text,text,text,integer,text[],text[]) returns boolean language sql stable as $f$
  select exists(select 1 from (select q.* from public.zone_service_catalog q where not q.preview_only or exists(select 1 from public.account_runtime_bindings rb where false)) zc) $f$;
create function public.driver_moto_mode_status_v1() returns jsonb language sql stable as $f$
  select jsonb_build_object('zone_enabled', exists(select 1 from public.zone_service_catalog z where z.zone_id=current_setting('test.zona')::uuid and z.service_key='motorcycle_comfort' and z.enabled and z.driver_visible and (not z.preview_only or exists(select 1 from public.account_runtime_bindings rb where rb.user_id=auth.uid() and rb.environment='preview')))) $f$;
create function public.work_permission_service_enabled(p_zone_id uuid, p_service_key text, p_channel text) returns boolean language sql stable as $f$
  select exists(select 1 from public.zone_service_catalog zc where zc.zone_id=p_zone_id and zc.service_key in ('motorcycle','motorcycle_comfort','economy','comfort','xl')
        and zc.enabled and zc.driver_visible
        and (p_channel='preview' or not zc.preview_only)) $f$;
create function public.admin_assert_environment(p text) returns text language sql as $$ select p $$;
create function public.admin_scope_zone(p uuid) returns uuid language sql as $$ select p $$;
create function public.is_admin() returns boolean language sql as $$ select true $$;
create function public.admin_log_action(text, text, text, jsonb) returns uuid language sql as $$ select gen_random_uuid() $$;
create table public.ride_requests(zone_id uuid, channel text, category text, service_mode text, status text default 'searching');
-- Como estaba en Producción el 2026-12-29.
create function public.guard_moto_comfort_window() returns trigger language plpgsql security definer as $function$
begin
  if exists(select 1 from public.zone_service_catalog z where z.zone_id=new.zone_id and z.service_key=new.category and z.preview_only) and new.channel <> 'preview' then
    raise exception 'Este servicio todavía no está disponible';
  end if;
  if new.category = 'motorcycle_comfort' and not public.moto_comfort_window_open_for_v1(new.zone_id) then
    raise exception 'Moto Plus está disponible de 6:00 a 18:00';
  end if;
  return new;
end $function$;
create trigger guard_moto_comfort_window before insert on public.ride_requests
  for each row execute function public.guard_moto_comfort_window();

create function t.ok(p boolean, p_que text) returns void language plpgsql as $$
begin if p is distinct from true then raise exception 'FALLA: %', p_que; end if; raise notice 'ok: %', p_que; end $$;
create function t.zona(p text) returns void language sql as $$
  select set_config('test.zona', (select id::text from public.service_zones where zone_key = p), false) $$;
create function t.cuenta(p text) returns void language sql as $$
  select set_config('test.uid', case p when 'prueba' then '00000000-0000-0000-0000-0000000000bb' else '00000000-0000-0000-0000-0000000000aa' end, false) $$;
create function t.modulos() returns text language sql as $$
  select coalesce(string_agg(m->>'module_key', ',' order by m->>'module_key'), '')
  from jsonb_array_elements(public.app_zone_context_v2(0, 0, 'passenger', 'production')->'landing'->'modules') m $$;
create function t.pide(p_modo text, p_categoria text) returns text language plpgsql as $$
begin
  insert into public.ride_requests(zone_id, channel, category, service_mode)
  values (current_setting('test.zona')::uuid, public.zone_catalog_channel_v1(), p_categoria, p_modo);
  return 'ok';
exception when others then return sqlerrm; end $$;
create function t.panel_ve(p_servicio text, p_canal text default 'production') returns boolean language sql as $$
  select (r->>'enabled')::boolean and (r->>'passenger_visible')::boolean
  from jsonb_array_elements(public.admin_zone_service_list_env_v1(current_setting('test.zona')::uuid, p_canal)) r
  where r->>'service_key' = p_servicio $$;
create function t.panel_pone(p_servicio text, p_on boolean) returns void language sql as $$
  select public.admin_set_zone_service_env_v1('production', current_setting('test.zona')::uuid, p_servicio, true, p_on, true, true, true, true, 1) $$;
-- Todo lo que ve cada quien en una ciudad y un entorno, para comparar antes y después.
create function t.foto(p_zona text, p_cuenta text) returns jsonb language plpgsql as $$
declare v uuid; begin
  perform t.zona(p_zona); perform t.cuenta(p_cuenta); v := current_setting('test.zona')::uuid;
  return jsonb_build_object('modulos', t.modulos(),
    'pasajero', (select jsonb_agg(e) from jsonb_array_elements(public.app_zone_context(0, 0, 'passenger')->'services') e where e <> '"delivery"'),
    'pronto', public.app_zone_context(0, 0, 'passenger')->'soon',
    'conductor', public.app_zone_context(0, 0, 'driver')->'services',
    'registro', public.driver_onboarding_catalog(null, v, null, null),
    'moto_plus', public.driver_moto_mode_status_v1(),
    'viajes', public.work_permission_service_enabled(v, 'ride', public.zone_catalog_channel_v1()),
    'pide_moto', t.pide('taxi', 'motorcycle'), 'pide_auto', t.pide('taxi', 'economy')); end $$;
create table t.antes(zona text, cuenta text, foto jsonb);

insert into public.account_runtime_bindings values ('00000000-0000-0000-0000-0000000000bb', 'preview');
insert into public.service_zones(id, zone_key, passenger_landing_order, passenger_landing_order_preview) values
  ('00000000-0000-0000-0000-000000000001', 'iquique', '["delivery"]', '["delivery","market"]'),
  ('00000000-0000-0000-0000-000000000002', 'trinidad', '["ride","delivery"]', '["ride"]');
insert into public.service_catalog(service_key, name)
select k, k from unnest(array['motorcycle','motorcycle_comfort','economy','comfort','xl','parcel','parcel_moto','delivery']) k;
-- Las filas reales del 2026-12-29: encendido, pasajero, conductor, solo Prueba.
insert into public.zone_service_catalog_base(zone_id, channel, service_key, enabled, passenger_visible, driver_visible, preview_only)
select ('00000000-0000-0000-0000-00000000000' || z)::uuid, c, k, e = 1, p = 1, d = 1, m = 1 from (values
  (1,'production','motorcycle',1,0,1,1), (1,'production','motorcycle_comfort',1,0,1,1), (1,'production','economy',0,0,0,1),
  (1,'production','comfort',0,0,0,1), (1,'production','xl',0,0,0,1), (1,'production','parcel',1,1,1,1),
  (1,'production','parcel_moto',1,0,0,1), (1,'production','delivery',1,1,1,0),
  (1,'preview','motorcycle',1,0,1,1), (1,'preview','motorcycle_comfort',1,0,1,1), (1,'preview','economy',0,0,0,1),
  (1,'preview','comfort',0,0,0,1), (1,'preview','xl',0,0,0,1), (1,'preview','parcel',1,1,1,1),
  (1,'preview','parcel_moto',1,0,0,1), (1,'preview','delivery',1,1,1,1),
  (2,'production','motorcycle',1,1,1,0), (2,'production','motorcycle_comfort',1,0,1,0), (2,'production','economy',0,0,0,0),
  (2,'production','parcel',1,1,1,0), (2,'production','parcel_moto',1,0,0,0), (2,'production','delivery',1,1,1,0),
  (2,'preview','motorcycle',1,1,1,0), (2,'preview','motorcycle_comfort',1,0,1,0), (2,'preview','economy',0,0,0,0),
  (2,'preview','parcel',0,0,0,0), (2,'preview','parcel_moto',1,0,0,0), (2,'preview','delivery',0,0,0,0)
) v(z, c, k, e, p, d, m);
