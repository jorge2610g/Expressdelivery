-- Datos inventados en DOS ciudades para reportes, demanda, despacho, viajes sospechosos,
-- tutoriales, redes y prioridad, y foto de lo que ve el principal antes de migrar.
insert into t.ids(k)
select k || '_' || z from unnest(array['conductor','libre','movido','pasajero','viaje','propuesta','hecho','trip','marca',
    'hecho_movido','trip_movido','marca_movido','sombrilla','sombrilla_movido','espera','espera_movido','video']) k,
  unnest(array['david','otra']) z
on conflict do nothing;
select t.persona(k || '_' || z) from unnest(array['conductor','libre','movido','pasajero']) k, unnest(array['david','otra']) z;
update public.service_zones set currency_code='USD', country_code='PA', active=true, timezone='America/Panama',
  center_latitude=8.43, center_longitude=-82.43, radius_km=15 where id=t.id('david');
update public.service_zones set currency_code='BOB', country_code='BO', active=true, timezone='America/La_Paz',
  center_latitude=-14.83, center_longitude=-64.9, radius_km=15 where id=t.id('otra');
insert into public.account_runtime_bindings(user_id, environment)
select v, 'production' from t.ids where k in ('principal','operador','cliente','cliente_otra')
  or k ~ '^(conductor|libre|movido|pasajero)_'
on conflict (user_id) do update set environment='production';

set session_replication_role = replica;
do $$
declare z text; o text; v_zone uuid; n int := 0; k text;
begin
  foreach z in array array['david','otra'] loop
    n := n + 1; v_zone := t.id(z); o := case z when 'david' then 'otra' else 'david' end;
    foreach k in array array['conductor','libre','movido','pasajero'] loop
      update public.users set full_name = initcap(k)||' '||z, phone = '6'||n||length(k)||'00'||ascii(k), last_zone_id = v_zone,
        account_status = 'active', active_mode = case when k = 'pasajero' then 'passenger' else 'driver' end where id = t.id(k||'_'||z);
    end loop;
    -- «movido»: hizo viajes en esta ciudad y hoy es de la otra.
    insert into public.driver_profiles(id, zone_id, approval_status, online_status, latitude, longitude) values
      (t.id('conductor_'||z), v_zone, 'approved', 'online', 8.43, -82.43),
      (t.id('libre_'||z), v_zone, 'approved', 'online', 8.43, -82.43),
      (t.id('movido_'||z), t.id(o), 'approved', 'offline', null, null);
    insert into public.driver_vehicles(driver_id, vehicle_type) values
      (t.id('conductor_'||z),'motorcycle'), (t.id('libre_'||z),'motorcycle');
    insert into public.native_push_tokens(user_id, token) values
      (t.id('conductor_'||z),'tok-c-'||z), (t.id('libre_'||z),'tok-l-'||z);
    -- Dos viajes esperando: uno con precio y otro con precio propuesto por el conductor.
    insert into public.ride_requests(id, passenger_id, category, pickup_address, pickup_latitude, pickup_longitude,
        destination_address, destination_latitude, destination_longitude, proposed_fare, payment_method, zone_id, pricing_mode, expires_at)
      values (t.id('viaje_'||z), t.id('pasajero_'||z), 'motorcycle', 'Calle '||z, 8.43, -82.43, 'Fin '||z, 8.44, -82.44, 3+n, 'cash', v_zone, 'offer', now()+interval '1 day'),
             (t.id('propuesta_'||z), t.id('pasajero_'||z), 'motorcycle', 'Calle '||z, 8.43, -82.43, 'Fin '||z, 8.44, -82.44, null, 'cash', v_zone, 'driver_offer', now()+interval '1 day');
    insert into public.notifications(user_id, title, body, type, metadata) values
      (t.id('conductor_'||z), 'Solicitud', 'x', 'ride_request', jsonb_build_object('ride_request_id', t.id('viaje_'||z))),
      (t.id('movido_'||z), 'Solicitud', 'x', 'ride_request', jsonb_build_object('ride_request_id', t.id('viaje_'||z))),
      (t.id('conductor_'||z), 'Aviso '||z, 'Cuerpo '||z, 'admin_announcement', '{"kind":"trip_integrity_warning","channel":"production"}');
    -- Dos viajes terminados con marca: uno del conductor y otro del que se fue.
    foreach k in array array['', '_movido'] loop
      insert into public.ride_requests(id, passenger_id, category, pickup_address, destination_address, destination_latitude, destination_longitude, proposed_fare, payment_method, zone_id, status, created_at)
        values (t.id('hecho'||k||'_'||z), t.id('pasajero_'||z), 'motorcycle', 'Calle '||z, 'Fin '||z, 8.44, -82.44, 5, 'cash', v_zone, 'driver_selected', now()-interval '1 day');
      insert into public.trips(id, ride_request_id, passenger_id, driver_id, status, final_fare, completed_at, created_at)
        values (t.id('trip'||k||'_'||z), t.id('hecho'||k||'_'||z), t.id('pasajero_'||z),
          t.id(case k when '' then 'conductor_' else 'movido_' end || z), 'completed', 5, now()-interval '1 day', now()-interval '1 day');
      insert into public.trip_integrity_flags(id, trip_id, driver_id, passenger_id, channel, zone_id, severity, reasons)
        values (t.id('marca'||k||'_'||z), t.id('trip'||k||'_'||z), t.id(case k when '' then 'conductor_' else 'movido_' end || z),
          t.id('pasajero_'||z), 'production', v_zone, 'high', '["route"]');
      insert into public.moto_umbrella_reports(id, trip_id, driver_id, passenger_id, channel, zone_id, had_umbrella)
        values (t.id('sombrilla'||k||'_'||z), t.id('trip'||k||'_'||z), t.id(case k when '' then 'conductor_' else 'movido_' end || z),
          t.id('pasajero_'||z), 'production', v_zone, false);
      insert into public.passenger_wait_suspensions(id, passenger_id, trip_id, driver_id, environment, zone_id, distance_km,
          eta_minutes, elapsed_minutes, occurrence, requires_admin, suspended_role)
        values (t.id('espera'||k||'_'||z), t.id('pasajero_'||z), t.id('trip'||k||'_'||z),
          t.id(case k when '' then 'conductor_' else 'movido_' end || z), 'production', v_zone, 3, 9, 4, 1, true, 'driver');
    end loop;
    insert into public.driver_integrity_state(driver_id, warnings_in_cycle) values (t.id('conductor_'||z), 1), (t.id('movido_'||z), 1);
    insert into public.driver_tutorials(id, title, video_path, zone_ids) values (t.id('video_'||z), 'Video '||z, 'videos/'||z||'.mp4', array[v_zone]);
    insert into public.app_social_links(audience, network, url, zone_id) values ('passenger','tiktok','https://tiktok.invalid/'||z, v_zone);
  end loop;
  insert into public.app_social_links(audience, network, url) values ('driver','facebook','https://facebook.invalid/general');
  insert into public.app_social_links(audience, network, url, country_code) values ('driver','instagram','https://instagram.invalid/pa','PA');
end $$;
insert into public.dynamic_pricing_channel_settings(channel, enabled, radius_km, window_minutes, min_requests, elevated_ratio,
  high_ratio, critical_ratio, elevated_multiplier, high_multiplier, critical_multiplier, max_multiplier, low_ratio, low_multiplier,
  low_min_drivers, updated_by)
values ('production', true, 1, 5, 3, 1.2, 2, 3, 1.1, 1.2, 1.35, 1.5, .5, .9, 2, t.id('principal'))
on conflict (channel) do update set updated_by = excluded.updated_by;
insert into public.driver_priority_settings(id) values (true) on conflict do nothing;
reset session_replication_role;

create table t.lecturas(k text primary key, permiso text, q text);
grant select on t.lecturas to anon, authenticated;
insert into t.lecturas(k, permiso, q)
select nombre || '_' || z, permiso, replace(replace(consulta, '{z}', t.id(z)::text), '{n}', z)
from unnest(array['david','otra']) z, (values
  ('reporte', 'reports.view', $q$public.admin_report_detail_v1('production','{z}',now()-interval '6 days',now()+interval '1 day')$q$),
  ('demanda', 'dynamic_pricing.view', $q$public.admin_demand_summary_v1('production','{z}',30)$q$),
  ('ajustes_demanda', 'dynamic_pricing.view', $q$public.admin_dynamic_pricing_qa_state_scoped('{z}','production')$q$),
  ('prioridad', 'driver_priority.view,drivers.view', $q$public.admin_driver_priority_state_scoped('production','{z}')$q$),
  ('resumen', 'manual_dispatch.view', $q$public.admin_dispatch_summary_v1('production','{z}')$q$),
  ('conductores', 'manual_dispatch.view', $q$public.admin_dispatch_driver_stats_v1('production','{z}')$q$),
  ('perdidas', 'manual_dispatch.view', $q$public.admin_dispatch_unserved_v1('production','{z}')$q$),
  ('solicitud', 'manual_dispatch.view', $q$public.admin_dispatch_request_drivers_v1('production',t.id('viaje_{n}'))$q$),
  ('marcas', 'integrity.view', $q$public.admin_trip_integrity_list('{z}','production','all')$q$),
  ('sancionados', 'integrity.view', $q$public.admin_driver_integrity_list('{z}','production')$q$),
  ('avisos', 'integrity.view', $q$public.admin_trip_integrity_notifications('{z}','production')$q$),
  ('recorrido', 'integrity.view', $q$public.admin_trip_integrity_trail(t.id('marca_{n}'))$q$),
  ('sombrillas', 'integrity.view', $q$public.admin_moto_comfort_reports_v1('{z}','production')$q$),
  ('videos', 'tutorials.view', $q$public.admin_driver_tutorials_v1('production','{z}')$q$)
) c(nombre, permiso, consulta);
insert into t.lecturas(k, permiso, q) values
  ('esperas', null, $q$public.admin_wait_suspensions_v1('production')$q$),
  ('redes', null, $q$public.admin_app_social_links_scope_v1(null)$q$);

create table t.antes(k text primary key, v jsonb);
grant all on t.antes to authenticated;
select t.como('principal');
do $$
declare l record; v jsonb;
begin
  for l in select * from t.lecturas loop
    execute 'select to_jsonb(' || l.q || ')' into v;
    insert into t.antes values (l.k, v);
  end loop;
end $$;
reset role;
