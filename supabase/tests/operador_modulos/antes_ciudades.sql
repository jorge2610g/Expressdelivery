-- Datos inventados en DOS ciudades (David, la del operador, y «otra») y foto de lo que ve el
-- principal en cada función de lectura antes de migrar.
insert into t.ids(k)
select k || '_' || z from unnest(array['lugar','horario','barrio','evento','barrio_nuevo','aliado','corte','tarifa','conductor','movido']) k,
  unnest(array['david','otra']) z
union select 'tarifa_global'
on conflict do nothing;
select t.persona(k || '_' || z) from unnest(array['conductor','movido']) k, unnest(array['david','otra']) z;
update public.service_zones set currency_code='USD', country_code='PA', active=true,
  center_latitude=8.43, center_longitude=-82.43, radius_km=15, coverage_mode='radius' where id=t.id('david');
update public.service_zones set currency_code='BOB', country_code='BO', active=true,
  center_latitude=-14.83, center_longitude=-64.9, radius_km=15, coverage_mode='radius' where id=t.id('otra');
insert into public.account_runtime_bindings(user_id, environment)
select v, 'production' from t.ids where k in ('principal','operador','cliente','cliente_otra')
  or k like 'conductor\_%' or k like 'movido\_%'
on conflict (user_id) do update set environment='production';

set session_replication_role = replica;
update public.service_zones set passenger_landing_order='["ride","delivery"]' where id in (t.id('david'),t.id('otra'));
insert into public.service_catalog(service_key,name) values ('motorcycle','Moto'),('parcel','Envíos') on conflict do nothing;
insert into public.payment_method_catalog(provider_key,display_name) values ('cash_demo','Efectivo demo') on conflict do nothing;
insert into public.fare_rules(id,scope_type,service_key,zone_id,base_fare,per_km,channel)
  values (t.id('tarifa_global'),'global',null,null,9,9,'production');
do $$
declare z text; v_zone uuid; n int := 0; v_lat numeric; v_lng numeric; v_poly jsonb;
begin
  foreach z in array array['david','otra'] loop
    n := n + 1; v_zone := t.id(z);
    select center_latitude, center_longitude into v_lat, v_lng from public.service_zones where id=v_zone;
    v_poly := jsonb_build_array(jsonb_build_array(v_lat,v_lng), jsonb_build_array(v_lat+0.01,v_lng),
      jsonb_build_array(v_lat+0.01,v_lng+0.01));
    update public.users set full_name = 'Conductor '||z, phone = '6000000'||n where id = t.id('conductor_'||z);
    update public.users set full_name = 'Movido '||z, phone = '6100000'||n where id = t.id('movido_'||z);
    insert into public.driver_profiles(id, zone_id, approval_status) values
      (t.id('conductor_'||z), v_zone, 'approved'),
      -- «movido»: pagó al aliado de esta ciudad y hoy es de la otra.
      (t.id('movido_'||z), t.id(case z when 'david' then 'otra' else 'david' end), 'approved');
    insert into public.zone_service_catalog_base(zone_id,service_key,channel,enabled,passenger_visible,driver_visible)
      values (v_zone,'motorcycle','production',true,true,true), (v_zone,'motorcycle','preview',false,false,false);
    insert into public.fare_rules(id,scope_type,service_key,zone_id,base_fare,per_km,channel)
      values (t.id('tarifa_'||z),'zone_service','motorcycle',v_zone,n,n,'production');
    insert into public.zone_distance_fare_steps(channel,zone_id,service_key,up_to_km,fare) values ('production',v_zone,'motorcycle',3,n);
    insert into public.fare_special_zones(id,zone_id,name,zone_type,service_key,polygon,fixed_fare,channel)
      values (t.id('lugar_'||z), v_zone,'Lugar '||z,'custom','*',
        jsonb_build_array(jsonb_build_object('lat',v_lat,'lng',v_lng),jsonb_build_object('lat',v_lat+0.01,'lng',v_lng),
          jsonb_build_object('lat',v_lat,'lng',v_lng+0.01)), n+2, 'production');
    insert into public.fare_time_rules(id,zone_id,service_key,name,start_time,end_time,days_of_week,base_fare,per_km,per_minute,minimum_fare,channel)
      values (t.id('horario_'||z), v_zone,'motorcycle','Noche '||z,'22:00','05:00','{1}',n,n,0,n,'production');
    insert into public.zone_cancellation_fee_rules(channel,zone_id,enabled,passenger_fee,driver_fee) values ('production',v_zone,true,n,n);
    insert into public.driver_quick_offer_rules(channel,zone_id,service_key,step_1,step_2,step_3) values ('production',v_zone,'*',n,n+1,n+2);
    insert into public.fare_rounding_currency_policies(channel,currency,increment)
      values ('production', case z when 'david' then 'USD' else 'BOB' end, 0.50) on conflict do nothing;
    insert into public.driver_zone_extra_places(id,channel,zone_id,name,polygon,min_lat,max_lat,min_lng,max_lng,center_lat,center_lng)
      values (t.id('barrio_'||z),'production',v_zone,'Barrio '||z,v_poly,v_lat,v_lat+0.01,v_lng,v_lng+0.01,v_lat,v_lng);
    insert into public.driver_zone_extra_demand_events(id,channel,zone_id,place_id,name,amount)
      values (t.id('evento_'||z),'production',v_zone,t.id('barrio_'||z),'Barrio '||z,n);
    insert into public.partner_organizations(id,zone_id,partner_code,name,commission_percent)
      values (t.id('aliado_'||z), v_zone,'aliado_'||z,'Aliado '||z, 10);
    insert into public.driver_partner_memberships(partner_id,driver_id,status) values (t.id('aliado_'||z), t.id('conductor_'||z),'active');
    insert into public.driver_subscription_payments(driver_id,plan_id,amount,status,channel,partner_id,partner_commission_amount)
      values (t.id('conductor_'||z), 1, 10*n, 'approved','production', t.id('aliado_'||z), n),
             (t.id('movido_'||z), 1, 20*n, 'approved','production', t.id('aliado_'||z), n);
    insert into public.partner_settlements(partner_id,zone_id,gross_amount,commission_amount,currency_code,channel,created_by,paid_by)
      values (t.id('aliado_'||z), v_zone, 5, 1, 'USD', 'production', t.id('principal'), t.id('principal'));
    insert into public.zone_payment_methods(zone_id,provider_key,public_config)
      values (v_zone,'cash_demo', jsonb_build_object('dato','config-'||z));
  end loop;
end $$;
reset session_replication_role;

create table t.lecturas(k text primary key, permiso text, q text);
grant select on t.lecturas to anon, authenticated;
insert into t.lecturas(k, permiso, q)
select nombre || '_' || z, permiso, replace(replace(consulta, '{z}', t.id(z)::text), '{n}', z)
from unnest(array['david','otra']) z, (values
  ('servicios', 'services.view', $q$public.admin_zone_service_list_env_v1('{z}','production')$q$),
  ('market', 'services.view', $q$public.admin_zone_market_open_v1('{z}','production')$q$),
  ('modulos', 'services.view', $q$public.admin_zone_market_modules_v1('{z}','production')$q$),
  ('barra', 'zones.view', $q$public.admin_zone_service_bar_order_v1('{z}','production')$q$),
  ('cobertura', 'zones.view', $q$public.admin_zone_coverage_get('{z}','production')$q$),
  ('pagos', 'zones.view', $q$public.admin_zone_payment_methods('{z}')$q$),
  ('tramos', 'fares.view', $q$public.admin_distance_fare_steps_get('{z}','motorcycle','production')$q$),
  ('lugares', 'fares.view', $q$public.admin_special_fare_list('{z}','production')$q$),
  ('horarios', 'fares.view', $q$public.admin_fare_time_rules_list('{z}',null,'production')$q$),
  ('cancelacion', 'fares.view', $q$public.admin_zone_cancellation_fee_get('{z}','production')$q$),
  ('aumentos', 'fares.view', $q$public.admin_driver_quick_offer_get('{z}','*','production')$q$),
  ('adicionales', 'fares.view', $q$public.admin_zone_extras_get_v1('{z}','production')$q$),
  ('demanda', 'fares.view', $q$public.admin_zone_extras_demand_v1('{z}','production')$q$),
  ('trabajo', 'fares.view', $q$public.admin_driver_work_get_v1('{z}','production')$q$),
  ('personas', 'fares.view,drivers.view', $q$public.admin_driver_work_people_v1('{z}','production','no_plan')$q$),
  ('aliados', 'partners.view', $q$public.admin_partner_list('{z}')$q$),
  ('tablero', 'partners.view', $q$public.admin_partner_dashboard(t.id('aliado_{n}'))$q$),
  ('cortes', 'partners.view', $q$public.admin_partner_settlement_list(t.id('aliado_{n}'))$q$),
  ('pagos_aliado', 'partners.view', $q$public.admin_partner_payment_list(t.id('aliado_{n}'))$q$)
) c(nombre, permiso, consulta);
insert into t.lecturas(k, permiso, q) values
  ('redondeo_david', 'fares.view', $q$public.admin_fare_rounding_get('USD','production')$q$),
  ('redondeo_otra', 'fares.view', $q$public.admin_fare_rounding_get('BOB','production')$q$);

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
  insert into t.antes values ('tarifas', public.admin_fare_list('production')),
    ('paises', public.admin_country_list()), ('catalogo', public.admin_payment_method_catalog_list());
end $$;
reset role;
