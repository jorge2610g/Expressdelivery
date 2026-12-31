-- Datos inventados en DOS ciudades (David, la del operador, y «otra») y foto de lo que ve el
-- principal en cada función de lectura antes de migrar.
insert into t.ids(k)
select k || '_' || z from unnest(array['cupon','cupon_nuevo','reto','reto_global','refer','refer_link','camp','camp_sin',
  'banner','seccion','secloc','conductor','referido','pasajero','pedido','local','viaje','solicitud']) k,
  unnest(array['david','otra']) z
on conflict do nothing;
select t.persona(k || '_' || z) from unnest(array['conductor','referido','pasajero']) k, unnest(array['david','otra']) z;

update public.service_zones set currency_code='USD', country_code='PA', active=true where id=t.id('david');
update public.service_zones set currency_code='BOB', country_code='BO', active=true where id=t.id('otra');
insert into public.account_runtime_bindings(user_id, environment)
select v, 'production' from t.ids where k in ('principal','operador','cliente','cliente_otra')
  or k like 'conductor\_%' or k like 'referido\_%' or k like 'pasajero\_%'
on conflict (user_id) do update set environment='production';

set session_replication_role = replica;
do $$
declare z text; v_zone uuid;
begin
  foreach z in array array['david','otra'] loop
    v_zone := t.id(z);
    update public.users set full_name = 'Conductor '||z, phone = case z when 'david' then '60000001' else '60000002' end where id = t.id('conductor_'||z);
    update public.users set full_name = 'Referido '||z, phone = case z when 'david' then '60100001' else '60100002' end where id = t.id('referido_'||z);
    update public.users set full_name = 'Pasajero '||z where id = t.id('pasajero_'||z);
    insert into public.driver_profiles(id, zone_id, approval_status) values
      (t.id('conductor_'||z), v_zone, 'approved'), (t.id('referido_'||z), v_zone, 'approved');

    insert into public.benefit_programs(id, channel, zone_id, program_type, name, config, state, created_by) values
      (t.id('cupon_'||z), 'production', v_zone, 'coupon', 'Cupón '||z,
        jsonb_build_object('code', 'PROMO'||upper(z), 'discount_type','fixed','value',2,'audience','passengers','service_mode','transport'),
        'active', t.id('principal')),
      (t.id('reto_'||z), 'production', v_zone, 'driver_challenge', 'Reto '||z,
        '{"trip_goal":5,"value":10,"period":"weekly","zone_scope":"selected","reward_type":"wallet","audience":"drivers"}',
        'active', t.id('principal')),
      (t.id('refer_'||z), 'production', v_zone, 'referral', 'Referidos '||z,
        '{"referrer_reward":1,"referred_reward":1,"min_paid_trips":1,"audience":"drivers"}', 'active', t.id('principal'));
    insert into public.benefit_coupon_reservations(ride_request_id, channel, zone_id, user_id, program_id, state)
      values (t.id('viaje_'||z), 'production', v_zone, t.id('pasajero_'||z), t.id('cupon_'||z), 'redeemed');
    insert into public.benefit_user_coupons(program_id, channel, zone_id, user_id, code, discount_type, value, source_type)
      values (t.id('cupon_'||z), 'production', v_zone, t.id('pasajero_'||z), 'USADO-'||upper(z), 'fixed', 2, 'gift');
    insert into public.benefit_driver_challenge_enrollments(program_id, user_id, channel, zone_id, cycle_start)
      values (t.id('reto_'||z), t.id('conductor_'||z), 'production', v_zone, public.benefit_challenge_cycle_start(t.id('reto_'||z), now()));
    insert into public.benefit_referral_links(id, channel, zone_id, referrer_id, referee_id, program_id)
      values (t.id('refer_link_'||z), 'production', v_zone, t.id('conductor_'||z), t.id('referido_'||z), t.id('refer_'||z));
    insert into public.gift_coupon_codes(code, batch_id, program_id, channel, zone_id, campaign, discount_type, value, ends_at, created_by)
      values ('REG-'||upper(z)||'-SECRETO', gen_random_uuid(), t.id('cupon_'||z), 'production', v_zone, 'Navidad '||z, 'fixed', 1,
        now()+interval '10 days', t.id('principal'));
    insert into public.driver_championships(id, channel, zone_id, title, starts_at, ends_at, state, first_prize) values
      (t.id('camp_'||z), 'production', v_zone, 'Copa '||z, now()-interval '10 days', now()+interval '10 days', 'active', '100 '||z),
      (t.id('camp_sin_'||z), 'production', v_zone, 'Liga '||z, now()+interval '30 days', now()+interval '40 days', 'draft', '');
    insert into public.passenger_landing_banners(id, zone_id, channel, title, advertiser_contact)
      values (t.id('banner_'||z), v_zone, 'production', 'Banner '||z, 'contacto '||z);
    insert into public.passenger_free_trip_backgrounds(zone_id, channel, style) values (v_zone, 'production', 'christmas');
    insert into public.passenger_home_sections(id, zone_id, environment, kind, service_key, rule, title, sort_order) values
      (t.id('seccion_'||z), v_zone, 'production', 'banners', null, 'all', 'Banner general '||z, 10),
      (t.id('secloc_'||z), v_zone, 'production', 'categories', 'restaurants', 'all', 'Locales '||z, 20);
    insert into public.marketplace_merchants(id, zone_id, category_key, name) values (t.id('local_'||z), v_zone, 'restaurants', 'Local '||z);
  end loop;
  -- Un reto de todas las ciudades, creado por el principal en la ciudad del operador, con un
  -- conductor de la otra ciudad inscrito.
  insert into public.benefit_programs(id, channel, zone_id, program_type, name, config, state, created_by) values
    (t.id('reto_global_david'), 'production', t.id('david'), 'driver_challenge', 'Reto global',
      '{"trip_goal":5,"value":10,"period":"weekly","zone_scope":"all","reward_type":"wallet","audience":"drivers"}',
      'active', t.id('principal'));
  insert into public.benefit_driver_challenge_enrollments(program_id, user_id, channel, zone_id, cycle_start)
    select t.id('reto_global_david'), t.id('conductor_'||c), 'production', t.id(c),
      public.benefit_challenge_cycle_start(t.id('reto_global_david'), now()) from unnest(array['david','otra']) c;
  insert into public.feature_switch_scopes(switch_key, environment, enabled) values ('gift_coupons_bulk_enabled','production',true);
end $$;
reset session_replication_role;

-- Lecturas: nombre y consulta (se usan antes y después, como principal).
create table t.lecturas(k text primary key, q text);
grant select on t.lecturas to anon, authenticated;
insert into t.lecturas(k, q)
select nombre || '_' || z, replace(replace(consulta, '{z}', t.id(z)::text), '{n}', z)
from unnest(array['david','otra']) z, (values
  ('programas', $q$public.admin_benefit_program_list('{z}','production')$q$),
  ('personas_cupon', $q$public.admin_benefit_program_people_v1(t.id('cupon_{n}'),'production')$q$),
  ('uso_cupon', $q$(select coalesce(jsonb_agg(to_jsonb(u)), '[]') from public.admin_coupon_usage_list_v1(t.id('cupon_{n}')) u)$q$),
  ('historial', $q$public.admin_driver_challenge_history_v1(t.id('reto_{n}'),'production')$q$),
  ('progreso', $q$public.admin_driver_challenge_progress_v1(t.id('reto_{n}'),'production')$q$),
  ('referidos', $q$public.admin_driver_referral_dashboard('{z}','production')$q$),
  ('regalos', $q$(select coalesce(jsonb_agg(to_jsonb(g)), '[]') from public.admin_gift_coupons_list_v1('{z}','production') g)$q$),
  ('campeonatos', $q$public.admin_driver_championship_list('{z}','production')$q$),
  ('ranking', $q$public.admin_driver_championship_ranking(t.id('camp_{n}'))$q$),
  ('viajes', $q$public.admin_driver_championship_driver_trips(t.id('camp_{n}'), t.id('conductor_{n}'))$q$),
  ('niveles', $q$public.admin_driver_levels_v1('production','{z}')$q$),
  ('banners', $q$public.admin_landing_banners_list_v2('{z}','production')$q$),
  ('banners_viejo', $q$public.admin_landing_banners_list_v1('{z}','production')$q$),
  ('fondo', $q$public.admin_free_trip_background_get_v1('{z}','production')$q$),
  ('portada', $q$public.admin_home_sections_list('production','{z}')$q$)
) c(nombre, consulta);
insert into t.lecturas(k, q) values ('reglas_nivel', 'public.admin_driver_level_settings_get_v1()');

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
