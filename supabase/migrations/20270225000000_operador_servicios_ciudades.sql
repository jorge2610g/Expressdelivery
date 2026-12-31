-- «Servicios y precios», «Ciudades» y aliados para el operador de zona: ve y cambia solo lo de su
-- ciudad y en Producción. El administrador principal pasa igual que antes.
-- Siguen siendo solo del principal: crear o borrar ciudades y países, la cobertura y los datos de la
-- ciudad (nombre, moneda, activa, registro de conductores: son los mismos en Prueba y Producción),
-- el catálogo global de servicios, las tarifas de respaldo, el redondeo (es por moneda), la demanda,
-- la lluvia, las reglas de viajes, los interruptores, los métodos de pago, Restaurante/Súper,
-- las zonas de riesgo (no guardan ciudad) y los accesos de los aliados.

-- ¿Quien llama es un operador con alguno de estos permisos en esa ciudad? (Para el principal: falso.)
-- Sin ciudad (registro compartido o inexistente) siempre es falso.
create or replace function public.admin_zone_op_v1(p_perms text[], p_zone uuid, p_channel text default null)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select coalesce(public.admin_zone_role_now() = 'operator' and p_zone is not null
    and (p_channel is null or p_channel = 'production')
    and exists (select 1 from unnest(p_perms) k
      join public.admin_operator_module_capabilities c
        on c.module_key = split_part(k, '.', 1) and c.runtime_ready
      where public.admin_can(k, p_zone)), false)
$$;

-- Para funciones que reciben ciudad: el principal recibe la que mandó; el operador, siempre la suya.
create or replace function public.admin_zone_any_v1(p_perms text[], p_zone uuid, p_channel text default null)
returns uuid language plpgsql stable security definer set search_path to 'public' as $$
declare v_zone uuid;
begin
  if public.is_admin() then return p_zone; end if;
  select a.zone_id into v_zone from public.admin_users a where a.user_id = auth.uid();
  if (p_zone is null or p_zone = v_zone) and public.admin_zone_op_v1(p_perms, v_zone, p_channel) then
    return v_zone;
  end if;
  raise exception 'No autorizado';
end $$;

revoke all on function public.admin_zone_op_v1(text[], uuid, text) from public, anon, authenticated;
revoke all on function public.admin_zone_any_v1(text[], uuid, text) from public, anon, authenticated;

insert into public.admin_permission_catalog(key, module_key, group_label, label, sort_order, sensitive) values
  ('fares.money','fares','Precios','Cambiar comisión, límite de deuda y pagos extra por barrio',92,true),
  ('partners.view','partners','Aliados y sindicatos','Ver aliados de su ciudad y sus cortes',96,false),
  ('partners.edit','partners','Aliados y sindicatos','Crear y cambiar aliados',97,false),
  ('partners.money','partners','Aliados y sindicatos','Comisión del aliado y sus cortes',98,true)
on conflict (key) do nothing;

update public.admin_permission_catalog c set group_label = x.g, label = x.l, sensitive = x.s
from (values
  ('services.view','Servicios','Ver los servicios de su ciudad', false),
  ('services.edit','Servicios','Encender, apagar y ordenar servicios', false),
  ('fares.view','Precios','Ver precios, adicionales y cobros de su ciudad', false),
  ('fares.edit','Precios','Cambiar tarifas y cobros', true),
  ('zones.view','Ciudades','Ver su ciudad, cobertura y formas de pago', false),
  ('zones.edit','Ciudades','Encender o apagar servicios, portada y barra de su ciudad', false)
) x(k, g, l, s) where c.key = x.k;

insert into public.admin_operator_module_capabilities(module_key, runtime_ready) values ('partners', false)
on conflict (module_key) do nothing;

-- Cambios puntuales. Si el texto esperado no está una sola vez, no se aplica nada.
do $mig$
declare x record; v_def text; v_oid oid;
  no_admin constant text := $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$;
begin
  for x in select * from (values
  -- ── Servicios de la ciudad ──
  ('admin_zone_service_list_env_v1', null,
   $b$p_zone_id := public.admin_zone_any_v1(array['services.view','fares.view','zones.view'], p_zone_id, v_channel);$b$),
  ('admin_zone_market_open_v1', null,
   $b$p_zone_id := public.admin_zone_any_v1(array['services.view','zones.view'], p_zone_id, v_channel);$b$),
  ('admin_zone_market_modules_v1', $a$perform public.admin_zone_scope_v1('marketplace.view', public.admin_scope_zone(p_zone_id), v_channel);$a$,
   $b$if not public.admin_zone_op_v1(array['services.view','zones.view'], public.admin_scope_zone(p_zone_id), v_channel) then
    perform public.admin_zone_scope_v1('marketplace.view', public.admin_scope_zone(p_zone_id), v_channel);
  end if;$b$),
  -- Ofertas o precio fijo son parte del precio: cambiarlos pide «tarifas».
  ('admin_set_zone_service_env_v1', null,
   $b$p_zone_id := public.admin_zone_any_v1(array['services.edit','zones.edit'], p_zone_id, v_channel);
  if not public.is_admin() and exists(
    select 1 from public.service_catalog s
    left join public.zone_service_catalog_base b
      on b.service_key=s.service_key and b.zone_id=p_zone_id and b.channel=v_channel
    where s.service_key=p_service_key
      and (coalesce(p_allow_bidding,true) is distinct from coalesce(b.allow_bidding,s.allow_bidding)
        or coalesce(p_allow_fixed_price,true) is distinct from coalesce(b.allow_fixed_price,s.allow_fixed_price))
  ) then
    perform public.admin_zone_any_v1(array['fares.edit'], p_zone_id, v_channel);
  end if;$b$),
  ('admin_set_zone_service_coming_soon_env_v1', null,
   $b$p_zone_id := public.admin_zone_any_v1(array['services.edit','zones.edit'], p_zone_id, v_channel);$b$),
  ('admin_set_zone_service_price_mode_env_v1', null,
   $b$p_zone_id := public.admin_zone_any_v1(array['fares.edit'], p_zone_id, v_channel);$b$),
  -- Restaurante y Súper («market») lo pone o lo quita solo el principal.
  ('admin_update_zone_landing_order_env_v1', null,
   $b$p_zone_id := public.admin_zone_any_v1(array['services.edit','zones.edit'], p_zone_id, v_channel);
  if not public.is_admin() and (v_order ? 'market') is distinct from coalesce((select
      coalesce(z.passenger_landing_order, '["ride","delivery","market"]'::jsonb) ? 'market'
      from public.service_zones z where z.id=p_zone_id), false) then
    raise exception 'No autorizado';
  end if;$b$),
  ('admin_zone_service_bar_order_v1', null,
   $b$p_zone_id := public.admin_zone_any_v1(array['zones.view'], p_zone_id, v_channel);$b$),
  ('admin_set_zone_service_bar_order_v1', null,
   $b$p_zone_id := public.admin_zone_any_v1(array['zones.edit'], p_zone_id, v_channel);$b$),

  -- ── Ciudad, cobertura y formas de pago: solo ver ──
  ('admin_zone_coverage_get', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_zone_op_v1(array['zones.view'], p_zone_id, p_channel))$b$),
  ('admin_zone_payment_methods', null,
   $b$p_zone_id := public.admin_zone_any_v1(array['zones.view'], p_zone_id);$b$),
  ('admin_zone_payment_methods', $a$'credential_scope',c.credential_scope,$a$,
   $b$'credential_scope',case when public.is_admin() then c.credential_scope end,$b$),
  ('admin_zone_payment_methods', $a$'public_config',m.public_config$a$,
   $b$'public_config',case when public.is_admin() then m.public_config end$b$),
  ('admin_payment_method_catalog_list', null,
   $b$perform public.admin_zone_any_v1(array['zones.view'], null);$b$),
  ('admin_payment_method_catalog_list', $a$jsonb_agg(to_jsonb(c) order by$a$,
   $b$jsonb_agg(case when public.is_admin() then to_jsonb(c) else jsonb_build_object(
      'provider_key',c.provider_key,'display_name',c.display_name,'provider_type',c.provider_type) end order by$b$),
  ('admin_country_list', null,
   $b$perform public.admin_zone_any_v1(array['zones.view'], null);$b$),
  ('admin_country_list', $a$'zones_total',(select$a$, $b$'zones_total',(select case when public.is_admin() then 1 end * $b$),
  ('admin_country_list', $a$'zones_active',(select$a$, $b$'zones_active',(select case when public.is_admin() then 1 end * $b$),
  ('admin_country_list', $a$on v.country_code=c.country_code$a$,
   $b$on v.country_code=c.country_code
    where public.is_admin() or c.country_code=(select upper(z.country_code) from public.service_zones z
      where z.id=public.admin_zone_any_v1(array['zones.view'], null))$b$),

  -- ── Precios ──
  ('admin_fare_list', $a$if not public.is_admin() then
    raise exception 'No autorizado';
  end if;$a$,
   $b$perform public.admin_zone_any_v1(array['fares.view'], null, p_channel);$b$),
  ('admin_fare_list', $a$where f.channel=p_channel$a$,
   $b$where f.channel=p_channel
      and (public.is_admin() or f.zone_id is null
        or f.zone_id=public.admin_zone_any_v1(array['fares.view'], null, p_channel))$b$),
  ('admin_upsert_fare_rule', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$if not public.is_admin() then
    -- Solo la tarifa propia de su ciudad; las de respaldo (sin ciudad) son del principal.
    if p_scope_type is distinct from 'zone_service'
       or not public.admin_zone_op_v1(array['fares.edit'], p_zone_id, p_channel)
       or not exists(select 1 from public.service_catalog s where s.service_key=p_service_key)
       or (p_id is not null and not public.admin_zone_op_v1(array['fares.edit'],
            (select f.zone_id from public.fare_rules f
              where f.id=p_id and f.channel=p_channel and f.scope_type='zone_service'), p_channel)) then
      raise exception 'No autorizado';
    end if;
    perform public.admin_log_action('operator_fare_upsert','fare_rules',coalesce(p_id::text,'nueva'),
      jsonb_build_object('zone_id',p_zone_id,'service',p_service_key,'mode',p_price_mode,'base',p_base_fare,
        'per_km',p_per_km,'minimum',p_minimum_fare,'commission',p_commission_percent));
  end if;$b$),
  ('admin_distance_fare_steps_get', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_zone_op_v1(array['fares.view'], p_zone_id, p_channel))$b$),
  ('admin_distance_fare_steps_replace', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_zone_op_v1(array['fares.edit'], p_zone_id, p_channel))$b$),
  -- El redondeo es por moneda (lo comparten varias ciudades): el operador solo ve el suyo.
  ('admin_fare_rounding_get', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or exists(select 1 from public.service_zones z
      where upper(z.currency_code)=v_currency and public.admin_zone_op_v1(array['fares.view'], z.id, p_channel)))$b$),
  ('admin_special_fare_list', null,
   $b$p_zone_id := public.admin_zone_any_v1(array['fares.view'], p_zone_id, p_channel);$b$),
  ('admin_upsert_special_fare_zone', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$if not public.is_admin() then
    if not public.admin_zone_op_v1(array['fares.edit'], p_zone_id, p_channel)
       or (p_id is not null and not public.admin_zone_op_v1(array['fares.edit'],
            (select s.zone_id from public.fare_special_zones s where s.id=p_id and s.channel=p_channel), p_channel)) then
      raise exception 'No autorizado';
    end if;
  end if;$b$),
  ('admin_fare_time_rules_list', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_zone_op_v1(array['fares.view'], p_zone_id, p_channel))$b$),
  ('admin_fare_time_rule_upsert', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_zone_op_v1(array['fares.edit'], p_zone_id, p_channel))$b$),
  ('admin_fare_time_rule_delete', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_zone_op_v1(array['fares.edit'],
      (select t.zone_id from public.fare_time_rules t where t.id=p_id and t.channel=p_channel), p_channel))$b$),
  ('admin_zone_cancellation_fee_get', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_zone_op_v1(array['fares.view'], p_zone_id, p_channel))$b$),
  ('admin_zone_cancellation_fee_set', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_zone_op_v1(array['fares.edit'], p_zone_id, p_channel))$b$),
  ('admin_zone_cancellation_fee_set', $a$<> 'super_admin'$a$, $b$not in ('super_admin','operator')$b$),
  ('admin_driver_quick_offer_get', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_zone_op_v1(array['fares.view'], p_zone_id, p_channel))$b$),
  ('admin_driver_quick_offer_set', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_zone_op_v1(array['fares.edit'], p_zone_id, p_channel))$b$),
  ('admin_driver_quick_offer_set', $a$<> 'super_admin'$a$, $b$not in ('super_admin','operator')$b$),

  -- ── Adicionales por zona ──
  ('admin_zone_extras_get_v1', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_zone_op_v1(array['fares.view'], p_zone_id, p_channel))$b$),
  ('admin_zone_extras_get_v1', $a$or coalesce(public.admin_access_context()->>'role','') <> 'super_admin'$a$, $b$$b$),
  ('admin_zone_extras_demand_v1', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or public.admin_zone_op_v1(array['fares.view'], p_zone_id, p_channel))$b$),
  ('admin_zone_extras_demand_v1', $a$or coalesce(public.admin_access_context()->>'role','') <> 'super_admin'$a$, $b$$b$),
  -- Pagos extra, comisión y deuda piden además «fares.money».
  ('admin_zone_extras_save_v1', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or (public.admin_zone_op_v1(array['fares.edit'], p_zone_id, p_channel)
      and public.admin_zone_op_v1(array['fares.money'], p_zone_id, p_channel)))$b$),
  ('admin_zone_extras_save_v1', $a$or coalesce(public.admin_access_context()->>'role','') <> 'super_admin'$a$, $b$$b$),
  ('admin_zone_extras_demand_stop_v1', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or exists(select 1 from public.driver_zone_extra_demand_events d
      where d.id=p_event_id and public.admin_zone_op_v1(array['fares.edit'], d.zone_id, d.channel)
      and public.admin_zone_op_v1(array['fares.money'], d.zone_id, d.channel)))$b$),
  ('admin_zone_extras_demand_stop_v1', $a$or coalesce(public.admin_access_context()->>'role','') <> 'super_admin'$a$, $b$$b$),
  ('admin_zone_extras_place_set_v1', $a$not public.is_admin()$a$,
   $b$not (public.is_admin() or exists(select 1 from public.driver_zone_extra_places d
      where d.id=p_place_id and public.admin_zone_op_v1(array['fares.edit'], d.zone_id, d.channel)
      and public.admin_zone_op_v1(array['fares.money'], d.zone_id, d.channel)))$b$),
  ('admin_zone_extras_place_set_v1', $a$or coalesce(public.admin_access_context()->>'role','') <> 'super_admin'$a$, $b$$b$),

  -- ── Ofertado y precio fijo (comisión y límite de deuda) ──
  ('admin_driver_work_get_v1', $a$perform public.admin_driver_work_guard_v1();$a$,
   $b$if not public.admin_zone_op_v1(array['fares.view'], p_zone_id, p_channel) then
    perform public.admin_driver_work_guard_v1();
  end if;$b$),
  ('admin_driver_work_save_v1', $a$perform public.admin_driver_work_guard_v1();$a$,
   $b$if not (public.admin_zone_op_v1(array['fares.edit'], p_zone_id, p_channel)
      and public.admin_zone_op_v1(array['fares.money'], p_zone_id, p_channel)) then
    perform public.admin_driver_work_guard_v1();
  end if;$b$),
  -- La lista trae nombres: pide además «Conductores».
  ('admin_driver_work_people_v1', $a$perform public.admin_driver_work_guard_v1();$a$,
   $b$if not (public.admin_zone_op_v1(array['fares.view'], p_zone_id, p_channel)
      and public.admin_zone_op_v1(array['drivers.view'], p_zone_id, p_channel)) then
    perform public.admin_driver_work_guard_v1();
  end if;$b$),

  -- ── Aliados y sindicatos ──
  ('admin_partner_list(uuid)', null,
   $b$p_zone_id := public.admin_zone_any_v1(array['partners.view'], p_zone_id, 'production');$b$),
  ('admin_partner_dashboard', null,
   $b$if not (public.is_admin() or public.admin_zone_op_v1(array['partners.view'],
      (select o.zone_id from public.partner_organizations o where o.id=p_partner_id))) then
    raise exception 'No autorizado';
  end if;$b$),
  ('admin_partner_settlement_list', null,
   $b$if not (public.is_admin() or public.admin_zone_op_v1(array['partners.view'],
      (select o.zone_id from public.partner_organizations o where o.id=p_partner_id))) then
    raise exception 'No autorizado';
  end if;$b$),
  -- Quién creó o pagó un corte es del equipo central.
  ('admin_partner_settlement_list', $a$jsonb_agg(to_jsonb(s) order by$a$,
   $b$jsonb_agg(case when public.is_admin() then to_jsonb(s) else to_jsonb(s) - 'created_by' - 'paid_by' end order by$b$),
  ('admin_partner_payment_list', null,
   $b$if not (public.is_admin() or public.admin_zone_op_v1(array['partners.view'],
      (select o.zone_id from public.partner_organizations o where o.id=p_partner_id))) then
    raise exception 'No autorizado';
  end if;$b$),
  -- Un conductor que hoy es de otra ciudad no sale con su nombre.
  ('admin_partner_payment_list', $a$pay.driver_id,coalesce(u.full_name,au.email::text,'') driver_name,$a$,
   $b$case when public.is_admin() or d.zone_id=o.zone_id then pay.driver_id end driver_id,
      case when public.is_admin() then coalesce(u.full_name,au.email::text,'')
        when d.zone_id=o.zone_id then coalesce(u.full_name,'Conductor')
        else 'Persona de otra ciudad' end driver_name,$b$),
  ('admin_partner_payment_list', $a$left join auth.users au on au.id=pay.driver_id$a$,
   $b$left join auth.users au on au.id=pay.driver_id
      left join public.driver_profiles d on d.id=pay.driver_id
      left join public.partner_organizations o on o.id=pay.partner_id$b$),
  ('admin_upsert_partner', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$if not public.is_admin() then
    if not public.admin_zone_op_v1(array['partners.edit'], p_zone_id)
       or (p_id is not null and not public.admin_zone_op_v1(array['partners.edit'],
            (select o.zone_id from public.partner_organizations o where o.id=p_id))) then
      raise exception 'No autorizado';
    end if;
    if coalesce(p_commission_percent,
          (select o.commission_percent from public.partner_organizations o where o.id=p_id), 0)
        is distinct from coalesce((select o.commission_percent from public.partner_organizations o where o.id=p_id), 0)
       and not public.admin_zone_op_v1(array['partners.money'], p_zone_id) then
      raise exception 'No tienes permiso para cambiar la comisión del aliado';
    end if;
    perform public.admin_log_action('operator_partner_upsert','partner',coalesce(p_id::text,'nuevo'),
      jsonb_build_object('zone_id',p_zone_id,'name',p_name,'commission',p_commission_percent,'status',p_status));
  end if;$b$),
  ('partner_save_branding', $a$if not public.is_admin() and not exists ($a$,
   $b$if not public.is_admin() and not public.admin_zone_op_v1(array['partners.edit'],
      (select o.zone_id from public.partner_organizations o where o.id=p_partner_id))
    and not exists ($b$),
  ('admin_create_partner_settlement', null,
   $b$if not (public.is_admin() or public.admin_zone_op_v1(array['partners.money'],
      (select o.zone_id from public.partner_organizations o where o.id=p_partner_id))) then
    raise exception 'No autorizado';
  end if;$b$),
  ('admin_mark_partner_settlement_paid', null,
   $b$if not (public.is_admin() or exists(select 1 from public.partner_settlements s
      where s.id=p_settlement_id and public.admin_zone_op_v1(array['partners.money'], s.zone_id, s.channel))) then
    raise exception 'No autorizado';
  end if;$b$)
  ) t(fn, antes, despues) loop
    v_oid := case when position('(' in x.fn) > 0 then ('public.' || x.fn)::regprocedure::oid
      else ('public.' || x.fn)::regproc::oid end;
    v_def := pg_get_functiondef(v_oid);
    x.antes := coalesce(x.antes, no_admin);
    if length(v_def) - length(replace(v_def, x.antes, '')) <> length(x.antes) then
      raise exception 'Texto esperado no encontrado una sola vez en %: %', x.fn, x.antes;
    end if;
    execute replace(v_def, x.antes, x.despues);
  end loop;
end $mig$;

-- El logo de un aliado de su ciudad.
create or replace function public.admin_partner_operator_logo_v1(p_name text)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select exists(select 1 from public.partner_organizations o
    where o.id::text = split_part(p_name, '/', 1) and public.admin_zone_op_v1(array['partners.edit'], o.zone_id))
$$;
revoke all on function public.admin_partner_operator_logo_v1(text) from public, anon;
grant execute on function public.admin_partner_operator_logo_v1(text) to authenticated;

drop policy if exists partner_logo_operator_write on storage.objects;
create policy partner_logo_operator_write on storage.objects for insert to authenticated
  with check (bucket_id = 'partner-logos' and public.admin_partner_operator_logo_v1(name));

update public.admin_operator_module_capabilities set runtime_ready = true, updated_at = now()
where module_key in ('services','zones','partners');
