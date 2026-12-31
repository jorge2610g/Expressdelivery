-- Módulo «Restaurantes y Súper» para el operador de zona: ve y cambia solo lo de su ciudad y en
-- Producción. El administrador principal pasa igual que antes.
-- Siguen siendo solo del principal: accesos y contraseñas de los locales, asignar usuarios, locales
-- de demostración, reembolsos, la cuenta bancaria de Express, los tipos de local y textos generales,
-- los interruptores y todo lo que no tiene ciudad.

insert into public.admin_permission_catalog(key, module_key, group_label, label, sort_order, sensitive) values
  ('marketplace.approve','marketplace','Restaurantes','Aprobar o rechazar locales nuevos',88,false),
  ('marketplace.orders','marketplace','Restaurantes','Atender pedidos de los locales',89,true),
  ('marketplace.money','marketplace','Restaurantes','Tarifas, comisión, cortes, saldos y Express Plus',90,true)
on conflict (key) do nothing;

-- Ciudad de un local. Los de demostración de Prueba no son de ninguna ciudad para el operador.
create or replace function public.admin_marketplace_merchant_zone_v1(p_merchant uuid)
returns uuid language sql stable security definer set search_path to 'public' as $$
  select m.zone_id from public.marketplace_merchants m
  where m.id = p_merchant and not exists (
    select 1 from public.marketplace_demo_restaurants d where d.merchant_id = m.id and d.channel = 'preview')
$$;

-- ¿Quien llama es un operador con este permiso en esa ciudad? (Para el principal devuelve falso.)
create or replace function public.admin_marketplace_op_can_v1(p_perm text, p_zone uuid, p_channel text default null)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select coalesce(public.admin_zone_role_now() = 'operator' and public.admin_can(p_perm, p_zone), false)
    and (p_channel is null or p_channel = 'production')
    and exists (select 1 from public.admin_operator_module_capabilities c
                 where c.module_key = 'marketplace' and c.runtime_ready)
$$;

-- Cambiar tarifas o formas de pago pide además «dinero». El principal pasa.
create or replace function public.admin_marketplace_money_change_v1(p_zone uuid)
returns void language plpgsql stable security definer set search_path to 'public' as $$
begin
  if public.is_admin() or public.admin_marketplace_op_can_v1('marketplace.money', p_zone) then return; end if;
  raise exception 'No tienes permiso para cambiar tarifas o formas de pago. Pide «Tarifas, comisión, cortes, saldos y Express Plus».';
end $$;

-- Secciones del inicio que son de Restaurante o Súper (las demás siguen siendo del principal).
create or replace function public.admin_marketplace_store_section_v1(p_kind text, p_service text)
returns boolean language sql immutable as $$
  select coalesce(p_kind <> 'banners' and p_service in ('restaurants','markets'), false)
$$;

revoke all on function public.admin_marketplace_money_change_v1(uuid) from public, anon, authenticated;
revoke all on function public.admin_marketplace_store_section_v1(text, text) from public, anon, authenticated;
revoke all on function public.admin_marketplace_merchant_zone_v1(uuid) from public, anon, authenticated;
revoke all on function public.admin_marketplace_op_can_v1(text, uuid, text) from public, anon, authenticated;

-- Cambios puntuales. Si el texto esperado no está una sola vez, no se aplica nada.
do $mig$
declare x record; v_def text;
begin
  for x in select * from (values
  -- ── Ver ──
  ('admin_delivery_dashboard', $a$or not public.is_admin()$a$,
   $b$or not (public.is_admin() or public.admin_marketplace_op_can_v1('marketplace.view', p_zone_id, p_channel))$b$),

  ('admin_marketplace_state_scoped', $a$p_zone_id := public.admin_scope_zone(p_zone_id);$a$,
   $b$p_zone_id := public.admin_zone_scope_v1('marketplace.view', p_zone_id);$b$),
  ('admin_marketplace_state_scoped', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$if not public.is_admin() then
    select z.country_code into p_country_code from public.service_zones z where z.id = p_zone_id;
  end if;$b$),
  ('admin_marketplace_state_scoped', $a$where m.zone_id=p_zone_id$a$,
   $b$where m.zone_id=p_zone_id and (public.is_admin() or public.admin_marketplace_merchant_zone_v1(m.id) is not null)$b$),

  ('admin_marketplace_merchant_detail', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$perform public.admin_zone_require_v1('marketplace.view', public.admin_marketplace_merchant_zone_v1(p_merchant_id));$b$),
  ('admin_marketplace_merchant_users', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$perform public.admin_zone_require_v1('marketplace.view', public.admin_marketplace_merchant_zone_v1(p_merchant_id));$b$),
  ('admin_marketplace_merchant_commission_get', $a$if auth.uid() is null or not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$if auth.uid() is null then raise exception 'No autorizado'; end if;
  perform public.admin_zone_require_v1('marketplace.view', public.admin_marketplace_merchant_zone_v1(p_merchant_id));$b$),
  ('admin_marketplace_list_service_categories', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$p_zone_id := public.admin_zone_scope_v1('marketplace.view', p_zone_id);$b$),
  ('admin_marketplace_list_home_sections', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$perform public.admin_zone_scope_v1('marketplace.view', null);$b$),
  ('admin_marketplace_list_home_sections', $a$left join public.service_zones z on z.id=h.zone_id$a$,
   $b$left join public.service_zones z on z.id=h.zone_id
      where public.is_admin() or h.zone_id = public.admin_zone_scope_v1('marketplace.view', null)$b$),
  ('admin_home_sections_list', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$perform public.admin_zone_scope_v1('marketplace.view', v_zone, v_env);$b$),
  ('admin_zone_market_modules_v1', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$perform public.admin_zone_scope_v1('marketplace.view', public.admin_scope_zone(p_zone_id), v_channel);$b$),
  ('admin_marketplace_restaurant_requirements', $a$if not public.is_admin() then raise exception 'Solo Admin puede revisar requisitos'; end if;$a$,
   $b$p_zone_id := public.admin_zone_scope_v1('marketplace.view', p_zone_id, p_channel);$b$),
  ('admin_marketplace_merchant_applications', $a$if not public.is_admin() then raise exception 'Solo Admin puede revisar solicitudes'; end if;$a$,
   $b$p_zone_id := public.admin_zone_scope_v1('marketplace.view', p_zone_id, p_channel);$b$),
  ('admin_marketplace_orders_v2', $a$perform public.admin_operator_assert_module('delivery_orders');$a$,
   $b$if not public.admin_marketplace_op_can_v1('marketplace.view', v_zone) then
    perform public.admin_operator_assert_module('delivery_orders');
  end if;$b$),
  ('admin_marketplace_settlements_v1', $a$or not public.is_admin()$a$,
   $b$or not (public.is_admin() or public.admin_marketplace_op_can_v1('marketplace.view', p_zone_id, p_channel))$b$),
  ('admin_marketplace_settlements_v1', $a$'can_review', v_access->>'role' = 'super_admin',$a$,
   $b$'can_review', public.is_admin() or public.admin_marketplace_op_can_v1('marketplace.money', p_zone_id, p_channel),$b$),
  ('admin_marketplace_weekly_cuts', $a$not public.is_admin() or$a$,
   $b$not (public.is_admin() or public.admin_marketplace_op_can_v1('marketplace.view', p_zone_id, p_channel)) or$b$),
  ('admin_express_payouts_v1', $a$or not public.is_admin()$a$,
   $b$or not (public.is_admin() or public.admin_marketplace_op_can_v1('marketplace.view', p_zone_id, p_channel))$b$),
  ('admin_express_payouts_v1', $a$'can_pay',v_access->>'role'='super_admin',$a$,
   $b$'can_pay',public.is_admin() or public.admin_marketplace_op_can_v1('marketplace.money', p_zone_id, p_channel),$b$),
  ('admin_settlement_account_get_v1', $a$or not public.is_admin()$a$,
   $b$or not (public.is_admin() or public.admin_marketplace_op_can_v1('marketplace.view', p_zone_id, p_channel))$b$),

  -- Los pedidos de hoy en la ficha del local (sin acciones de reparto: esas siguen siendo delivery.*).
  ('admin_service_rows_v1', $a$where (x.kind = 'ride' and$a$,
   $b$where (x.kind = 'order' and public.admin_marketplace_op_can_v1('marketplace.view', p_zone))
       or (x.kind = 'ride' and$b$),

  -- La lista de repartidores para asignar sigue pidiendo los permisos de entregas.
  ('admin_service_drivers_v1', $a$if r is null then$a$,
   $b$if r is null or (l.kind = 'order' and public.admin_zone_role_now() = 'operator'
       and not (public.admin_can('delivery.view', l.zone) or public.admin_can('delivery_orders.view', l.zone))) then$b$),

  -- ── Cambiar el local, sus productos y la portada ──
  ('admin_marketplace_upsert_merchant', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$if not public.is_admin() then
    -- La ciudad nueva y la actual: no se puede tocar ni mover un local de otra ciudad.
    perform public.admin_zone_require_v1('marketplace.edit', p_zone_id);
    if p_id is not null then
      perform public.admin_zone_require_v1('marketplace.edit', public.admin_marketplace_merchant_zone_v1(p_id));
    end if;
    p_preview_visible := coalesce((select m.preview_visible from public.marketplace_merchants m where m.id=p_id), false);
    if greatest(0,coalesce(p_delivery_fee,0)) is distinct from
        coalesce((select m.delivery_fee from public.marketplace_merchants m where m.id=p_id), 0) then
      perform public.admin_marketplace_money_change_v1(p_zone_id);
    end if;
  end if;$b$),
  ('admin_marketplace_update_merchant_v2', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$perform public.admin_zone_require_v1('marketplace.edit', public.admin_marketplace_merchant_zone_v1(p_merchant_id));$b$),
  ('admin_marketplace_update_product_v2', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$perform public.admin_zone_require_v1('marketplace.edit', public.admin_marketplace_merchant_zone_v1(
    (select p.merchant_id from public.marketplace_products p where p.id = p_product_id)));$b$),
  ('admin_marketplace_set_merchant_media', $a$if auth.uid() is null or not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$if auth.uid() is null then raise exception 'No autorizado'; end if;
  perform public.admin_zone_require_v1('marketplace.edit', public.admin_marketplace_merchant_zone_v1(p_merchant_id));$b$),
  ('admin_marketplace_set_merchant_tags', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$perform public.admin_zone_require_v1('marketplace.edit', public.admin_marketplace_merchant_zone_v1(p_merchant_id));$b$),
  ('admin_marketplace_update_merchant_logistics', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$perform public.admin_zone_require_v1('marketplace.edit', public.admin_marketplace_merchant_zone_v1(p_merchant_id));
  -- Cambiar adónde transfieren los clientes es cosa de dinero.
  if not public.is_admin() and nullif(trim(coalesce(p_transfer_instructions,'')),'') is distinct from
      (select nullif(trim(coalesce(m.transfer_instructions,'')),'') from public.marketplace_merchants m where m.id=p_merchant_id) then
    perform public.admin_zone_require_v1('marketplace.money', public.admin_marketplace_merchant_zone_v1(p_merchant_id));
  end if;$b$),
  ('admin_marketplace_set_service_settings', $a$if auth.uid() is null or not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$if auth.uid() is null then raise exception 'No autorizado'; end if;
  perform public.admin_zone_require_v1('marketplace.edit', public.admin_marketplace_merchant_zone_v1(p_merchant_id));
  if not exists(select 1 from public.marketplace_merchants m where m.id = p_merchant_id
      and m.courier_pricing is not distinct from p_courier_pricing
      and m.menu_fee_pricing is not distinct from p_menu_pricing
      and m.courier_flat_fare is not distinct from (case when p_courier_pricing = 'flat' then p_courier_flat_fare end)
      and m.menu_flat_fee is not distinct from (case when p_menu_pricing = 'flat' then p_menu_flat_fee end)
      and (p_menu_pricing is distinct from 'flat' or m.delivery_fee is not distinct from p_menu_flat_fee)) then
    perform public.admin_marketplace_money_change_v1(public.admin_marketplace_merchant_zone_v1(p_merchant_id));
  end if;$b$),
  ('admin_marketplace_upsert_home_section_v2', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$if not public.is_admin() then
    perform public.admin_zone_require_v1('marketplace.edit', p_zone_id);
    if p_id is not null then
      perform public.admin_zone_require_v1('marketplace.edit',
        (select h.zone_id from public.marketplace_home_sections h where h.id=p_id));
    end if;
    p_preview_visible := coalesce((select h.preview_visible from public.marketplace_home_sections h where h.id=p_id), false);
    p_country_code := (select z.country_code from public.service_zones z where z.id=p_zone_id);
  end if;$b$),
  ('admin_marketplace_delete_home_section', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$perform public.admin_zone_require_v1('marketplace.edit',
    (select h.zone_id from public.marketplace_home_sections h where h.id=p_id));$b$),
  ('admin_marketplace_upsert_service_category', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$if not public.is_admin() then
    perform public.admin_zone_require_v1('marketplace.edit', p_zone_id);
    if p_id is not null then
      perform public.admin_zone_require_v1('marketplace.edit',
        (select c.zone_id from public.marketplace_service_categories c where c.id=p_id));
    end if;
    p_preview_visible := coalesce((select c.preview_visible from public.marketplace_service_categories c where c.id=p_id), false);
  end if;$b$),
  ('admin_marketplace_delete_service_category', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$perform public.admin_zone_require_v1('marketplace.edit',
    (select c.zone_id from public.marketplace_service_categories c where c.id=p_id));$b$),
  -- Anuncios: el del operador queda siempre en su ciudad.
  ('admin_marketplace_upsert_banner_v2', $a$v_id uuid;$a$, $b$v_id uuid;
  v_zone uuid;$b$),
  ('admin_marketplace_upsert_banner_v2', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$if not public.is_admin() then
    v_zone := public.admin_zone_scope_v1('marketplace.edit', null);
    if p_id is not null then
      perform public.admin_zone_require_v1('marketplace.edit',
        (select b.zone_id from public.marketplace_banners b where b.id=p_id));
    end if;
    p_preview_visible := coalesce((select b.preview_visible from public.marketplace_banners b where b.id=p_id), false);
  end if;$b$),
  ('admin_marketplace_upsert_banner_v2', $a$return v_id;$a$,
   $b$if v_zone is not null then
    update public.marketplace_banners set zone_id=v_zone where id=v_id and zone_id is null;
  end if;
  return v_id;$b$),
  ('admin_marketplace_upsert_banner_v3', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$perform public.admin_zone_scope_v1('marketplace.edit', null);$b$),
  ('admin_marketplace_upsert_banner_v3', $a$perform public.admin_scope_zone(v_merchant.zone_id);$a$,
   $b$perform public.admin_scope_zone(v_merchant.zone_id);
    perform public.admin_zone_require_v1('marketplace.edit', public.admin_marketplace_merchant_zone_v1(p_merchant_id));$b$),
  ('admin_marketplace_upsert_banner_v3', $a$when merchant_id is not null then null$a$,
   $b$when merchant_id is not null and public.is_admin() then null$b$),
  ('admin_home_section_save', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$perform public.admin_zone_scope_v1('marketplace.edit', v_zone, v_env);
  if not public.is_admin() and (not public.admin_marketplace_store_section_v1(p_kind, p_service_key)
      or exists(select 1 from public.passenger_home_sections h where h.id=p_id
        and not public.admin_marketplace_store_section_v1(h.kind, h.service_key))) then
    raise exception 'No autorizado: esa sección solo la cambia el administrador principal';
  end if;
  if not public.is_admin() and exists(
    select 1 from unnest(v_items) i(id)
    where not exists(select 1 from public.marketplace_merchants m where m.id=i.id and m.zone_id=v_zone)
      and not exists(select 1 from public.marketplace_products p
        join public.marketplace_merchants m on m.id=p.merchant_id where p.id=i.id and m.zone_id=v_zone)
  ) then raise exception 'No autorizado: hay elementos de otra ciudad'; end if;$b$),
  ('admin_home_section_delete', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$perform public.admin_zone_scope_v1('marketplace.edit', v_zone, v_env);
  if not public.is_admin() and exists(select 1 from public.passenger_home_sections h where h.id=p_id
      and not public.admin_marketplace_store_section_v1(h.kind, h.service_key)) then
    raise exception 'No autorizado: esa sección solo la cambia el administrador principal';
  end if;$b$),
  ('admin_home_sections_order', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$perform public.admin_zone_scope_v1('marketplace.edit', v_zone, v_env);
  if not public.is_admin() then
    -- Las de otros servicios no pueden cambiar de lugar; las demás ocupan los puestos que ya había.
    if exists(
      select 1 from (select h.id, h.kind, h.service_key, row_number() over (order by h.sort_order, h.created_at) as n
          from public.passenger_home_sections h where h.zone_id=v_zone and h.environment=v_env) s
      left join unnest(p_ids) with ordinality o(id,n) on o.id=s.id
      where not public.admin_marketplace_store_section_v1(s.kind, s.service_key) and o.n is distinct from s.n
    ) then raise exception 'No autorizado: esa sección solo la mueve el administrador principal'; end if;
    update public.passenger_home_sections h set sort_order=s.sort_order, updated_at=now()
    from (select x.sort_order, row_number() over (order by x.sort_order, x.created_at) as n
        from public.passenger_home_sections x where x.zone_id=v_zone and x.environment=v_env) s
    join unnest(p_ids) with ordinality o(id,n) on o.n=s.n
    where h.id=o.id and h.zone_id=v_zone and h.environment=v_env
      and public.admin_marketplace_store_section_v1(h.kind, h.service_key);
    return;
  end if;$b$),
  ('admin_marketplace_upsert_restaurant_requirement', $a$if not public.is_admin() then raise exception 'Solo Admin puede editar requisitos'; end if;$a$,
   $b$perform public.admin_zone_require_v1('marketplace.edit', p_zone_id, p_channel);
  if p_id is not null then
    perform public.admin_zone_require_v1('marketplace.edit',
      (select r.zone_id from public.marketplace_merchant_requirements r where r.id=p_id),
      (select r.channel from public.marketplace_merchant_requirements r where r.id=p_id));
  end if;$b$),
  ('admin_marketplace_delete_restaurant_requirement', $a$if not public.is_admin() then raise exception 'Solo Admin puede eliminar requisitos'; end if;$a$,
   $b$perform public.admin_zone_require_v1('marketplace.edit',
    (select r.zone_id from public.marketplace_merchant_requirements r where r.id=p_id),
    (select r.channel from public.marketplace_merchant_requirements r where r.id=p_id));$b$),

  -- ── Aprobar locales nuevos ──
  ('admin_marketplace_approve_merchant_application', $a$if not public.is_admin() then raise exception 'Solo Admin puede aprobar solicitudes'; end if;$a$, $b$$b$),
  ('admin_marketplace_approve_merchant_application', $a$if not found or v_app.status<>'pending' then$a$,
   $b$perform public.admin_zone_require_v1('marketplace.approve',
    coalesce(v_app.zone_id, public.service_zone_id_for_point(v_app.latitude, v_app.longitude)), v_app.channel);
  perform public.admin_zone_require_v1('marketplace.approve', p_zone_id, v_app.channel);
  if not found or v_app.status<>'pending' then$b$),
  ('admin_marketplace_reject_merchant_application', $a$if not public.is_admin() then raise exception 'Solo Admin puede rechazar solicitudes'; end if;$a$,
   $b$perform public.admin_zone_require_v1('marketplace.approve',
    (select coalesce(a.zone_id, public.service_zone_id_for_point(a.latitude, a.longitude))
       from public.marketplace_merchant_applications a where a.id=p_application_id),
    (select a.channel from public.marketplace_merchant_applications a where a.id=p_application_id));$b$),

  -- ── Envío de la ciudad y Express Plus ──
  ('admin_marketplace_update_zone_phase2', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$perform public.admin_zone_require_v1('marketplace.edit', p_zone_id);
  -- Encender el servicio, el pago en línea o Plus sigue siendo del principal: se conserva lo que había.
  if not public.is_admin() then
    select s.preview_enabled, s.production_enabled, s.online_enabled, s.plus_enabled
      into p_preview_enabled, p_production_enabled, p_online_enabled, p_plus_enabled
      from public.marketplace_zone_settings s where s.zone_id = p_zone_id;
    if not found then
      p_preview_enabled := false; p_production_enabled := false; p_online_enabled := false; p_plus_enabled := false;
    end if;
  end if;
  if not exists(select 1 from public.marketplace_zone_settings s where s.zone_id = p_zone_id
      and s.customer_base_fee is not distinct from greatest(coalesce(p_customer_base_fee,0),0)
      and s.customer_per_km is not distinct from greatest(coalesce(p_customer_per_km,0),0)
      and s.customer_min_fee is not distinct from greatest(coalesce(p_customer_min_fee,0),0)
      and s.driver_base_payout is not distinct from greatest(coalesce(p_driver_base_payout,0),0)
      and s.driver_per_km is not distinct from greatest(coalesce(p_driver_per_km,0),0)
      and s.driver_min_payout is not distinct from greatest(coalesce(p_driver_min_payout,0),0)
      and s.priority_enabled is not distinct from coalesce(p_priority_enabled,true)
      and s.priority_customer_fee is not distinct from greatest(coalesce(p_priority_customer_fee,0),0)
      and s.priority_driver_bonus is not distinct from greatest(coalesce(p_priority_driver_bonus,0),0)
      and s.cash_enabled is not distinct from coalesce(p_cash_enabled,true)
      and s.transfer_enabled is not distinct from coalesce(p_transfer_enabled,false)) then
    perform public.admin_marketplace_money_change_v1(p_zone_id);
  end if;$b$),
  ('admin_marketplace_delivery_rate_components', $a$or not public.is_admin()$a$, $b$$b$),
  ('admin_marketplace_delivery_rate_components', $a$or v_access->>'role'<>'super_admin'$a$, $b$$b$),
  ('admin_marketplace_delivery_rate_components', $a$select z.currency_code into v_zone$a$,
   $b$perform public.admin_zone_require_v1('marketplace.edit', p_zone_id);
 if not exists(select 1 from public.marketplace_zone_settings s where s.zone_id=p_zone_id
     and s.driver_pickup_fee is not distinct from p_pickup and s.driver_per_km is not distinct from p_km
     and s.driver_dropoff_fee is not distinct from p_dropoff and s.customer_service_fee is not distinct from p_service_fee) then
   perform public.admin_marketplace_money_change_v1(p_zone_id);
 end if;
 select z.currency_code into v_zone$b$),
  ('admin_marketplace_upsert_plus_plan', $a$if not public.is_admin() then
    raise exception 'No autorizado';
  end if;$a$,
   $b$perform public.admin_zone_require_v1('marketplace.money', p_zone_id);
  if not public.is_admin() then
    if exists(select 1 from public.marketplace_plus_plans p where p.id=p_id) then
      perform public.admin_zone_require_v1('marketplace.money',
        (select p.zone_id from public.marketplace_plus_plans p where p.id=p_id));
    end if;
    p_preview_visible := coalesce((select p.preview_visible from public.marketplace_plus_plans p where p.id=p_id), false);
  end if;$b$),
  ('admin_marketplace_set_plus_merchant_benefit', $a$if not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$perform public.admin_zone_require_v1('marketplace.money', public.admin_marketplace_merchant_zone_v1(p_merchant_id));$b$),

  -- ── Dinero: comisión, cortes y saldos ──
  ('admin_marketplace_merchant_commission_set', $a$if auth.uid() is null or not public.is_admin() then raise exception 'No autorizado'; end if;$a$,
   $b$if auth.uid() is null then raise exception 'No autorizado'; end if;
  perform public.admin_zone_require_v1('marketplace.money', public.admin_marketplace_merchant_zone_v1(p_merchant_id));$b$),
  ('marketplace_cut_admin_check_v1', $a$or not public.is_admin()$a$,
   $b$or not (public.is_admin() or public.admin_marketplace_op_can_v1(
       case when p_write then 'marketplace.money' else 'marketplace.view' end, p_zone_id, p_channel))$b$),
  ('marketplace_cut_admin_check_v1', $a$if p_write and coalesce(v_access->>'role','')<>'super_admin' then$a$,
   $b$if p_write and not public.is_admin()
     and not public.admin_marketplace_op_can_v1('marketplace.money', p_zone_id, p_channel) then$b$),
  ('admin_marketplace_cut_schedule_v1', $a$coalesce(public.admin_access_context()->>'role'='super_admin',false)$a$,
   $b$public.is_admin() or public.admin_marketplace_op_can_v1('marketplace.money', p_zone_id, p_channel)$b$),
  ('admin_marketplace_review_weekly_cut', $a$or not public.is_admin()$a$, $b$$b$),
  ('admin_marketplace_review_weekly_cut', $a$or v_access->>'role'<>'super_admin'$a$, $b$$b$),
  ('admin_marketplace_review_weekly_cut', $a$if v_cut.id is null or$a$,
   $b$perform public.admin_zone_require_v1('marketplace.money', v_cut.zone_id, v_cut.channel);
 if v_cut.id is null or$b$),
  ('admin_express_payout_paid_v1', $a$or not public.is_admin() or coalesce(v_access->>'role','')<>'super_admin'$a$, $b$$b$),
  ('admin_express_payout_paid_v1', $a$if v.id is null or$a$,
   $b$perform public.admin_zone_require_v1('marketplace.money', v.zone_id, v.channel);
  if v.id is null or$b$),
  ('marketplace_payout_file_access_v1', $a$if (v_kind='pago' or not p_write) and public.is_admin() then$a$,
   $b$if (v_kind='pago' or not p_write) and public.admin_marketplace_op_can_v1(
      case when p_write then 'marketplace.money' else 'marketplace.view' end,
      case when v_kind='qr' then public.admin_marketplace_merchant_zone_v1(v_merchant) else v_zone end, v_channel)
    then return true; end if;
  if (v_kind='pago' or not p_write) and public.is_admin() then$b$),
  ('marketplace_settle_balance', $a$v_is_admin:=public.is_admin();$a$,
   $b$v_is_admin:=public.is_admin()
    or public.admin_marketplace_op_can_v1('marketplace.money', v_order.zone_id, v_order.channel);$b$),

  -- ── Pedidos ──
  -- Fallo que ya existía: sin repartidor asignado la comprobación daba null y cualquiera con sesión
  -- podía leer el pedido.
  ('marketplace_order_detail', $a$if not v_allowed then$a$, $b$if v_allowed is not true then$b$),
  ('marketplace_order_detail', $a$or public.is_admin() or exists($a$,
   $b$or public.is_admin() or public.admin_marketplace_op_can_v1('marketplace.view', v_order.zone_id, v_order.channel)
    or exists($b$),
  ('marketplace_order_detail', $a$or public.marketplace_is_merchant_member(v_order.merchant_id))),$a$,
   $b$or public.marketplace_is_merchant_member(v_order.merchant_id)
        or public.admin_marketplace_op_can_v1('marketplace.orders', v_order.zone_id, v_order.channel))),$b$),
  ('marketplace_order_detail', $a$when public.is_admin() then to_jsonb(f)$a$,
   $b$when public.is_admin() or public.admin_marketplace_op_can_v1('marketplace.view', v_order.zone_id, v_order.channel)
        then to_jsonb(f)$b$),
  -- Cancelar sigue cerrado al operador: la función de cancelación solo acepta al local o al principal.
  ('marketplace_order_set_status', $a$v_allowed:=public.is_admin()$a$,
   $b$v_allowed:=public.is_admin()
    or public.admin_marketplace_op_can_v1('marketplace.orders', v_order.zone_id, v_order.channel)$b$),
  ('marketplace_review_transfer', $a$v_allowed:=public.is_admin()$a$,
   $b$v_allowed:=public.is_admin()
    or public.admin_marketplace_op_can_v1('marketplace.orders', v_order.zone_id, v_order.channel)$b$),
  ('marketplace_review_transfer', $a$case when public.is_admin() then 'admin' else 'merchant' end$a$,
   $b$case when public.is_admin()
        or public.admin_marketplace_op_can_v1('marketplace.orders', v_order.zone_id, v_order.channel)
        then 'admin' else 'merchant' end$b$),
  ('marketplace_mark_driver_paid', $a$v_allowed:=public.is_admin()$a$,
   $b$v_allowed:=public.is_admin()
    or public.admin_marketplace_op_can_v1('marketplace.orders', v_order.zone_id, v_order.channel)$b$),
  ('marketplace_mark_driver_paid', $a$case when public.is_admin() then 'admin' else 'merchant' end$a$,
   $b$case when public.is_admin()
      or public.admin_marketplace_op_can_v1('marketplace.orders', v_order.zone_id, v_order.channel)
      then 'admin' else 'merchant' end$b$),

  -- El fondo del viaje gratis no es de Restaurantes: no se abre al marcar el módulo como listo.
  ('admin_free_trip_background_save_v1', $a$perform public.admin_operator_assert_module('marketplace');$a$,
   $b$if not public.is_admin() then raise exception 'No autorizado para cambiar el fondo'; end if;$b$)
  ) t(fn, antes, despues) loop
    v_def := pg_get_functiondef(('public.' || x.fn)::regproc);
    if length(v_def) - length(replace(v_def, x.antes, '')) <> length(x.antes) then
      raise exception 'Texto esperado no encontrado una sola vez en %: %', x.fn, x.antes;
    end if;
    execute replace(v_def, x.antes, x.despues);
  end loop;
end $mig$;

-- El estado de «Envío y Plus» traía todas las ciudades: al operador, solo la suya.
create or replace function public.admin_marketplace_phase2_state()
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  -- null = principal (todo); el operador recibe su ciudad.
  v_zone uuid := public.admin_zone_scope_v1('marketplace.view', null);
begin
  return jsonb_build_object(
    'zones',(
      select coalesce(jsonb_agg(
          to_jsonb(s) || jsonb_build_object('zone_key',z.zone_key,'zone_name',z.name,'country',z.country,
            'country_code',z.country_code,'currency_code',z.currency_code)
          order by z.country,z.city,z.name), '[]'::jsonb)
      from public.marketplace_zone_settings s
      join public.service_zones z on z.id=s.zone_id
      where v_zone is null or s.zone_id=v_zone
    ),
    'plus_plans',(
      select coalesce(jsonb_agg(
          to_jsonb(p) || jsonb_build_object('zone_key',z.zone_key,'zone_name',z.name,'country',z.country,
            'country_code',z.country_code)
          order by z.name,p.name), '[]'::jsonb)
      from public.marketplace_plus_plans p
      join public.service_zones z on z.id=p.zone_id
      where v_zone is null or p.zone_id=v_zone
    ),
    'benefits',(
      select coalesce(jsonb_agg(
          to_jsonb(b) || jsonb_build_object('merchant_name',m.name,'zone_id',m.zone_id,'country',z.country,
            'country_code',z.country_code)
          order by m.name), '[]'::jsonb)
      from public.marketplace_plus_merchant_benefits b
      join public.marketplace_merchants m on m.id=b.merchant_id
      left join public.service_zones z on z.id=m.zone_id
      where v_zone is null or public.admin_marketplace_merchant_zone_v1(m.id)=v_zone
    ),
    'merchants',(
      select coalesce(jsonb_agg(jsonb_build_object(
            'id',m.id,'name',m.name,'zone_id',m.zone_id,'zone_key',z.zone_key,'zone_name',z.name,
            'country',z.country,'country_code',z.country_code,'active',m.active)
          order by z.name,m.name), '[]'::jsonb)
      from public.marketplace_merchants m
      left join public.service_zones z on z.id=m.zone_id
      where v_zone is null or public.admin_marketplace_merchant_zone_v1(m.id)=v_zone
    ),
    'recent_orders',(
      select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc), '[]'::jsonb)
      from (
        select o.id,o.channel,o.status,o.payment_method,o.payment_status,
          o.currency_code,o.total_amount,o.driver_payout,o.tip_amount,o.express_margin,o.created_at,
          o.transfer_receipt_url,o.transfer_submitted_at,o.zone_id,
          m.name merchant_name,z.zone_key,z.name as zone_name,z.country,z.country_code
        from public.marketplace_orders o
        join public.marketplace_merchants m on m.id=o.merchant_id
        join public.service_zones z on z.id=o.zone_id
        where v_zone is null or (o.zone_id=v_zone and o.channel='production')
        order by o.created_at desc
        limit 50
      ) x
    )
  );
end;
$function$;

-- Archivos que el panel abre: documentos de solicitudes, comprobantes de cortes y del chat del pedido.
create or replace function public.admin_marketplace_operator_file_v1(p_bucket text, p_name text)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select case p_bucket
    when 'marketplace-merchant-requirements' then exists(
      select 1 from public.marketplace_merchant_requirement_submissions s
      join public.marketplace_merchant_applications a on a.id=s.application_id
      where s.object_path=p_name and public.admin_marketplace_op_can_v1('marketplace.view',
        coalesce(a.zone_id, public.service_zone_id_for_point(a.latitude, a.longitude)), a.channel))
    when 'marketplace-weekly-receipts' then exists(
      select 1 from public.marketplace_weekly_cuts c
      where c.id::text=split_part(p_name,'/',1)
        and public.admin_marketplace_op_can_v1('marketplace.view', c.zone_id, c.channel))
    when 'marketplace-order-chat' then exists(
      select 1 from public.marketplace_orders o
      where o.id::text=split_part(p_name,'/',1)
        and public.admin_marketplace_op_can_v1('marketplace.view', o.zone_id, o.channel))
    else false
  end
$$;
revoke all on function public.admin_marketplace_operator_file_v1(text, text) from public, anon;
grant execute on function public.admin_marketplace_operator_file_v1(text, text) to authenticated;

drop policy if exists marketplace_operator_file_read on storage.objects;
create policy marketplace_operator_file_read on storage.objects for select to authenticated
  using (bucket_id in ('marketplace-merchant-requirements','marketplace-weekly-receipts','marketplace-order-chat')
    and public.admin_marketplace_operator_file_v1(bucket_id, name));

update public.admin_operator_module_capabilities set runtime_ready = true, updated_at = now()
where module_key = 'marketplace';
