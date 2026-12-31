-- Datos inventados en DOS ciudades (David, la del operador, y «otra») y foto de lo que ve el
-- principal en cada función de lectura antes de migrar.
insert into t.ids(k)
select k || '_' || z from unnest(array['local','prod','banner','seccion','cat','portada','req','solicitud','solicitante',
  'pedido','plan','corte','pedidocorte','pago','pedidopago','pedidorep','portadab','portadac']) k, unnest(array['david','otra']) z
on conflict do nothing;
insert into t.ids(k) values ('demo'),('socio') on conflict do nothing;
select t.persona(k) from t.ids where k in ('solicitante_david','solicitante_otra','socio');

update public.service_zones set currency_code='USD', country_code='PA' where id=t.id('david');
update public.service_zones set currency_code='BOB', country_code='BO' where id=t.id('otra');
insert into public.account_runtime_bindings(user_id, environment)
select t.id(k), 'production' from unnest(array['principal','operador','cliente','cliente_otra','socio','solicitante_david','solicitante_otra']) k
on conflict (user_id) do update set environment='production';
insert into public.marketplace_categories(category_key, name, active, preview_visible, production_visible)
values ('restaurants','Restaurantes',true,true,true) on conflict do nothing;

-- Datos sembrados sin disparadores (no prueban las reglas del pedido).
set session_replication_role = replica;
do $$
declare z text; v_zone uuid; v_cur text;
begin
  foreach z in array array['david','otra'] loop
    v_zone := t.id(z); v_cur := case z when 'david' then 'USD' else 'BOB' end;
    insert into public.marketplace_merchants(id, zone_id, category_key, name, active, preview_visible, production_visible, latitude, longitude, address)
      values (t.id('local_'||z), v_zone, 'restaurants', 'Local '||z, true, true, true, 8.4, -82.4, 'Calle 1');
    insert into public.marketplace_products(id, merchant_id, name, price, currency_code)
      values (t.id('prod_'||z), t.id('local_'||z), 'Plato '||z, 10, v_cur);
    insert into public.marketplace_merchant_users(merchant_id, user_id, role) values (t.id('local_'||z), t.id('socio'), 'owner');
    insert into public.marketplace_banners(id, title, zone_id, preview_visible, production_visible)
      values (t.id('banner_'||z), 'Banner '||z, v_zone, true, true);
    insert into public.marketplace_home_sections(id, zone_id, country_code, section_key, title, section_type, source_rule)
      values (t.id('seccion_'||z), v_zone, case z when 'david' then 'PA' else 'BO' end, 'k_'||z, 'Sección '||z, 'merchants', 'popular');
    insert into public.marketplace_service_categories(id, merchant_category_key, zone_id, tag_key, name, preview_visible)
      values (t.id('cat_'||z), 'restaurants', v_zone, 'tag_'||z, 'Cat '||z, true);
    insert into public.passenger_home_sections(id, zone_id, environment, kind, service_key, rule, title)
      values (t.id('portada_'||z), v_zone, 'production', 'categories', 'restaurants', 'all', 'Portada '||z);
    update public.passenger_home_sections set sort_order=10 where id=t.id('portada_'||z);
    insert into public.passenger_home_sections(id, zone_id, environment, kind, service_key, rule, title, sort_order) values
      (t.id('portadab_'||z), v_zone, 'production', 'banners', null, 'all', 'Banner general '||z, 20),
      (t.id('portadac_'||z), v_zone, 'production', 'categories', 'markets', 'all', 'Súper '||z, 30);
    insert into public.marketplace_merchant_requirements(id, channel, zone_id, label)
      values (t.id('req_'||z), 'production', v_zone, 'Carné '||z);
    insert into public.marketplace_merchant_applications(id, user_id, channel, email, restaurant_name, logo_url, cover_image_url, address, latitude, longitude, zone_id)
      values (t.id('solicitud_'||z), t.id('solicitante_'||z), 'production', z||'@prueba.invalid', 'Nuevo '||z, 'https://x/l', 'https://x/c', 'Calle 2', 8.4, -82.4, v_zone);
    insert into public.marketplace_merchant_requirement_submissions(application_id, requirement_id, object_path)
      values (t.id('solicitud_'||z), t.id('req_'||z), t.id('solicitante_'||z)||'/doc.jpg');
    insert into public.marketplace_zone_settings(zone_id, preview_enabled, production_enabled, online_enabled, plus_enabled, customer_service_fee)
      values (v_zone, true, true, true, false, 1) on conflict (zone_id) do nothing;
    insert into public.marketplace_plus_plans(id, zone_id, name, monthly_price, currency_code)
      values (t.id('plan_'||z), v_zone, 'Plus '||z, 5, v_cur);
    -- Un pedido por revisar, uno entregado (para el corte) y otro para el pago de Express.
    insert into public.marketplace_orders(id, customer_id, merchant_id, zone_id, channel, status, payment_method, payment_status, currency_code, dropoff_address, total_amount, transfer_submitted_at)
      values (t.id('pedido_'||z), t.id('cliente'), t.id('local_'||z), v_zone, 'production', 'payment_review', 'transfer', 'under_review', v_cur, 'Casa', 12, now());
    insert into public.marketplace_orders(id, customer_id, merchant_id, zone_id, channel, status, payment_method, payment_status, currency_code, dropoff_address, total_amount, completed_at, collector)
      select t.id(k||'_'||z), t.id('cliente'), t.id('local_'||z), v_zone, 'production', 'delivered', 'cash', 'paid', v_cur, 'Casa', 12, now()-interval '2 days', 'merchant'
      from unnest(array['pedidocorte','pedidopago']) k;
    insert into public.marketplace_order_financials(order_id, collector, merchant_owes_express, merchant_owes_driver)
      select t.id(k||'_'||z), 'merchant', 2, 1 from unnest(array['pedidocorte','pedidopago']) k
      on conflict (order_id) do update set collector='merchant', merchant_owes_express=2, merchant_owes_driver=1;
    insert into public.marketplace_orders(id, customer_id, merchant_id, zone_id, channel, status, payment_method, payment_status, currency_code, dropoff_address, total_amount, assigned_driver_id)
      values (t.id('pedidorep_'||z), t.id('cliente'), t.id('local_'||z), v_zone, 'production', 'picked_up', 'cash', 'paid', v_cur, 'Casa', 12, t.id('socio'));
    insert into public.marketplace_order_financials(order_id, collector, merchant_owes_driver) values (t.id('pedidorep_'||z), 'driver', 1)
      on conflict (order_id) do update set merchant_owes_driver=1;
    insert into public.marketplace_weekly_cuts(id, merchant_id, zone_id, channel, week_start, week_end, amount, currency_code, status, reference)
      values (t.id('corte_'||z), t.id('local_'||z), v_zone, 'production', current_date-7, current_date, 2, v_cur, 'under_review', 'ref');
    insert into public.marketplace_weekly_cut_items(cut_id, order_id, express_due) values (t.id('corte_'||z), t.id('pedidocorte_'||z), 2);
    insert into public.marketplace_express_payouts(id, merchant_id, zone_id, channel, week_start, week_end, currency_code, amount, status)
      values (t.id('pago_'||z), t.id('local_'||z), v_zone, 'production', current_date-7, current_date, v_cur, 3, 'pending');
    insert into public.express_settlement_accounts(zone_id, channel, bank_name, account_number, holder_name)
      values (v_zone, 'production', 'Banco', '123456', 'Titular '||z);
  end loop;
  -- Local de demostración de Prueba en la ciudad del operador.
  insert into public.marketplace_merchants(id, zone_id, category_key, name, preview_visible, production_visible)
    values (t.id('demo'), t.id('david'), 'restaurants', 'Demo', true, false);
  insert into public.marketplace_demo_restaurants(merchant_id, zone_id, channel, template_key, created_by)
    values (t.id('demo'), t.id('david'), 'preview', 'pizza', t.id('principal'));
end $$;
reset session_replication_role;

-- Lecturas: nombre y consulta (se usan antes y después, como principal).
create table t.lecturas(k text primary key, q text);
grant select on t.lecturas to anon, authenticated;
insert into t.lecturas(k, q)
select nombre || '_' || z, replace(replace(consulta, '{z}', t.id(z)::text), '{n}', z)
from unnest(array['david','otra']) z, (values
  ('resumen', $q$public.admin_delivery_dashboard('{z}','production',current_date-7,current_date)$q$),
  ('estado', $q$public.admin_marketplace_state_scoped('PA','{z}')$q$),
  ('lista_portada', $q$public.admin_home_sections_list('production','{z}')$q$),
  ('tipos_modulo', $q$public.admin_zone_market_modules_v1('{z}','production')$q$),
  ('requisitos', $q$public.admin_marketplace_restaurant_requirements('{z}','production')$q$),
  ('solicitudes', $q$public.admin_marketplace_merchant_applications('production','{z}')$q$),
  ('pedidos', $q$public.admin_marketplace_orders_v2('production','{z}',100)$q$),
  ('liquidaciones', $q$public.admin_marketplace_settlements_v1('{z}','production')$q$),
  ('cortes', $q$public.admin_marketplace_weekly_cuts('{z}','production')$q$),
  ('pagos', $q$public.admin_express_payouts_v1('{z}','production')$q$),
  ('cuenta', $q$public.admin_settlement_account_get_v1('{z}','production')$q$),
  ('dia_corte', $q$public.admin_marketplace_cut_schedule_v1('{z}','production')$q$),
  ('abiertos', $q$public.admin_marketplace_open_orders_v1('{z}','production') - 'as_of'$q$),
  ('cargos', $q$public.admin_marketplace_cut_charges_v1(t.id('corte_{n}'))$q$),
  ('categorias', $q$public.admin_marketplace_list_service_categories(null,'{z}')$q$),
  ('ficha', $q$public.admin_marketplace_merchant_detail(t.id('local_{n}'))$q$),
  ('usuarios', $q$public.admin_marketplace_merchant_users(t.id('local_{n}'))$q$),
  ('comision', $q$public.admin_marketplace_merchant_commission_get(t.id('local_{n}'))$q$),
  ('pedido', $q$public.marketplace_order_detail(t.id('pedido_{n}'))$q$)
) c(nombre, consulta);
insert into t.lecturas(k, q) values
  ('plus', 'public.admin_marketplace_phase2_state()'),
  ('portada_vieja', 'public.admin_marketplace_list_home_sections()'),
  ('categorias_todas', 'public.admin_marketplace_list_service_categories(null,null)');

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
