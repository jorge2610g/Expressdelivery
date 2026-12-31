-- «Restaurantes y Súper» para el operador de zona.

-- Devuelve el resultado de una lectura guardada.
create or replace function t.leer(p_k text) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  execute 'select to_jsonb(' || (select q from t.lecturas where k = p_k) || ')' into v;
  return v;
end $$;
-- ¿Aparece algo de la otra ciudad?
create or replace function t.sin_otra(p jsonb, p_msg text) returns void language plpgsql as $$
declare x record;
begin
  for x in select k, v from t.ids where k like '%\_otra' and k <> 'cliente_otra' loop
    perform t.ok(position(x.v::text in coalesce(p::text,'')) = 0, p_msg || ': se ve ' || x.k);
  end loop;
  perform t.ok(position(t.id('otra')::text in coalesce(p::text,'')) = 0, p_msg || ': se ve la otra ciudad');
  perform t.ok(position(t.id('demo')::text in coalesce(p::text,'')) = 0, p_msg || ': se ve el demo de Prueba');
end $$;
grant execute on all functions in schema t to anon, authenticated;

-- 1) El principal ve exactamente lo mismo que antes.
select t.como('principal');
do $$
declare l record;
begin
  for l in select * from t.antes loop
    perform t.ok(t.leer(l.k) is not distinct from l.v, 'principal igual: ' || l.k);
  end loop;
end $$;

-- 2) Sin permisos y sin sesión: nada.
reset role;
select t.permisos('drivers.view');
select t.como('operador');
select t.negado(format('select t.leer(%L)', k), 'sin permiso lee ' || k) from t.lecturas;
select t.como('anon');
select t.negado(format('select t.leer(%L)', k), 'anon lee ' || k) from t.lecturas;
select t.como('cliente_otra');
select t.negado(format('select t.leer(%L)', k), 'cualquiera lee ' || k) from t.lecturas where k <> 'categorias_todas';

-- 3) Con «Ver»: su ciudad sí (igual que el principal), la otra no.
reset role;
select t.permisos('marketplace.view');
select t.como('operador');
select t.ok(t.leer(k) is not null, 'ver: ' || k) from t.lecturas where k like '%\_david';
select t.negado(format('select t.leer(%L)', k), 'ver lee otra ciudad: ' || k) from t.lecturas where k like '%\_otra';
select t.sin_otra(t.leer(k), k) from t.lecturas where k like '%\_david' or k in ('plus','portada_vieja','categorias_todas');
select t.ok(jsonb_array_length(t.leer('plus')->'merchants') = 1, 'ver: solo su local');
select t.ok(jsonb_array_length(t.leer('estado_david')->'merchants') = 1, 'ver: sin el demo');
select t.ok((t.leer('liquidaciones_david')->>'can_review')::boolean = false, 'ver: no revisa cortes');
select t.ok((t.leer('dia_corte_david')->>'can_edit')::boolean = false, 'ver: no cambia el día');
select t.negado($$select public.admin_delivery_dashboard(t.id('david'),'preview',current_date,current_date)$$, 'ver: Prueba');
select t.negado($$select public.admin_marketplace_merchant_detail(t.id('demo'))$$, 'ver: demo de Prueba');
select t.negado($$select public.admin_marketplace_state_scoped('PA', t.id('otra'))$$, 'ver: otra ciudad');
select t.ok((public.admin_marketplace_state_scoped('BO', null)->'merchants'->0->>'id') = t.id('local_david')::text, 'ver: sin zona recibe la suya');
select t.ok((public.marketplace_order_detail(t.id('pedido_david'))->'customer') = 'null'::jsonb
  or public.marketplace_order_detail(t.id('pedido_david'))->'customer' is null, 'ver: sin contacto del cliente');

-- Ficha del local: los pedidos de su ciudad y nada más.
reset role;
create or replace function t.hoy(p_zona uuid) returns jsonb language sql as $$
  select public.admin_services_list_v1('production', p_zona, now() - interval '30 days', now() + interval '1 day') $$;
grant execute on function t.hoy(uuid) to authenticated;
select t.como('operador');
select t.ok(jsonb_array_length(t.hoy(t.id('david'))) > 0, 'ver: ve los pedidos de su ciudad');
select t.ok(not exists(select 1 from jsonb_array_elements(t.hoy(t.id('david'))) e where e->>'kind' <> 'order'), 'ver: solo pedidos de locales');
select t.sin_otra(t.hoy(t.id('david')), 'hoy');
select t.negado($$select t.hoy(t.id('otra'))$$, 'ver: pedidos de otra ciudad');
select t.negado($$select public.admin_service_drivers_v1('production', t.id('pedido_david'))$$, 'ver: no lista repartidores');
reset role;
select t.permisos('drivers.view');
select t.como('operador');
select t.ok(jsonb_array_length(t.hoy(t.id('david'))) = 0, 'sin permiso: no ve pedidos');
reset role;
select t.permisos('marketplace.view');
select t.como('operador');

-- El orden actual del inicio (cada ciudad trae secciones de fábrica), intercambiando dos si se pide.
reset role;
create or replace function t.orden(p_zona uuid, p_a uuid default null, p_b uuid default null) returns uuid[]
language sql security definer set search_path to 'public' as $$
  select array_agg(case id when p_a then p_b when p_b then p_a else id end order by sort_order, created_at)
  from public.passenger_home_sections where zone_id = p_zona and environment = 'production' $$;
grant execute on function t.orden(uuid, uuid, uuid) to authenticated;
select t.como('operador');

-- «Ver» no escribe nada, ni en su ciudad.
reset role;
create table t.escrituras(k text primary key, permiso text, david text, otra text);
grant select on t.escrituras to authenticated, anon;
insert into t.escrituras(k, permiso, david, otra)
select nombre, permiso, replace(replace(c, '{z}', t.id('david')::text), '{n}', 'david'),
                        replace(replace(c, '{z}', t.id('otra')::text), '{n}', 'otra')
from (values
  ('local', 'edit', $q$select public.admin_marketplace_upsert_merchant(t.id('local_{n}'),'{z}','restaurants','Nombre',null,null,true,false,true,5,15,40,1,100)$q$),
  ('local_nuevo', 'edit', $q$select public.admin_marketplace_upsert_merchant(null,'{z}','restaurants','Alta',null,null,true,true,true,5,15,40,1,100)$q$),
  ('horarios', 'edit', $q$select public.admin_marketplace_update_merchant_v2(t.id('local_{n}'),'{}',true,0,true,'{}')$q$),
  ('producto', 'edit', $q$select public.admin_marketplace_update_product_v2(t.id('prod_{n}'),null,null,null,null,null,null,false,true,'{}')$q$),
  ('foto', 'edit', $q$select public.admin_marketplace_set_merchant_media(t.id('local_{n}'),'https://x/y')$q$),
  ('etiquetas', 'edit', $q$select public.admin_marketplace_set_merchant_tags(t.id('local_{n}'),array['a'])$q$),
  ('logistica', 'edit', $q$select public.admin_marketplace_update_merchant_logistics(t.id('local_{n}'),'Dir',8.4,-82.4,'')$q$),
  ('tarifas_local', 'edit', $q$select public.admin_marketplace_set_service_settings(t.id('local_{n}'),'both','zone',null,'zone',null)$q$),
  ('portada_vieja', 'edit', $q$select public.admin_marketplace_upsert_home_section_v2(t.id('seccion_{n}'),'{z}',null,'k_{n}','T',null,'merchants','popular','{}',1,true,false,true)$q$),
  ('portada', 'edit', $q$select public.admin_home_section_save(t.id('portada_{n}'),'production','{z}','categories','restaurants','all','T')$q$),
  ('portada_orden', 'edit', $q$select public.admin_home_sections_order('production','{z}',t.orden('{z}'))$q$),
  ('categoria', 'edit', $q$select public.admin_marketplace_upsert_service_category(t.id('cat_{n}'),'restaurants','{z}','tag_{n}','N',null,1,true,false,true)$q$),
  ('banner', 'edit', $q$select public.admin_marketplace_upsert_banner_v3(t.id('banner_{n}'),'T',null,null,'blue',true,false,true,1,null,null)$q$),
  ('banner_v2', 'edit', $q$select public.admin_marketplace_upsert_banner_v2(t.id('banner_{n}'),'T',null,null,'blue',true,false,true,1,null,null)$q$),
  ('banner_local', 'edit', $q$select public.admin_marketplace_upsert_banner_v3(null,'T',null,null,'blue',true,false,true,1,'restaurants',null,t.id('local_{n}'))$q$),
  ('requisito', 'edit', $q$select public.admin_marketplace_upsert_restaurant_requirement(t.id('req_{n}'),'{z}','production','Carné',null,true,true,1)$q$),
  ('requisito_nuevo', 'edit', $q$select public.admin_marketplace_upsert_restaurant_requirement(null,'{z}','production','Permiso',null,true,true,2)$q$),
  ('envio', 'edit', $q$select public.admin_marketplace_update_zone_phase2('{z}',false,false,1,1,1,1,1,1,true,1,1,true,true,false,false,true)$q$),
  ('envio_tarifas', 'edit', $q$select public.admin_marketplace_delivery_rate_components('{z}',1,1,1,1)$q$),
  ('pedido_comprobante', 'orders', $q$select public.marketplace_review_transfer(t.id('pedido_{n}'),true,'ok')$q$),
  ('pedido_estado', 'orders', $q$select public.marketplace_order_set_status(t.id('pedido_{n}'),'preparing')$q$),
  ('pago_repartidor', 'orders', $q$select public.marketplace_mark_driver_paid(t.id('pedidorep_{n}'))$q$),
  ('solicitud_aprobar', 'approve', $q$select public.admin_marketplace_approve_merchant_application(t.id('solicitud_{n}'),'{z}')$q$),
  ('plus', 'money', $q$select public.admin_marketplace_upsert_plus_plan(t.id('plan_{n}'),'{z}','Plus',5,false,false,true,true,1,0,null)$q$),
  ('plus_local', 'money', $q$select public.admin_marketplace_set_plus_merchant_benefit(t.id('local_{n}'),true,5,false,false,'merchant')$q$),
  ('comision', 'money', $q$select public.admin_marketplace_merchant_commission_set(t.id('local_{n}'),12)$q$),
  ('dia_corte', 'money', $q$select public.admin_marketplace_cut_schedule_set_v1('{z}','production',3)$q$),
  ('corte_revisar', 'money', $q$select public.admin_marketplace_review_weekly_cut(t.id('corte_{n}'),true)$q$),
  ('saldar', 'money', $q$select public.marketplace_settle_balance(t.id('pedidopago_{n}'),'merchant_owes_express')$q$),
  ('pago_express', 'money', $q$select public.admin_express_payout_paid_v1(t.id('pago_{n}'),'pago/'||t.id('pago_{n}')||'/c.jpg')$q$)
) e(nombre, permiso, c);
-- Borrados, al final.
create table t.borrados(like t.escrituras);
grant select on t.borrados to authenticated, anon;
insert into t.borrados
select nombre, 'edit', replace(c, '{n}', 'david'), replace(c, '{n}', 'otra') from (values
  ('borrar_seccion', $q$select public.admin_marketplace_delete_home_section(t.id('seccion_{n}'))$q$),
  ('borrar_categoria', $q$select public.admin_marketplace_delete_service_category(t.id('cat_{n}'))$q$),
  ('borrar_portada', $q$select public.admin_home_section_delete('production', t.id('{n}'), t.id('portada_{n}'))$q$)
) e(nombre, c);
-- Rechazar usa otra solicitud: se prueba con la de la otra ciudad y como «sin permiso».
create table t.rechazo as select $q$select public.admin_marketplace_reject_merchant_application(t.id('solicitud_{n}'),'No cumple')$q$::text q;
grant select on t.rechazo to authenticated, anon;

select t.como('operador');
select t.negado(david, '«Ver» escribe: ' || k) from (select * from t.escrituras union all select * from t.borrados) e;
select t.negado(replace(q,'{n}','david'), '«Ver» rechaza') from t.rechazo;

-- 4) Solo para el principal, con cualquier permiso del módulo.
reset role;
select t.permisos('marketplace.view','marketplace.edit','marketplace.approve','marketplace.orders','marketplace.money');
select t.como('operador');
select t.negado(q, 'solo principal: ' || q) from (values
  ($q$select public.admin_marketplace_upsert_category(null,'x','X','i',true,true,true,1)$q$),
  ($q$select public.admin_marketplace_update_settings(true,true,'a','b','c','d')$q$),
  ($q$select public.admin_settlement_account_set_v1(t.id('david'),'production','Banco','c','123456','Titular','','')$q$),
  ($q$select public.admin_marketplace_assign_merchant_user(t.id('local_david'),'x@prueba.invalid','manager')$q$),
  ($q$select public.admin_marketplace_set_merchant_user_active(t.id('local_david'),t.id('socio'),false)$q$),
  ($q$select public.admin_marketplace_create_demo_restaurant(t.id('david'),'production','pizza')$q$),
  ($q$select public.admin_order_refund_v1('production', t.id('pedido_david'), 'yes')$q$),
  ($q$select public.admin_free_trip_background_save_v1(t.id('david'),'production','blue')$q$),
  ($q$select public.marketplace_order_set_status(t.id('pedido_david'),'cancelled')$q$)
) x(q);

-- 5) Con «Todo»: la otra ciudad sigue cerrada.
select t.negado(otra, '«Todo» escribe en otra ciudad: ' || k) from (select * from t.escrituras union all select * from t.borrados) e;
select t.negado(replace(q,'{n}','otra'), '«Todo» rechaza en otra ciudad') from t.rechazo;
-- Ni mover, ni dejar sin ciudad, ni traer uno ajeno.
select t.negado(q, 'mover: ' || q) from (values
  ($q$select public.admin_marketplace_upsert_merchant(t.id('local_david'),t.id('otra'),'restaurants','N',null,null,true,false,true,5,15,40,1,100)$q$),
  ($q$select public.admin_marketplace_upsert_merchant(t.id('local_david'),null,'restaurants','N',null,null,true,false,true,5,15,40,1,100)$q$),
  ($q$select public.admin_marketplace_upsert_merchant(t.id('local_otra'),t.id('david'),'restaurants','N',null,null,true,false,true,5,15,40,1,100)$q$),
  ($q$select public.admin_marketplace_upsert_merchant(t.id('demo'),t.id('david'),'restaurants','N',null,null,true,false,true,5,15,40,1,100)$q$),
  ($q$select public.admin_marketplace_upsert_service_category(t.id('cat_david'),'restaurants',null,'x','N',null,1,true,false,true)$q$),
  ($q$select public.admin_marketplace_upsert_service_category(t.id('cat_otra'),'restaurants',t.id('david'),'x','N',null,1,true,false,true)$q$),
  ($q$select public.admin_marketplace_upsert_home_section_v2(t.id('seccion_otra'),t.id('david'),null,'k','T',null,'merchants','popular','{}',1,true,false,true)$q$),
  ($q$select public.admin_marketplace_upsert_restaurant_requirement(t.id('req_otra'),t.id('david'),'production','Carné',null,true,true,1)$q$),
  ($q$select public.admin_marketplace_upsert_plus_plan(t.id('plan_otra'),t.id('david'),'Plus',5,false,false,true,true,1,0,null)$q$),
  ($q$select public.admin_marketplace_approve_merchant_application(t.id('solicitud_otra'),t.id('david'))$q$),
  ($q$select public.admin_home_section_save(null,'production',t.id('david'),'merchants','restaurants','manual','T',null,array[t.id('local_otra')])$q$),
  ($q$select public.admin_home_section_save(null,'preview',t.id('david'),'categories','restaurants','all','T')$q$)
) x(q);

-- Cada permiso solo abre lo suyo.
reset role;
select t.permisos('marketplace.view','marketplace.edit');
select t.como('operador');
select t.negado(david, 'editar no da ' || permiso || ': ' || k) from t.escrituras where permiso <> 'edit';
select t.negado($$select public.admin_marketplace_update_merchant_logistics(t.id('local_david'),'Dir',8.4,-82.4,'Mi cuenta 999')$$, 'cambiar la transferencia pide dinero');
select t.negado($$select public.admin_marketplace_delivery_rate_components(t.id('david'),1,1,1,9)$$, 'cargo de servicio pide dinero');

-- 5b) Tarifas y formas de pago piden «dinero»: con «Editar» se guarda lo demás.
reset role;
create or replace function t.envio(p jsonb) returns void language plpgsql security definer set search_path to 'public' as $$
declare v jsonb;
begin
  select to_jsonb(s) || p into v from public.marketplace_zone_settings s where zone_id = t.id('david');
  perform public.admin_marketplace_update_zone_phase2(t.id('david'), true, true,
    (v->>'customer_base_fee')::numeric, (v->>'customer_per_km')::numeric, (v->>'customer_min_fee')::numeric,
    (v->>'driver_base_payout')::numeric, (v->>'driver_per_km')::numeric, (v->>'driver_min_payout')::numeric,
    (v->>'priority_enabled')::boolean, (v->>'priority_customer_fee')::numeric, (v->>'priority_driver_bonus')::numeric,
    (v->>'tips_enabled')::boolean, (v->>'cash_enabled')::boolean, (v->>'transfer_enabled')::boolean,
    (v->>'online_enabled')::boolean, (v->>'plus_enabled')::boolean);
end $$;
create or replace function t.tarifas(p jsonb) returns void language plpgsql security definer set search_path to 'public' as $$
declare v jsonb;
begin
  select to_jsonb(s) || p into v from public.marketplace_zone_settings s where zone_id = t.id('david');
  perform public.admin_marketplace_delivery_rate_components(t.id('david'), (v->>'driver_pickup_fee')::numeric,
    (v->>'driver_per_km')::numeric, (v->>'driver_dropoff_fee')::numeric, (v->>'customer_service_fee')::numeric);
end $$;
grant execute on function t.envio(jsonb), t.tarifas(jsonb) to authenticated;
select t.como('operador');
select t.envio('{}');
select t.envio('{"tips_enabled": false}');
select t.tarifas('{}');
select t.negado(format('select t.envio(%L)', jsonb_build_object(k, 77)), 'editar cambia ' || k) from unnest(array[
  'customer_base_fee','customer_per_km','customer_min_fee','driver_base_payout','driver_per_km','driver_min_payout',
  'priority_customer_fee','priority_driver_bonus']) k;
select t.negado(q, 'editar cambia: ' || q) from (values
  ($q$select t.envio('{"priority_enabled": false}')$q$),
  ($q$select t.envio('{"cash_enabled": false}')$q$),
  ($q$select t.envio('{"transfer_enabled": true}')$q$),
  ($q$select t.tarifas('{"driver_pickup_fee": 77}')$q$),
  ($q$select t.tarifas('{"driver_per_km": 77}')$q$),
  ($q$select t.tarifas('{"driver_dropoff_fee": 77}')$q$),
  ($q$select t.tarifas('{"customer_service_fee": 77}')$q$),
  ($q$select public.admin_marketplace_set_service_settings(t.id('local_david'),'both','flat',5,'zone',null)$q$),
  ($q$select public.admin_marketplace_set_service_settings(t.id('local_david'),'both','zone',null,'flat',5)$q$),
  ($q$select public.admin_marketplace_upsert_merchant(t.id('local_david'),t.id('david'),'restaurants','N',null,null,true,false,true,5,15,40,77,100)$q$),
  ($q$select public.admin_marketplace_upsert_merchant(null,t.id('david'),'restaurants','Caro',null,null,true,false,true,5,15,40,77,100)$q$)
) x(q);
-- Sin tocar el dinero, el local y lo que usa se guardan.
select public.admin_marketplace_set_service_settings(t.id('local_david'),'both','zone',null,'zone',null);
select public.admin_marketplace_upsert_merchant(t.id('local_david'),t.id('david'),'restaurants','Local david',null,null,true,false,true,5,15,40,0,100);

-- 5c) Inicio de la app: solo las secciones de Restaurante o Súper.
select t.negado(q, 'inicio de otro servicio: ' || q) from (values
  ($q$select public.admin_home_section_save(null,'production',t.id('david'),'banners',null,'all','Banner')$q$),
  ($q$select public.admin_home_section_save(t.id('portadab_david'),'production',t.id('david'),'categories','restaurants','all','T')$q$),
  ($q$select public.admin_home_section_save(t.id('portada_david'),'production',t.id('david'),'banners',null,'all','T')$q$),
  ($q$select public.admin_home_section_delete('production',t.id('david'),t.id('portadab_david'))$q$),
  ($q$select public.admin_home_sections_order('production',t.id('david'),t.orden(t.id('david'),t.id('portadab_david'),t.id('portada_david')))$q$),
  ($q$select public.admin_home_sections_order('production',t.id('david'),array[t.id('portadac_david'),t.id('portada_david')])$q$)
) x(q);
reset role;
create table t.puestos as select id, sort_order from public.passenger_home_sections where zone_id = t.id('david');
select t.como('operador');
select public.admin_home_sections_order('production',t.id('david'),t.orden(t.id('david'),t.id('portada_david'),t.id('portadac_david')));
reset role;
select t.ok((select sort_order from public.passenger_home_sections where id = t.id('portada_david'))
    = (select sort_order from t.puestos where id = t.id('portadac_david'))
  and (select sort_order from public.passenger_home_sections where id = t.id('portadac_david'))
    = (select sort_order from t.puestos where id = t.id('portada_david')), 'orden: las de su módulo se intercambian');
select t.ok(not exists(select 1 from public.passenger_home_sections h join t.puestos p using (id)
  where h.id not in (t.id('portada_david'), t.id('portadac_david')) and h.sort_order <> p.sort_order), 'orden: las demás no se mueven');
select t.ok((select sensitive from public.admin_permission_catalog where key = 'marketplace.orders'), 'pedidos es sensible');

-- 6) «Todo» en su ciudad funciona.
reset role;
select t.permisos('marketplace.view','marketplace.edit','marketplace.approve','marketplace.orders','marketplace.money');
insert into storage.buckets(id, name) values ('merchant-payouts','merchant-payouts'),('marketplace-weekly-receipts','marketplace-weekly-receipts'),
  ('marketplace-order-chat','marketplace-order-chat'),('marketplace-merchant-requirements','marketplace-merchant-requirements') on conflict do nothing;
insert into storage.objects(bucket_id, name) values
  ('marketplace-weekly-receipts', t.id('corte_david')||'/r.jpg'), ('marketplace-weekly-receipts', t.id('corte_otra')||'/r.jpg'),
  ('marketplace-order-chat', t.id('pedido_david')||'/r.jpg'), ('marketplace-order-chat', t.id('pedido_otra')||'/r.jpg'),
  ('marketplace-merchant-requirements', t.id('solicitante_david')||'/doc.jpg'), ('marketplace-merchant-requirements', t.id('solicitante_otra')||'/doc.jpg'),
  ('merchant-payouts', 'qr/'||t.id('local_david')||'/q.jpg'), ('merchant-payouts', 'qr/'||t.id('local_otra')||'/q.jpg'),
  ('merchant-payouts', 'qr/'||t.id('demo')||'/q.jpg');
-- La copia local no trae los privilegios ni el RLS de Storage.
grant usage on schema storage to authenticated;
grant select on all tables in schema public to authenticated;
grant select, insert on storage.objects to authenticated;
alter table storage.objects enable row level security;
select t.como('operador');
select t.ok(count(*) = 3, 'archivos: solo los de su ciudad (' || count(*) || ')') from storage.objects
  where bucket_id in ('marketplace-weekly-receipts','marketplace-order-chat','marketplace-merchant-requirements');
select t.ok((select string_agg(name, ',') from storage.objects where bucket_id='merchant-payouts' and name like 'qr/%')
  = 'qr/'||t.id('local_david')||'/q.jpg', 'QR: solo el de su ciudad, sin el demo');
insert into storage.objects(bucket_id, name) values ('merchant-payouts', 'pago/'||t.id('pago_david')||'/c.jpg');
select t.negado($$insert into storage.objects(bucket_id, name) values ('merchant-payouts', 'pago/'||t.id('pago_otra')||'/c.jpg')$$, 'comprobante de otra ciudad');
do $$
declare e record;
begin
  for e in select * from t.escrituras order by (permiso = 'money'), k loop
    begin
      execute e.david;
    exception when others then
      raise exception 'FALLA: «Todo» en su ciudad, %: %', e.k, sqlerrm;
    end;
  end loop;
  for e in select * from t.borrados loop execute e.david; end loop;
end $$;
select t.ok(public.admin_marketplace_upsert_banner_v3(null,'Aviso',null,null,'blue',true,true,true,1,null,null) is not null, 'banner sin local');
reset role;
-- Lo de Prueba y los interruptores no se movieron.
select t.ok(zone_id = t.id('david') and preview_visible = false and production_visible, 'banner nuevo: en su ciudad y sin Prueba') from public.marketplace_banners where title = 'Aviso';
select t.ok(zone_id = t.id('david') and not preview_visible, 'local nuevo: sin Prueba') from public.marketplace_merchants where name = 'Alta';
select t.ok(preview_visible, 'local: conserva Prueba') from public.marketplace_merchants where id = t.id('local_david');
select t.ok(preview_enabled and production_enabled and online_enabled and not plus_enabled, 'envío: interruptores intactos')
  from public.marketplace_zone_settings where zone_id = t.id('david');
select t.ok(preview_visible, 'banner: conserva Prueba') from public.marketplace_banners where id = t.id('banner_david');
select t.ok((select count(*) from public.marketplace_merchants where zone_id = t.id('otra') and name = 'Local otra') = 1, 'otra ciudad intacta');
update public.marketplace_merchant_applications set status = 'pending' where id = t.id('solicitud_david');
select t.como('operador');
select public.admin_marketplace_reject_merchant_application(t.id('solicitud_david'), 'No cumple');

-- 7) El principal sigue pudiendo en cualquier ciudad.
select t.como('principal');
do $$
declare e record;
begin
  for e in select * from t.escrituras where k in ('local','horarios','producto','categoria','banner','requisito','envio','envio_tarifas','comision','dia_corte','corte_revisar','saldar','plus') loop
    execute e.otra;
  end loop;
  execute (select replace(q,'{n}','otra') from t.rechazo);
end $$;
reset role;
