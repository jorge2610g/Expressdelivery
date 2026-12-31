-- Reportes, demanda, despacho manual, viajes sospechosos, tutoriales, redes y prioridad.
create or replace function t.leer(p_k text) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  execute 'select to_jsonb(' || (select q from t.lecturas where k = p_k) || ')' into v;
  return v;
end $$;
create or replace function t.sin_otra(p jsonb, p_msg text) returns void language plpgsql as $$
declare x record;
begin
  for x in select k, v from t.ids where k like '%\_otra' and k <> 'cliente_otra' and k !~ '^movido' loop
    perform t.ok(position(x.v::text in coalesce(p::text,'')) = 0, p_msg || ': se ve ' || x.k);
  end loop;
  perform t.ok(coalesce(p::text,'') !~ '(Conductor|Libre|Pasajero|Video|Calle|Fin|Aviso|Cuerpo) otra|/otra', p_msg || ': se ve algo de otra ciudad');
  -- «movido_otra» hoy es de esta ciudad y sí puede salir; «Movido david» hoy es de la otra.
  -- El que hoy es de otra ciudad no sale con nombre ni teléfono.
  perform t.ok(coalesce(p::text,'') !~ 'Movido david|611 ?00|"6160', p_msg || ': nombre o teléfono de quien se fue');
end $$;
grant execute on all functions in schema t to anon, authenticated;

-- 1) El principal ve exactamente lo mismo que antes.
select t.como('principal');
do $$
declare l record;
begin
  for l in select * from t.lecturas loop
    perform t.ok(t.leer(l.k) is not distinct from (select v from t.antes where k = l.k), 'principal igual: ' || l.k);
  end loop;
end $$;

-- 2) Sin permisos, con otro permiso, sin sesión y cualquiera con sesión: nada.
reset role;
select t.permisos('payments.view','trips.view','drivers.view','users.view','safety_sos.view','dashboard.view');
select t.como('operador');
select t.negado(format('select t.leer(%L)', k), 'otro permiso lee ' || k) from t.lecturas where permiso is not null;
select t.como('anon');
select t.negado(format('select t.leer(%L)', k), 'anon lee ' || k) from t.lecturas where k <> 'esperas';
select t.como('cliente_otra');
select t.negado(format('select t.leer(%L)', k), 'cualquiera lee ' || k) from t.lecturas where permiso is not null;

-- 3) Con «Ver»: su ciudad sí, la otra no, y sin datos de la otra.
reset role;
select t.permisos('reports.view','dynamic_pricing.view','driver_priority.view','drivers.view','manual_dispatch.view','trips.view',
  'integrity.view','tutorials.view','users.view');
select t.como('operador');
select t.ok(t.leer(k) is not null, 'ver: ' || k) from t.lecturas where k like '%\_david';
select t.negado(format('select t.leer(%L)', k), 'ver lee otra ciudad: ' || k) from t.lecturas where k like '%\_otra';
select t.sin_otra(t.leer(k), k) from t.lecturas where k like '%\_david' or k in ('esperas','redes');
select t.ok((t.leer('reporte_david')->>'total')::int = 4, 'reporte: solo los de su ciudad');
select t.ok((t.leer('ajustes_demanda_david') #>> '{settings,updated_by}') is null, 'demanda: sin quién la cambió');
select t.ok(jsonb_array_length(t.leer('esperas')) = 2, 'esperas: solo su ciudad');
select t.ok(t.leer('marcas_david')::text like '%Persona de otra ciudad%' and t.leer('conductores_david')::text like '%Persona de otra ciudad%'
  and t.leer('solicitud_david')::text like '%Persona de otra ciudad%', 'quien se fue, tapado');
select t.ok(public.admin_driver_tutorials_v1(null,null) #>> '{zones,0,id}' = t.id('david')::text
  and jsonb_array_length(public.admin_driver_tutorials_v1(null,null)->'zones') = 1
  and jsonb_array_length(public.admin_driver_tutorials_v1(null,null)->'tutorials') = 1, 'videos: solo su ciudad');
select t.negado(q, 'Prueba: ' || q) from unnest(array[
  $$select public.admin_report_detail_v1('preview',t.id('david'),now()-interval '1 day',now())$$,
  $$select public.admin_demand_summary_v1('preview',t.id('david'),30)$$,
  $$select public.admin_driver_priority_state_scoped('preview',t.id('david'))$$,
  $$select public.admin_dispatch_summary_v1('preview',t.id('david'))$$,
  $$select public.admin_trip_integrity_list(t.id('david'),'preview','all')$$,
  $$select public.admin_driver_tutorials_v1('preview',t.id('david'))$$]) q;
-- Sin «Viajes» no salen los pasajeros; sin «Conductores», ni nombres ni teléfonos de conductores.
reset role;
select t.permisos('manual_dispatch.view');
select t.como('operador');
select t.ok(t.leer('perdidas_david')::text !~ 'Pasajero david', 'despacho sin Viajes: sin pasajeros');
select t.ok(t.leer('conductores_david')::text !~ 'Conductor david|611', 'despacho sin Conductores: sin nombres');
select t.negado($$select t.leer('prioridad_david')$$, 'prioridad sin permisos');
select t.negado($$select public.admin_available_drivers_v2('production')$$, 'despacho solo no saca teléfonos');

-- Escrituras: nombre, permiso que la abre, en su ciudad y sobre la otra.
reset role;
create table t.escrituras(k text primary key, permiso text, david text, otra text);
grant select on t.escrituras to authenticated, anon;
insert into t.escrituras(k, permiso, david, otra)
select nombre, permiso, replace(replace(c, '{z}', t.id('david')::text), '{n}', 'david'),
                        replace(replace(c, '{z}', t.id('otra')::text), '{n}', 'otra')
from (values
  ('asignar', 'manual_dispatch.create,trips.view', $q$select public.admin_service_action_v1('production',t.id('viaje_{n}'),'assign',t.id('conductor_{n}'))$q$),
  ('revisar', 'integrity.review', $q$select public.admin_trip_integrity_review(t.id('marca_{n}'),'confirmed','nota')$q$),
  ('sancionar', 'integrity.review', $q$select public.admin_driver_integrity_action(t.id('conductor_{n}'),'suspend_days',2,'nota')$q$),
  ('bloquear_plus', 'integrity.review', $q$select public.admin_moto_comfort_set_blocked_v1(t.id('conductor_{n}'),true)$q$),
  ('sombrilla', 'integrity.review', $q$select public.admin_moto_umbrella_dismiss_v1(t.id('sombrilla_{n}'),true)$q$),
  ('video_nuevo', 'tutorials.edit', $q$select public.admin_save_driver_tutorial_v1(null,'Nuevo','', '{}','general','videos/n-{n}.mp4',null,10,array['{z}'::uuid],1,true,false,'production')$q$),
  ('video', 'tutorials.edit', $q$select public.admin_save_driver_tutorial_v1(t.id('video_{n}'),'Cambiado','', '{}','general',null,null,null,array['{z}'::uuid],1,false,false,'production')$q$),
  ('video_borrar', 'tutorials.edit', $q$select public.admin_delete_driver_tutorial_v1(t.id('video_{n}'))$q$),
  ('redes', 'dashboard.edit_social_links', $q$select public.admin_app_social_links_save_v1('passenger','facebook','https://f.invalid/x',null,'{z}')$q$)
) e(nombre, permiso, c);
create or replace function t.orden() returns setof t.escrituras language sql stable as
  $$ select * from t.escrituras order by array_position(array['video_borrar'], k) nulls first, k $$;
grant execute on all functions in schema t to anon, authenticated;

-- «Ver» no escribe nada; anónimo y cualquiera con sesión, tampoco.
select t.permisos('manual_dispatch.view','trips.view','integrity.view','tutorials.view','dashboard.view','reports.view');
select t.como('operador');
select t.negado(david, '«Ver» escribe: ' || k) from t.orden() where k <> 'asignar';
do $$ begin
  begin perform public.admin_service_action_v1('production',t.id('viaje_david'),'assign',t.id('conductor_david'));
    raise exception 'FALLA: «Ver» asigna';
  exception when others then if sqlerrm like 'FALLA%' then raise; end if; end;
end $$;
select t.negado($$select public.admin_assign_ride_v2(t.id('viaje_david'),t.id('conductor_david'),null,'production')$$, '«Ver» asigna directo');
select t.como('anon');
select t.negado(david, 'anon escribe: ' || k) from t.orden();
select t.como('cliente');
select t.negado(david, 'cualquiera escribe: ' || k) from t.orden() where k <> 'asignar';
select t.negado($$select public.admin_assign_ride_v2(t.id('viaje_david'),t.id('conductor_david'),null,'production')$$, 'cualquiera asigna');

-- 4) Con sus permisos: la otra ciudad nunca, y nada de lo que es del principal.
reset role;
select t.permisos('manual_dispatch.view','manual_dispatch.create','trips.view','drivers.view','integrity.view','integrity.review',
  'tutorials.view','tutorials.edit','dashboard.view','dashboard.edit_social_links','reports.view','reports.export',
  'dynamic_pricing.view','dynamic_pricing.edit','driver_priority.view','driver_priority.edit');
select t.como('operador');
do $$
declare e record;
begin
  for e in select * from t.orden() loop
    begin
      execute e.otra;
      raise exception 'FALLA: sobre otra ciudad: %', e.k;
    exception when others then
      if sqlerrm like 'FALLA%' then raise; end if;
    end;
  end loop;
end $$;
select t.negado(q, 'no permitido: ' || q) from unnest(array[
  $$select public.admin_assign_ride_v2(t.id('viaje_otra'),t.id('conductor_otra'),null,'production')$$,
  $$select public.admin_assign_ride_v2(t.id('viaje_david'),t.id('conductor_otra'),null,'production')$$,
  $$select public.admin_assign_ride_v2(t.id('viaje_david'),t.id('conductor_david'),9,'production')$$,
  $$select public.admin_assign_ride_v2(t.id('propuesta_david'),t.id('conductor_david'),null,'production')$$,
  $$select public.admin_assign_ride_v2(t.id('viaje_david'),t.id('conductor_david'),null,'preview')$$,
  $$select public.admin_assign_ride(t.id('viaje_david'),t.id('conductor_david'),null)$$,
  $$select public.admin_trip_integrity_review(t.id('marca_movido_david'),'confirmed','x')$$,
  $$select public.admin_driver_integrity_action(t.id('movido_david'),'suspend_days',2,'x')$$,
  $$select public.admin_moto_umbrella_dismiss_v1(t.id('sombrilla_movido_david'),true)$$,
  $$select public.admin_report_summary_v2('production',now()-interval '1 day',now())$$,
  $$select public.admin_update_dynamic_pricing_settings('production',false)$$,
  $$select public.admin_update_driver_priority_settings_v2('production',true,true,80,55,1,1,1,1,1,1,1)$$,
  $$select public.admin_app_social_links_save_v1('passenger','facebook','https://f.invalid/g',null,null)$$,
  $$select public.admin_app_social_links_save_v1('passenger','facebook','https://f.invalid/p','PA',null)$$,
  $$select public.admin_app_download_link_update('web','https://x.invalid',true)$$,
  $$select public.admin_save_driver_tutorial_v1(null,'Todas','', '{}','general','videos/t.mp4',null,1,'{}',1,true,false,'production')$$,
  $$select public.admin_save_driver_tutorial_v1(t.id('video_otra'),'Robo','', '{}','general',null,null,null,array[t.id('david')],1,true,false,'production')$$,
  $$select public.admin_save_driver_tutorial_v1(null,'Prueba','', '{}','general','videos/p.mp4',null,1,array[t.id('david')],1,true,false,'preview')$$,
  $$select public.admin_feature_switch_scope_set_v1('driver_tutorials_required_enabled','production',null,t.id('david'),true)$$
]) q;
do $$
declare e record;
begin
  for e in select * from t.orden() loop
    begin execute e.david; exception when others then raise exception 'FALLA: operador no puede % (%)', e.k, sqlerrm; end;
  end loop;
end $$;
reset role;
select t.ok((select driver_id from public.trips where ride_request_id=t.id('viaje_david')) = t.id('conductor_david'), 'asignado en su ciudad');
select t.ok((select final_fare from public.trips where ride_request_id=t.id('viaje_david')) = 4, 'con el precio del viaje');
select t.ok(not exists(select 1 from public.trips where ride_request_id in (t.id('viaje_otra'),t.id('propuesta_david'))), 'los demás sin asignar');
select t.ok((select review_status from public.trip_integrity_flags where id=t.id('marca_otra')) = 'open'
  and (select review_status from public.trip_integrity_flags where id=t.id('marca_movido_david')) = 'open', 'marcas ajenas intactas');
select t.ok((select title from public.driver_tutorials where id=t.id('video_otra')) = 'Video otra'
  and not exists(select 1 from public.driver_tutorials where id=t.id('video_david')), 'videos: solo el suyo');

-- Lo que hizo el operador quedó en el registro; lo del principal, como antes (sin estas líneas).
select t.ok((select count(*) from public.admin_audit_log where admin_user_id=t.id('operador') and action=a) >= 1, 'registro: ' || a)
  from unnest(array['operator_integrity_review','operator_integrity_suspend_days','operator_moto_comfort_blocked','operator_umbrella_dismiss']) a;
select t.como('principal');
select public.admin_trip_integrity_review(t.id('marca_otra'),'cleared','x');
select public.admin_moto_comfort_set_blocked_v1(t.id('conductor_otra'),true);
select public.admin_moto_umbrella_dismiss_v1(t.id('sombrilla_otra'),true);
reset role;
select t.ok(not exists(select 1 from public.admin_audit_log where admin_user_id=t.id('principal')
  and action in ('operator_integrity_review','operator_moto_comfort_blocked','operator_umbrella_dismiss')), 'principal sin registro nuevo');

-- La lista de a quién asignar: solo con el permiso de asignar o reasignar eso.
select t.permisos('trips.view','delivery.view','drivers.view','manual_dispatch.view');
select t.como('operador');
select t.negado($$select public.admin_service_drivers_v1('production',t.id('propuesta_david'))$$, 'lista sin permiso de asignar');
reset role;
select t.permisos('trips.view','delivery.view','delivery.assign','delivery.reassign');
select t.como('operador');
select t.negado($$select public.admin_service_drivers_v1('production',t.id('propuesta_david'))$$, 'permisos de envíos no listan para viajes');
reset role;
select t.permisos('trips.view','trips.reassign');
select t.como('operador');
select t.ok(public.admin_service_drivers_v1('production',t.id('propuesta_david')) is not null, 'con reasignar viajes');
select t.negado($$select public.admin_service_drivers_v1('production',t.id('propuesta_otra'))$$, 'lista de otra ciudad');
reset role;
select t.permisos('trips.view','manual_dispatch.view','manual_dispatch.create');
select t.como('operador');
select t.ok(public.admin_service_drivers_v1('production',t.id('propuesta_david')) is not null, 'con despacho manual');
select t.como('principal');
select t.ok(public.admin_service_drivers_v1('production',t.id('propuesta_otra')) is not null, 'principal igual');
reset role;

-- Un video de varias ciudades (si alguna vez existiera) no lo borra el operador.
alter table public.driver_tutorials drop constraint driver_tutorials_una_ciudad;
insert into public.driver_tutorials(id, title, video_path, zone_ids)
  values (t.id('video_david'), 'Varias', 'videos/varias.mp4', array[t.id('david'), t.id('otra')]);
select t.permisos('tutorials.view','tutorials.edit');
select t.como('operador');
select t.negado($$select public.admin_delete_driver_tutorial_v1(t.id('video_david'))$$, 'borra video de varias ciudades');
reset role;
delete from public.driver_tutorials where id=t.id('video_david');

-- Archivos de video: sube; borra solo lo suyo y sin usar.
grant usage on schema storage to authenticated;
grant select, insert, delete on storage.objects to authenticated;
-- En la copia local otras políticas de archivos piden tablas sin permisos: se quitan para probar estas.
do $$
declare p record;
begin
  for p in select policyname from pg_policies where schemaname='storage' and tablename='objects' and policyname not like 'driver\_tutorials%' loop
    execute format('drop policy %I on storage.objects', p.policyname);
  end loop;
end $$;
select t.permisos('tutorials.view','tutorials.edit');
select t.como('operador');
insert into storage.objects(bucket_id,name,owner_id) values ('driver-tutorials','videos/op.mp4',t.id('operador')::text);
reset role;
select t.ok(exists(select 1 from pg_policies where policyname='driver_tutorials_operator_insert' and cmd='INSERT')
  and exists(select 1 from pg_policies where policyname='driver_tutorials_operator_delete' and cmd='DELETE'), 'políticas de video');
select t.como('operador');
select t.ok(public.admin_tutorial_operator_v1() and public.admin_tutorial_path_used_v1('videos/otra.mp4')
  and not public.admin_tutorial_path_used_v1('videos/op.mp4'), 'ayudas de video');
reset role;
select t.permisos('tutorials.view');
select t.como('operador');
select t.negado($$insert into storage.objects(bucket_id,name) values ('driver-tutorials','videos/no.mp4')$$, '«Ver» sube');

-- Lo que un operador ya tenía marcado vale en cuanto el módulo está listo.
reset role;
select t.permisos('manual_dispatch.view','manual_dispatch.create');
select t.como('operador');
select t.ok(public.admin_access_context()->'allowed_modules' ? 'manual_dispatch', 'módulo visible');
-- Sin el módulo preparado, ni con permisos.
reset role;
update public.admin_operator_module_capabilities set runtime_ready=false
where module_key in ('reports','dynamic_pricing','manual_dispatch','integrity','tutorials','driver_priority');
select t.permisos('reports.view','dynamic_pricing.view','driver_priority.view','drivers.view','manual_dispatch.view','integrity.view','tutorials.view');
select t.como('operador');
select t.negado(format('select t.leer(%L)', k), 'sin preparar lee ' || k) from t.lecturas where k like '%\_david';
reset role;
