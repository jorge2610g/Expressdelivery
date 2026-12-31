-- «Promociones» y «Banners e inicio de la app» para el operador de zona.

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
  perform t.ok(coalesce(p::text,'') !~ '(Conductor|Referido|Pasajero|Banner|Copa|Navidad) otra|contacto otra|60000002|60100002', p_msg || ': se ve un nombre de otra ciudad');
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

-- 2) Sin permisos, sin sesión y cualquiera con sesión: nada.
reset role;
select t.permisos('drivers.view');
select t.como('operador');
-- La lista de niveles ya la podía leer quien tiene «Conductores»: se conserva.
select t.negado(format('select t.leer(%L)', k), 'sin permiso lee ' || k) from t.lecturas where k not like 'niveles%';
reset role;
select t.permisos('payments.view');
select t.como('operador');
select t.negado(format('select t.leer(%L)', k), 'otro permiso lee ' || k) from t.lecturas;
select t.como('anon');
select t.negado(format('select t.leer(%L)', k), 'anon lee ' || k) from t.lecturas;
select t.como('cliente_otra');
select t.negado(format('select t.leer(%L)', k), 'cualquiera lee ' || k) from t.lecturas;

-- 3) Con «Ver»: su ciudad sí, la otra no.
reset role;
select t.permisos('benefits.view','passenger_ads.view');
select t.como('operador');
select t.ok(t.leer(k) is not null, 'ver: ' || k) from t.lecturas where k like '%\_david';
select t.negado(format('select t.leer(%L)', k), 'ver lee otra ciudad: ' || k) from t.lecturas where k like '%\_otra';
select t.sin_otra(t.leer(k), k) from t.lecturas where k like '%\_david' or k = 'reglas_nivel';
select t.ok(jsonb_array_length(t.leer('programas_david')) = 4, 'ver: sus programas');
select t.ok(jsonb_array_length(t.leer('banners_david')) = 1, 'ver: su banner');
select t.ok(position('REG-DAVID-SECRETO' in t.leer('regalos_david')::text) = 0 and jsonb_array_length(t.leer('regalos_david')) = 1,
  'ver: el código de regalo va tapado');
-- El reto de todas las ciudades: sin los conductores de la otra.
select t.sin_otra(public.admin_driver_challenge_history_v1(t.id('reto_global_david'),'production'), 'historial global');
select t.sin_otra(public.admin_driver_challenge_progress_v1(t.id('reto_global_david'),'production'), 'progreso global');
select t.sin_otra(public.admin_benefit_program_people_v1(t.id('reto_global_david'),'production'), 'personas global');
select t.negado($$select public.admin_driver_championship_driver_trips(t.id('camp_david'), t.id('conductor_otra'))$$, 'ver: conductor de otra ciudad');
select t.negado($$select public.admin_benefit_program_list(t.id('david'),'preview')$$, 'ver: Prueba');
select t.negado($$select public.admin_landing_banners_list_v2(t.id('david'),'preview')$$, 'ver: banners de Prueba');
select t.negado($$select public.admin_benefit_program_list(null,'production')$$, 'ver: sin ciudad');
select t.negado($$select public.admin_driver_referral_dashboard(t.id('david'),null)$$, 'ver: sin canal');
reset role;
select t.ok(jsonb_array_length(public.championship_winners_v1(t.id('camp_david'), now())) >= 0, 'apoyo');

-- Escrituras: nombre, permiso que la abre, en su ciudad y en la otra.
create table t.escrituras(k text primary key, permiso text, david text, otra text);
grant select on t.escrituras to authenticated, anon;
insert into t.escrituras(k, permiso, david, otra)
select nombre, permiso, replace(replace(c, '{z}', t.id('david')::text), '{n}', 'david'),
                        replace(replace(c, '{z}', t.id('otra')::text), '{n}', 'otra')
from (values
  ('cupon', 'benefits.money', $q$select public.admin_benefit_program_save(t.id('cupon_{n}'),'{z}','production','coupon','Cupón','',
     '{"code":"NUEVO","discount_type":"fixed","value":3}','active')$q$),
  ('cupon_nuevo', 'benefits.money', $q$select public.admin_benefit_program_save(null,'{z}','production','coupon','Alta','',
     '{"code":"ALTA","discount_type":"fixed","value":3}','active')$q$),
  ('regalos', 'benefits.money', $q$select public.admin_gift_coupons_generate_v1('{z}','production','Campaña',2,'EXP','fixed',1,null,now()+interval '5 days')$q$),
  ('camp_sin', 'benefits.edit', $q$select public.admin_driver_championship_save(t.id('camp_sin_{n}'),'{z}','production','*','Liga',
     now()+interval '30 days', now()+interval '40 days','draft','','','','reglas')$q$),
  ('camp_nuevo', 'benefits.edit', $q$select public.admin_driver_championship_save(null,'{z}','production','*','Nueva',
     now()+interval '60 days', now()+interval '70 days','draft','','','','reglas')$q$),
  ('banner', 'passenger_ads.edit', $q$select public.admin_landing_banner_save_v3(t.id('banner_{n}'),'{z}','production','T','','Ver',null,null,null,'blue',true,1)$q$),
  ('banner_v1', 'passenger_ads.edit', $q$select public.admin_landing_banner_save_v1(t.id('banner_{n}'),'{z}','production','T','','Ver',null,null,null,'blue',true,1)$q$),
  ('banner_v2', 'passenger_ads.edit', $q$select public.admin_landing_banner_save_v2(t.id('banner_{n}'),'{z}','production','T','','Ver',null,null,null,'blue',true,1)$q$),
  ('banner_v4', 'passenger_ads.edit', $q$select public.admin_landing_banner_save_v4(null,'{z}','production','T','','Ver',null,null,null,'blue',true,1,
     p_slides => '[{"media_type":"image","image_url":"https://x/a.png","target_url":"https://x/b"}]')$q$),
  ('fondo', 'passenger_ads.edit', $q$select public.admin_free_trip_background_save_v1('{z}','production','blue')$q$),
  ('portada', 'passenger_ads.edit', $q$select public.admin_home_section_save(t.id('seccion_{n}'),'production','{z}','banners',null,'all','T')$q$),
  ('portada_nueva', 'passenger_ads.edit', $q$select public.admin_home_section_save(null,'production','{z}','categories','markets','all','T')$q$),
  ('portada_orden', 'passenger_ads.edit', $q$select public.admin_home_sections_order('production','{z}',array[t.id('secloc_{n}'),t.id('seccion_{n}')])$q$),
  ('camp_premio', 'benefits.money,benefits.edit', $q$select public.admin_driver_championship_save(t.id('camp_{n}'),'{z}','production','*','Copa',
     now()-interval '10 days', now()+interval '10 days','active','200','','','reglas')$q$)
) e(nombre, permiso, c);
-- Al final: cierre y borrados.
create table t.borrados(like t.escrituras);
grant select on t.borrados to authenticated, anon;
insert into t.borrados
select nombre, permiso, replace(replace(c, '{z}', t.id('david')::text), '{n}', 'david'),
                        replace(replace(c, '{z}', t.id('otra')::text), '{n}', 'otra')
from (values
  ('cierre_previo', 'benefits.money', $q$select public.admin_driver_championship_finalize_preview(t.id('camp_{n}'))$q$),
  ('cierre', 'benefits.money', $q$select public.admin_driver_championship_finalize(t.id('camp_{n}'), null, false)$q$),
  ('borrar_banner', 'passenger_ads.edit', $q$select public.admin_landing_banner_delete_v1(t.id('banner_{n}'),'{z}','production')$q$),
  ('borrar_portada', 'passenger_ads.edit', $q$select public.admin_home_section_delete('production','{z}', t.id('seccion_{n}'))$q$)
) e(nombre, permiso, c);
create or replace view t.todas as select * from t.escrituras union all select * from t.borrados;
grant select on t.todas to authenticated, anon;

-- «Ver» no escribe nada; anónimo y cualquiera con sesión, tampoco.
select t.como('operador');
select t.negado(david, '«Ver» escribe: ' || k) from t.todas;
select t.como('anon');
select t.negado(david, 'anon escribe: ' || k) from t.todas;
select t.como('cliente');
select t.negado(david, 'cualquiera escribe: ' || k) from t.todas;

-- 4) Cada permiso solo abre lo suyo.
reset role;
select t.permisos('benefits.view','benefits.edit');
select t.como('operador');
select t.negado(david, 'editar no da ' || permiso || ': ' || k) from t.todas where permiso <> 'benefits.edit';
select t.negado($$select public.admin_driver_championship_save(t.id('camp_david'),t.id('david'),'production','*','Copa',
  now()-interval '10 days', now()+interval '10 days','closed','','','','r')$$, 'editar quita premios');
select t.negado($$select public.admin_driver_championship_save(null,t.id('david'),'production','*','Cara',
  now()+interval '90 days', now()+interval '99 days','draft','','','Moto','r')$$, 'editar promete premios');
reset role;
select t.permisos('benefits.view','benefits.money');
select t.como('operador');
select t.ok(position('REG-DAVID-SECRETO' in t.leer('regalos_david')::text) > 0, 'dinero: ve el código');
select t.negado(david, 'dinero no da ' || permiso || ': ' || k) from t.todas where permiso in ('benefits.edit','passenger_ads.edit');
select t.negado(david, 'premio pide editar') from t.escrituras where k = 'camp_premio';
reset role;
select t.permisos('passenger_ads.view','passenger_ads.edit');
select t.como('operador');
select t.negado(david, 'banners no da ' || permiso || ': ' || k) from t.todas where permiso <> 'passenger_ads.edit';
-- Con «marketplace.edit» se sigue guardando lo que ya se podía, y nada más.
reset role;
select t.permisos('marketplace.view','marketplace.edit');
select t.como('operador');
select t.ok(jsonb_array_length(t.leer('banners_david')) = 1, 'marketplace: ve banners');
select t.negado(format('select t.leer(%L)', k), 'marketplace lee otra ciudad: ' || k) from t.lecturas where k in ('banners_otra','portada_otra','fondo_otra');
do $$
declare e record;
begin
  for e in select * from t.escrituras where k in ('banner','banner_v1','banner_v2','banner_v4') loop
    execute e.david;
    perform t.negado(e.otra, 'marketplace en otra ciudad: ' || e.k);
  end loop;
end $$;
select t.negado(david, 'marketplace no cambia: ' || k) from t.todas where k in ('fondo','portada','borrar_portada','cupon','camp_nuevo','regalos');

-- 5) Con todo: la otra ciudad sigue cerrada.
reset role;
select t.permisos('benefits.view','benefits.edit','benefits.money','passenger_ads.view','passenger_ads.edit');
select t.como('operador');
select t.negado(otra, '«Todo» escribe en otra ciudad: ' || k) from t.todas;
-- Ni mover, ni dejar sin ciudad, ni traer uno ajeno, ni ampliar el público.
select t.negado(q, 'mover: ' || q) from (values
  ($q$select public.admin_benefit_program_save(t.id('cupon_david'),t.id('otra'),'production','coupon','C','','{"code":"XYZ","discount_type":"fixed","value":1}','active')$q$),
  ($q$select public.admin_benefit_program_save(t.id('cupon_otra'),t.id('david'),'production','coupon','C','','{"code":"XYZ","discount_type":"fixed","value":1}','active')$q$),
  ($q$select public.admin_benefit_program_save(t.id('cupon_david'),null,'production','coupon','C','','{"code":"XYZ","discount_type":"fixed","value":1}','active')$q$),
  ($q$select public.admin_benefit_program_save(null,t.id('david'),'preview','coupon','C','','{"code":"XYZ","discount_type":"fixed","value":1}','active')$q$),
  ($q$select public.admin_benefit_program_save(null,t.id('david'),null,'coupon','C','','{"code":"XYZ","discount_type":"fixed","value":1}','active')$q$),
  ($q$select public.admin_benefit_program_save(null,t.id('david'),'production','driver_challenge','R','','{"trip_goal":1,"value":1,"period":"daily","zone_scope":"all"}','active')$q$),
  ($q$select public.admin_benefit_program_save(t.id('reto_global_david'),t.id('david'),'production','driver_challenge','R','','{"trip_goal":1,"value":1,"period":"daily","zone_scope":"selected"}','active')$q$),
  ($q$select public.admin_benefit_program_save(null,t.id('david'),'production','driver_challenge','R','',jsonb_build_object('trip_goal',1,'value',1,'period','daily','compatible_programs',jsonb_build_array(t.id('reto_otra'))),'active')$q$),
  ($q$select public.admin_driver_championship_save(t.id('camp_otra'),t.id('david'),'production','*','C',now(),now()+interval '1 day','draft','','','','r')$q$),
  ($q$select public.admin_driver_championship_save(t.id('camp_sin_david'),t.id('otra'),'production','*','C',now(),now()+interval '1 day','draft','','','','r')$q$),
  ($q$select public.admin_driver_championship_save(null,null,'production','*','C',now(),now()+interval '1 day','draft','','','','r')$q$),
  ($q$select public.admin_landing_banner_save_v3(t.id('banner_otra'),t.id('david'),'production','T','','Ver',null,null,null,'blue',true,1)$q$),
  ($q$select public.admin_landing_banner_save_v3(t.id('banner_david'),t.id('otra'),'production','T','','Ver',null,null,null,'blue',true,1)$q$),
  ($q$select public.admin_landing_banner_save_v3(null,null,'production','T','','Ver',null,null,null,'blue',true,1)$q$),
  ($q$select public.admin_home_section_save(t.id('seccion_otra'),'production',t.id('david'),'banners',null,'all','T')$q$),
  ($q$select public.admin_home_section_save(null,'preview',t.id('david'),'banners',null,'all','T')$q$),
  ($q$select public.admin_home_section_save(null,'production',t.id('david'),'merchants','restaurants','manual','T',null,array[t.id('local_otra')])$q$),
  ($q$select public.admin_home_section_delete('production',t.id('david'),t.id('seccion_otra'))$q$)
) x(q);
-- Lo que es de toda la app sigue siendo del principal.
select t.negado(q, 'solo principal: ' || q) from (values
  ($q$select public.admin_driver_level_settings_update_v1('{}')$q$),
  ($q$select public.admin_feature_switch_scope_set_v1('gift_coupons_bulk_enabled','production','PA',t.id('david'),true)$q$),
  ($q$select public.admin_passenger_available_coupons_set_v1(true)$q$)
) x(q);
-- Finalizar avisando pide además «enviar avisos».
select t.negado($$select public.admin_driver_championship_finalize(t.id('camp_david'), null, true)$$, 'avisar sin permiso de avisos');

-- Subir imágenes: solo a la carpeta de Producción de su ciudad (es la regla de la política).
reset role;
select t.ok(exists(select 1 from pg_policies where schemaname='storage' and policyname='landing_banner_operator_upload'
  and with_check like '%admin_banner_operator_upload_v1%'), 'política de subida');
create or replace function t.sube(p_carpeta text) returns boolean language sql as $$
  select public.admin_banner_operator_upload_v1(p_carpeta || '/a.png') $$;
grant execute on function t.sube(text) to authenticated;
select t.como('operador');
select t.ok(t.sube('production/' || t.id('david')), 'sube a su ciudad');
select t.ok(not t.sube(c), 'sube a ' || c) from (values
  ('production/' || t.id('otra')), ('preview/' || t.id('david')), ('production'), ('production/' || t.id('david') || '/x')) x(c);
reset role;
select t.permisos('passenger_ads.view','benefits.money');
select t.como('operador');
select t.ok(not t.sube('production/' || t.id('david')), '«Ver» sube imágenes');

-- Personas cuya ciudad conocida es otra: sin nombre ni teléfono (pasajero y conductor), con
-- un conductor que cambió de ciudad y un pasajero de la otra que usó el cupón aquí.
reset role;
set session_replication_role = replica;
update public.users set last_zone_id = t.id('otra'), phone = '60200002' where id = t.id('pasajero_david');
update public.driver_profiles set zone_id = t.id('otra') where id = t.id('referido_david');
update public.gift_coupon_codes set claimed_by = t.id('pasajero_david'), claimed_at = now() where zone_id = t.id('david') and campaign = 'Navidad david';
-- Premios, créditos y usos del reto de todas las ciudades, uno de cada ciudad.
insert into public.benefit_driver_challenge_awards(program_id, user_id, cycle_start, trip_id, channel, zone_id, amount, currency_code)
  select t.id('reto_global_david'), t.id('conductor_'||c), public.benefit_challenge_cycle_start(t.id('reto_global_david'), now()),
    gen_random_uuid(), 'production', t.id(c), 10, 'USD' from unnest(array['david','otra']) c;
insert into public.benefit_driver_trip_credits(program_id, user_id, channel, zone_id, credit_count, remaining_count, valid_from, expires_at, source_trip_id)
  select t.id('reto_global_david'), t.id('conductor_'||c), 'production', t.id(c), 3, 3, now(), now()+interval '1 day', gen_random_uuid()
  from unnest(array['david','otra']) c;
insert into public.benefit_redemptions(program_id, user_id, channel, zone_id, benefit_type, amount, currency_code, state)
  select t.id('reto_global_david'), t.id('conductor_'||c), 'production', t.id(c), 'ride_coupon', 5, 'USD', 'approved'
  from unnest(array['david','otra']) c;
reset session_replication_role;
select t.permisos('benefits.view');
select t.como('operador');
do $$
declare v text; c jsonb;
begin
  foreach v in array array[
    public.admin_benefit_program_people_v1(t.id('cupon_david'),'production')::text,
    t.leer('uso_cupon_david')::text, t.leer('regalos_david')::text,
    public.admin_benefit_program_people_v1(t.id('refer_david'),'production')::text,
    t.leer('referidos_david')::text] loop
    perform t.ok(v !~ '(Pasajero|Referido) david|60200002|60100001', 'persona de otra ciudad a la vista: ' || v);
    perform t.ok(v ~* 'persona de otra ciudad', 'falta la persona tapada: ' || v);
  end loop;
  perform t.ok(position(t.id('pasajero_david')::text in t.leer('regalos_david')::text) = 0, 'regalo: sin su identificador');
  select e->'config' into c from jsonb_array_elements(public.admin_benefit_program_list(t.id('david'),'production','driver_challenge')) e
    where e->>'id' = t.id('reto_global_david')::text;
  perform t.ok((c->>'challenge_participants')::int = 1 and (c->>'challenge_awards')::int = 1
    and (c->>'challenge_credits')::numeric = 13 and (c->>'driver_credits')::numeric = 3
    and (c->>'discount_total')::numeric = 5 and (c->>'uses')::int = 1, 'global, solo su ciudad: ' || c::text);
  c := public.admin_driver_challenge_history_v1(t.id('reto_global_david'),'production')->'cycles'->0;
  perform t.ok((c->>'enrolled')::int = 1 and (c->>'paid_total')::numeric = 10, 'historial global: ' || c::text);
end $$;
select t.como('principal');
do $$
declare c jsonb;
begin
  select e->'config' into c from jsonb_array_elements(public.admin_benefit_program_list(t.id('david'),'production','driver_challenge')) e
    where e->>'id' = t.id('reto_global_david')::text;
  perform t.ok((c->>'challenge_participants')::int = 2 and (c->>'challenge_credits')::numeric = 26
    and (c->>'discount_total')::numeric = 10, 'principal: todo: ' || c::text);
  perform t.ok(t.leer('uso_cupon_david')::text ~ 'Pasajero david', 'principal: ve el nombre');
end $$;

-- El cobro del anuncio pide su permiso; lo demás se guarda si no cambia.
reset role;
update public.passenger_landing_banners set amount_bs = 50, payment_status = 'paid' where id = t.id('banner_david');
create or replace function t.cobro(p_v text, p_id uuid, p_monto numeric, p_estado text) returns text language sql as $$
  select format('select public.admin_landing_banner_save_%s(%L,%L,''production'',''Cobro'','''',''Ver'',%L,null,%L,''blue'',true,1,p_amount_bs=>%L,p_payment_status=>%L%s)',
    p_v, p_id, t.id('david'), 'https://x/a.png', 'https://x/b', p_monto, p_estado,
    case when p_v = 'v4' then ',p_slides=>''[{"image_url":"https://x/a.png","target_url":"https://x/b"}]''' else '' end) $$;
grant execute on function t.cobro(text, uuid, numeric, text) to authenticated;
do $$
declare k text; v text;
begin
  foreach k in array array['passenger_ads.edit','marketplace.edit'] loop
    reset role;
    perform t.permisos(split_part(k,'.',1) || '.view', k);
    perform t.como('operador');
    foreach v in array array['v2','v3','v4'] loop
      execute t.cobro(v, t.id('banner_david'), 50, 'paid');
      execute t.cobro(v, null, null, null);
      perform t.negado(t.cobro(v, t.id('banner_david'), 1, 'paid'), k || ' cambia monto ' || v);
      perform t.negado(t.cobro(v, t.id('banner_david'), null, 'paid'), k || ' borra monto ' || v);
      perform t.negado(t.cobro(v, t.id('banner_david'), 50, 'unpaid'), k || ' cambia estado ' || v);
      perform t.negado(t.cobro(v, null, 9, null), k || ' alta con monto ' || v);
      perform t.negado(t.cobro(v, null, null, 'paid'), k || ' alta pagada ' || v);
    end loop;
    perform public.admin_landing_banner_save_v1(t.id('banner_david'),t.id('david'),'production','V1','','Ver',null,null,null,'blue',true,1);
  end loop;
end $$;
reset role;
select t.ok((select amount_bs = 50 and payment_status = 'paid' from public.passenger_landing_banners where id = t.id('banner_david')), 'cobro intacto');
select t.permisos('passenger_ads.view','passenger_ads.edit','passenger_ads.money');
select t.como('operador');
do $$
declare v text;
begin
  foreach v in array array['v2','v3','v4'] loop
    execute t.cobro(v, t.id('banner_david'), 70, 'exempt');
  end loop;
end $$;
reset role;
select t.ok((select amount_bs = 70 and payment_status = 'exempt' from public.passenger_landing_banners where id = t.id('banner_david')), 'con permiso cambia el cobro');
update public.passenger_landing_banners set amount_bs = null, payment_status = 'unpaid' where id = t.id('banner_david');

-- Con su permiso, en su ciudad, todo funciona; y finalizar con avisos, con los dos permisos.
reset role;
select t.permisos('benefits.view','benefits.edit','benefits.money','passenger_ads.view','passenger_ads.edit','notifications.view','notifications.send');
select t.como('operador');
do $$
declare e record;
begin
  -- camp_premio va antes del cierre.
  for e in select * from t.escrituras order by k loop
    execute e.david;
  end loop;
  execute (select david from t.borrados where k = 'cierre_previo');
  perform public.admin_driver_championship_finalize(t.id('camp_david'), null, true);
  execute (select david from t.borrados where k = 'borrar_banner');
  execute (select david from t.borrados where k = 'borrar_portada');
end $$;
reset role;
select t.ok((select count(*) from public.gift_coupon_codes where zone_id = t.id('david') and campaign = 'Campaña') = 2, 'genera regalos');
select t.ok((select finalized_at is not null from public.driver_championships where id = t.id('camp_david')), 'cierra el campeonato');
select t.ok(not exists(select 1 from public.passenger_landing_banners where zone_id = t.id('otra') and title <> 'Banner otra'), 'otra ciudad intacta');

-- El principal sigue escribiendo en cualquier ciudad.
select t.como('principal');
do $$
declare e record;
begin
  for e in select * from t.escrituras order by k loop
    execute e.otra;
  end loop;
  execute (select otra from t.borrados where k = 'cierre');
end $$;
