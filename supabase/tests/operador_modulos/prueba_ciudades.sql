-- «Servicios y precios», «Ciudades» y aliados para el operador de zona.
create or replace function t.leer(p_k text) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  execute 'select to_jsonb(' || (select q from t.lecturas where k = p_k) || ')' into v;
  return v;
end $$;
create or replace function t.sin_otra(p jsonb, p_msg text) returns void language plpgsql as $$
declare x record;
begin
  -- Los dos «movido» quedan fuera de la búsqueda por identificador: se comprueba el enmascarado aparte.
  for x in select k, v from t.ids where k like '%\_otra' and k not in ('cliente_otra') loop
    perform t.ok(position(x.v::text in coalesce(p::text,'')) = 0, p_msg || ': se ve ' || x.k);
  end loop;
  perform t.ok(coalesce(p::text,'') !~ '(Conductor|Movido|Lugar|Noche|Barrio|Aliado) otra|config-|60000002|61000002', p_msg || ': se ve algo de otra ciudad');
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
select t.ok(public.admin_fare_list('production') = (select v from t.antes where k='tarifas'), 'principal: tarifas');
select t.ok(public.admin_country_list() = (select v from t.antes where k='paises'), 'principal: países');
select t.ok(public.admin_payment_method_catalog_list() = (select v from t.antes where k='catalogo'), 'principal: métodos');

-- 2) Sin permisos, con otro permiso, sin sesión y cualquiera con sesión: nada.
reset role;
select t.permisos('payments.view');
select t.como('operador');
select t.negado(format('select t.leer(%L)', k), 'otro permiso lee ' || k) from t.lecturas;
select t.negado('select public.admin_fare_list(''production'')', 'otro permiso: tarifas');
select t.negado('select public.admin_country_list()', 'otro permiso: países');
select t.negado('select public.admin_payment_method_catalog_list()', 'otro permiso: métodos');
select t.como('anon');
select t.negado(format('select t.leer(%L)', k), 'anon lee ' || k) from t.lecturas;
select t.como('cliente_otra');
select t.negado(format('select t.leer(%L)', k), 'cualquiera lee ' || k) from t.lecturas;

-- 3) Con «Ver»: su ciudad sí, la otra no.
reset role;
select t.permisos('services.view','zones.view','fares.view','drivers.view','partners.view');
select t.como('operador');
select t.ok(t.leer(k) is not null, 'ver: ' || k) from t.lecturas where k like '%\_david';
select t.negado(format('select t.leer(%L)', k), 'ver lee otra ciudad: ' || k) from t.lecturas where k like '%\_otra';
select t.sin_otra(t.leer(k), k) from t.lecturas where k like '%\_david' and k not like 'pagos\_david';
select t.ok(t.leer('pagos_david') #>> '{0,public_config}' is null, 'ver: métodos sin configuración');
select t.ok(jsonb_array_length(t.leer('pagos_david')) = 1, 'ver: solo los métodos de su ciudad');
select t.sin_otra(public.admin_fare_list('production'), 'tarifas');
select t.ok(jsonb_array_length(public.admin_fare_list('production')) = 2, 'ver: su tarifa y la de respaldo');
select t.ok(jsonb_array_length(public.admin_country_list()) = 1
  and public.admin_country_list() #>> '{0,country_code}' = 'PA'
  and public.admin_country_list() #>> '{0,zones_total}' is null, 'ver: solo su país, sin conteos');
select t.ok(public.admin_payment_method_catalog_list()::text !~ 'credential|created_at', 'ver: catálogo recortado');
select t.ok(t.leer('pagos_aliado_david')::text like '%Persona de otra ciudad%'
  and position(t.id('movido_david')::text in t.leer('pagos_aliado_david')::text) = 0, 'ver: conductor que se fue, tapado');
select t.sin_otra(t.leer('tablero_david'), 'tablero');
select t.negado('select public.admin_fare_list(''preview'')', 'ver: tarifas de Prueba');
select t.negado($$select public.admin_zone_service_list_env_v1(t.id('david'),'preview')$$, 'ver: servicios de Prueba');
select t.negado($$select public.admin_special_fare_list(t.id('david'),'preview')$$, 'ver: lugares de Prueba');
select t.negado($$select public.admin_zone_extras_get_v1(t.id('otra'),'production')$$, 'ver: adicionales de otra');
reset role;

-- Escrituras: nombre, permiso que la abre, en su ciudad y sobre la otra.
create table t.escrituras(k text primary key, permiso text, david text, otra text);
grant select on t.escrituras to authenticated, anon;
insert into t.escrituras(k, permiso, david, otra)
select nombre, permiso, replace(replace(c, '{z}', t.id('david')::text), '{n}', 'david'),
                        replace(replace(c, '{z}', t.id('otra')::text), '{n}', 'otra')
from (values
  ('servicio', 'services.edit', $q$select public.admin_set_zone_service_env_v1('production','{z}','motorcycle',true,true,true,true,true,true,7)$q$),
  ('servicio_v0', 'services.edit', $q$select public.admin_set_zone_service('{z}','motorcycle',true,true,true,true,true,true,7)$q$),
  ('muy_pronto', 'services.edit', $q$select public.admin_set_zone_service_coming_soon_env_v1('production','{z}','motorcycle',false)$q$),
  ('muy_pronto_v1', 'services.edit', $q$select public.admin_set_zone_service_coming_soon_v1('{z}','motorcycle',false)$q$),
  ('portada', 'services.edit', $q$select public.admin_update_zone_landing_order_env_v1('{z}','production','["ride"]')$q$),
  ('barra', 'zones.edit', $q$select public.admin_set_zone_service_bar_order_v1('{z}','production',array['ride','restaurants','delivery','markets'])$q$),
  ('modo_precio', 'fares.edit', $q$select public.admin_set_zone_service_price_mode_env_v1('production','{z}','motorcycle','both')$q$),
  ('tarifa', 'fares.edit', $q$select public.admin_upsert_fare_rule(t.id('tarifa_{n}'),'zone_service','motorcycle','{z}',3,1,0,3,1,5,true,'offer','production')$q$),
  ('tarifa_nueva', 'fares.edit', $q$select public.admin_upsert_fare_rule(null,'zone_service','parcel','{z}',3,1,0,3,1,5,true,'fixed','production')$q$),
  ('tramos', 'fares.edit', $q$select public.admin_distance_fare_steps_replace('{z}','motorcycle','[{"up_to_km":2,"fare":4}]','production')$q$),
  ('lugar', 'fares.edit', $q$select public.admin_upsert_special_fare_zone(t.id('lugar_{n}'),'{z}','L','custom','*',
     '[{"lat":1,"lng":1},{"lat":1,"lng":2},{"lat":2,"lng":2}]',5,1,true,null,'*','production')$q$),
  ('horario', 'fares.edit', $q$select public.admin_fare_time_rule_upsert(t.id('horario_{n}'),'{z}','motorcycle','H','22:00','05:00','{1}',2,2,0,2,true,'production')$q$),
  ('cancelacion', 'fares.edit', $q$select public.admin_zone_cancellation_fee_set('{z}',true,2,2,'production')$q$),
  ('aumentos', 'fares.edit', $q$select public.admin_driver_quick_offer_set('{z}','*',1,2,3,'production')$q$),
  ('adicionales', 'fares.money,fares.edit', $q$select public.admin_zone_extras_save_v1('{z}','production',
     '{"version":0,"settings":{"daily_cap":10,"driver_daily_max":2,"days":[1],"pays_rides":true,"pays_parcels":false},
       "demand":{"on":false,"min_passengers":2,"window_minutes":10,"radius_m":500,"min_amount":1,"max_amount":2,"hold_minutes":10,"daily_cap":5,"start_minute":0,"end_minute":100},
       "places":[],"slots":[]}')$q$),
  ('barrio', 'fares.money,fares.edit', $q$select public.admin_zone_extras_place_set_v1(t.id('barrio_{n}'), true)$q$),
  ('trabajo', 'fares.money,fares.edit', $q$select public.admin_driver_work_save_v1('{z}','production',
     (public.admin_driver_work_get_v1('{z}','production')->>'version')::int, '{"percent":5,"debt_limit":3,"parcels_commission":false}')$q$),
  ('aliado', 'partners.edit', $q$select public.admin_upsert_partner(t.id('aliado_{n}'),'{z}','aliado_{n}','Aliado','syndicate','active',10,'','','','')$q$),
  ('aliado_marca', 'partners.edit', $q$select public.partner_save_branding(t.id('aliado_{n}'),'Aliado','', '#112233')$q$),
  ('comision', 'partners.money,partners.edit', $q$select public.admin_upsert_partner(t.id('aliado_{n}'),'{z}','aliado_{n}','Aliado','syndicate','active',25,'','','','')$q$),
  ('corte', 'partners.money', $q$select public.admin_create_partner_settlement(t.id('aliado_{n}'), null, null, 'x')$q$),
  ('corte_pagado', 'partners.money', $q$select public.admin_mark_partner_settlement_paid(
     (select id from public.partner_settlements where partner_id=t.id('aliado_{n}') order by id limit 1), 'ref', null)$q$),
  -- Al final: borrados.
  ('evento', 'fares.money,fares.edit', $q$select public.admin_zone_extras_demand_stop_v1(t.id('evento_{n}'))$q$),
  ('horario_borrar', 'fares.edit', $q$select public.admin_fare_time_rule_delete(t.id('horario_{n}'),'production')$q$)
) e(nombre, permiso, c);
-- La fila del corte la lee la consulta, no la función: para el operador va por una ayuda.
create or replace function t.corte(p_k text) returns bigint language sql stable security definer as
  $$ select id from public.partner_settlements where partner_id=t.id(p_k) order by id limit 1 $$;
update t.escrituras set david = regexp_replace(david, '\(select id from public\.partner_settlements[^)]*\)[^)]*\)', 't.corte(''aliado_david'')'),
  otra = regexp_replace(otra, '\(select id from public\.partner_settlements[^)]*\)[^)]*\)', 't.corte(''aliado_otra'')')
  where k = 'corte_pagado';
grant execute on all functions in schema t to anon, authenticated;

create or replace function t.orden() returns setof t.escrituras language sql stable as
  $$ select * from t.escrituras order by array_position(array['evento','horario_borrar','adicionales'], k) nulls first, k $$;

-- «Ver» no escribe nada; anónimo y cualquiera con sesión, tampoco.
select t.como('operador');
select t.negado(david, '«Ver» escribe: ' || k) from t.orden();
select t.como('anon');
select t.negado(david, 'anon escribe: ' || k) from t.orden();
select t.como('cliente');
select t.negado(david, 'cualquiera escribe: ' || k) from t.orden();

-- 4) Cada permiso solo abre lo suyo, y nunca sobre la otra ciudad.
reset role;
create or replace function t.probar(p_perm text) returns void language plpgsql as $$
declare e record;
begin
  reset role;
  update public.admin_users set allowed_permissions = string_to_array(p_perm, ','),
    allowed_modules = array(select distinct split_part(k,'.',1) from unnest(string_to_array(p_perm, ',')) k)
  where user_id = t.id('operador');
  perform t.como('operador');
  for e in select * from t.orden() loop
    perform t.negado(e.otra, p_perm || ' sobre otra ciudad: ' || e.k);
    -- Lo que no es de este permiso sigue cerrado también en su ciudad.
    if not (string_to_array(e.permiso, ',') <@ string_to_array(p_perm, ',')) then
      perform t.negado(e.david, p_perm || ' abre de más: ' || e.k);
    end if;
  end loop;
end $$;
grant execute on all functions in schema t to anon, authenticated;
select t.probar('services.view,services.edit');
reset role;
select t.probar('zones.view,fares.view,partners.view,drivers.view');
reset role;
select t.probar('fares.view,fares.edit');
reset role;
select t.probar('fares.view,fares.money');
reset role;
select t.probar('partners.view,partners.edit');
reset role;
select t.probar('partners.view,partners.money');

-- 5) Con sus permisos de cambiar: su ciudad sí.
reset role;
select t.permisos('services.view','services.edit','zones.view','zones.edit','fares.view','fares.edit','fares.money',
  'partners.view','partners.edit','partners.money','drivers.view');
select t.como('operador');
do $$
declare e record;
begin
  for e in select * from t.orden() loop
    begin execute e.david; exception when others then raise exception 'FALLA: operador no puede % (%)', e.k, sqlerrm; end;
    perform t.negado(e.otra, 'todo sobre otra ciudad: ' || e.k);
  end loop;
end $$;

-- Cambiar ofertas/precio fijo de un servicio pide «tarifas».
reset role;
select t.permisos('services.view','services.edit');
select t.como('operador');
select t.negado($$select public.admin_set_zone_service_env_v1('production',t.id('david'),'motorcycle',true,true,true,false,true,true,7)$$,
  'servicios sin tarifas cambia las ofertas');
-- Con «tarifas»: ni respaldo, ni ajenos, ni Prueba, ni redondeo, ni mover registros.
reset role;
select t.permisos('fares.view','fares.edit','fares.money','zones.view','zones.edit','services.view','services.edit','partners.view','partners.edit','partners.money');
select t.como('operador');
select t.negado($$select public.admin_upsert_fare_rule(null,'global',null,null,1,1,0,1,1,0,true,'offer','production')$$, 'tarifa general');
select t.negado($$select public.admin_upsert_fare_rule(null,'service','motorcycle',null,1,1,0,1,1,0,true,'offer','production')$$, 'tarifa de respaldo');
select t.negado($$select public.admin_upsert_fare_rule(t.id('tarifa_global'),'zone_service','motorcycle',t.id('david'),1,1,0,1,1,0,true,'offer','production')$$, 'apropiarse la general');
select t.negado($$select public.admin_upsert_fare_rule(t.id('tarifa_otra'),'zone_service','motorcycle',t.id('david'),1,1,0,1,1,0,true,'offer','production')$$, 'apropiarse tarifa ajena');
select t.negado($$select public.admin_upsert_fare_rule(null,'zone_service','parcel',t.id('david'),1,1,0,1,1,0,true,'offer','preview')$$, 'tarifa de Prueba');
select t.negado($$select public.admin_upsert_special_fare_zone(t.id('lugar_otra'),t.id('david'),'L','custom','*',
  '[{"lat":1,"lng":1},{"lat":1,"lng":2},{"lat":2,"lng":2}]',5,1,true,null,'*','production')$$, 'apropiarse lugar ajeno');
select t.negado($$select public.admin_upsert_partner(t.id('aliado_otra'),t.id('david'),'aliado_otra','X','syndicate','active',10,'','','','')$$, 'apropiarse aliado ajeno');
do $$ begin
  begin perform public.admin_fare_time_rule_upsert(t.id('horario_otra'),t.id('david'),'motorcycle','H','01:00','02:00','{2}',2,2,0,2,true,'production');
    raise exception 'FALLA: movió un horario ajeno';
  exception when others then if sqlerrm like 'FALLA%' then raise; end if; end;
end $$;
select t.negado($$select public.admin_fare_rounding_set('USD',1.00,'production')$$, 'redondeo');
-- Restaurante y Súper no se ponen ni se quitan de la portada.
select t.negado($$select public.admin_update_zone_landing_order_env_v1(t.id('david'),'production','["ride","market"]')$$, 'pone market');
reset role;
update public.service_zones set passenger_landing_order='["ride","market"]' where id=t.id('david');
select t.como('operador');
select t.negado($$select public.admin_update_zone_landing_order_env_v1(t.id('david'),'production','["ride"]')$$, 'quita market');
select public.admin_update_zone_landing_order_env_v1(t.id('david'),'production','["market","ride","delivery"]');
-- Los cortes, sin quién los creó o pagó.
select t.ok(public.admin_partner_settlement_list(t.id('aliado_david'))::text !~ 'created_by|paid_by'
  and public.admin_partner_dashboard(t.id('aliado_david'))::text !~ 'created_by|paid_by', 'cortes sin personas del equipo');
reset role;
select t.ok((select label ~ 'Encender o apagar servicios' from public.admin_permission_catalog where key='zones.edit'), 'etiqueta zones.edit');
select t.ok((select sensitive from public.admin_permission_catalog where key='fares.money'), 'fares.money sensible');
select t.como('operador');
-- Solo del principal.
select t.negado(q, 'solo principal: ' || q) from unnest(array[
  $$select public.admin_set_zone_market_module_v1(t.id('david'),'production','markets','hidden')$$,
  $$select public.admin_upsert_service(null,'nuevo','N','','x','car',true,true,true,true,true,true,1)$$,
  $$select public.admin_zone_coverage_save('production',t.id('david'),'D','D','','PA',true,true,8.4,-82.4,15,'david','USD','radius',null)$$,
  $$select public.admin_update_zone_landing(t.id('david'),'auto','ride','t','s','["ride"]')$$,
  $$select public.admin_open_zone_market_v1(t.id('david'),'production')$$,
  $$select public.admin_marketplace_update_settings(true,true,'a','b','c','d')$$,
  $$select public.admin_security_zone_list()$$,
  $$select public.admin_upsert_security_zone(null,'n','red','both',3,'[[1,1],[1,2],[2,2]]','',true,'David','Panamá')$$,
  $$select public.admin_partner_member_list(t.id('aliado_david'))$$,
  $$select public.admin_assign_partner_member_by_email(t.id('aliado_david'),'cliente@prueba.invalid','owner',true)$$,
  $$select public.admin_set_partner_member_active(t.id('aliado_david'),t.id('cliente'),false)$$,
  $$select public.admin_feature_switch_scope_set_v1('driver_zone_extras_enabled','production',null,t.id('david'),true)$$,
  $$select public.admin_demand_summary_v1('production',t.id('david'),30)$$,
  $$select public.admin_update_dynamic_pricing_settings('production',true)$$
]) q;
-- Lo guardado quedó en su ciudad y la otra intacta.
reset role;
select t.ok((select count(*) from public.fare_rules where zone_id=t.id('otra') and channel='production') = 1, 'la otra: sin tarifas nuevas');
select t.ok((select base_fare from public.fare_rules where id=t.id('tarifa_otra')) = 2, 'la otra: tarifa intacta');
select t.ok((select base_fare from public.fare_rules where id=t.id('tarifa_david')) = 3, 'la suya: tarifa cambiada');
select t.ok((select commission_percent from public.partner_organizations where id=t.id('aliado_otra')) = 10, 'la otra: aliado intacto');
select t.ok((select enabled from public.zone_service_catalog_base where zone_id=t.id('david') and service_key='motorcycle' and channel='preview') = false,
  'Prueba sin cambios');
-- Logo del aliado: solo el de su ciudad.
select t.como('operador');
select t.ok(public.admin_partner_operator_logo_v1(t.id('aliado_david')::text||'/logo.jpg'), 'logo de su aliado');
select t.ok(not public.admin_partner_operator_logo_v1(t.id('aliado_otra')::text||'/logo.jpg')
  and not public.admin_partner_operator_logo_v1('cualquiera/logo.jpg'), 'logo ajeno');
reset role;
select t.ok(exists(select 1 from pg_policies where policyname='partner_logo_operator_write' and cmd='INSERT'), 'política del logo');
-- Sin el módulo preparado, ni con permisos.
update public.admin_operator_module_capabilities set runtime_ready=false where module_key in ('services','zones','fares','partners');
select t.como('operador');
select t.negado(format('select t.leer(%L)', k), 'sin preparar lee ' || k) from t.lecturas where k like '%\_david';
reset role;
