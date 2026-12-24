-- Panel · Conductores y Clientes: lista con todo lo que se decide de un vistazo y resumen de la ficha.
-- Solo lectura: no cambia ninguna regla. Lo que «impide trabajar» usa las mismas funciones que la app.

create or replace function public.admin_people_channel_v1(p_user uuid, p_binding text)
returns text language sql stable security definer set search_path to 'public' as $$
  select public.normalize_runtime_channel(coalesce(p_binding, case when exists (
    select 1 from public.audit_test_group_members m join public.audit_test_groups g on g.id = m.group_id
    where m.user_id = p_user and m.enabled and g.active) then 'preview' else 'production' end));
$$;
revoke all on function public.admin_people_channel_v1(uuid, text) from public, anon, authenticated;

create or replace function public.admin_drivers_board_v1(p_channel text, p_zone_id uuid, p_search text default null,
  p_tab text default 'todos', p_limit integer default 50, p_offset integer default 0)
returns jsonb language plpgsql stable security definer set search_path to 'public', 'auth' as $function$
declare
  v_channel text := public.normalize_runtime_channel(p_channel);
  v_zone uuid := public.admin_effective_zone_id(p_zone_id);
  v_tab text := lower(coalesce(nullif(trim(p_tab), ''), 'todos'));
  v_money boolean := public.is_admin();
  v_parcel boolean; v_market boolean; v_country text; v_currency text; v_result jsonb;
begin
  perform public.admin_operator_assert_module('drivers');
  perform public.admin_assert_environment(v_channel);
  if v_tab not in ('todos','conectados','por_aprobar','problema','activos','suspendidos','rechazados','modo_pasajero') then
    raise exception 'Filtro de conductores inválido';
  end if;
  v_parcel := public.work_permission_service_enabled(v_zone, 'parcel', v_channel);
  v_market := public.work_permission_service_enabled(v_zone, 'market', v_channel);
  select z.country_code, z.currency_code into v_country, v_currency from public.service_zones z where z.id = v_zone;

  with base as materialized (
    select d.id as user_id, u.full_name, au.email, u.phone, d.approval_status, d.online_status, u.account_status,
      coalesce(u.active_mode, 'passenger') as active_mode, d.rating, d.completed_trips, d.created_at, d.location_updated_at,
      v.vehicle_type, nullif(concat_ws(' ', nullif(trim(v.brand), ''), nullif(trim(v.model), '')), '') as vehicle, nullif(trim(v.color), '') as color,
      nullif(trim(v.plate), '') as plate, d.vehicle_summary
    from public.driver_profiles d
    join public.users u on u.id = d.id
    left join auth.users au on au.id = d.id
    left join public.account_runtime_bindings rb on rb.user_id = d.id
    left join lateral (select dv.* from public.driver_vehicles dv where dv.driver_id = d.id
      order by dv.is_active desc, dv.updated_at desc limit 1) v on true
    where d.zone_id = v_zone and public.admin_people_channel_v1(d.id, rb.environment) = v_channel
      and (public.admin_person_search_match_v1(lower(trim(coalesce(p_search, ''))), u.full_name, au.email, u.phone)
        or (length(trim(coalesce(p_search, ''))) >= 3 and position(regexp_replace(lower(p_search), '[^a-z0-9]', '', 'g')
          in regexp_replace(lower(coalesce(v.plate, '')), '[^a-z0-9]', '', 'g')) > 0
          and regexp_replace(lower(p_search), '[^a-z0-9]', '', 'g') <> ''))
  ), facts as materialized (
    select b.*,
      case when t.service is not null then t.service when e.busy then 'local'
        when b.online_status = 'online' then 'libre' when b.online_status = 'busy' then 'ocupado' else '' end as now_state,
      (select coalesce(jsonb_agg(k.key order by k.n), '[]'::jsonb) from (values ('ride', 1, true), ('parcel', 2, v_parcel), ('market', 3, v_market)) k(key, n, on_zone)
        left join public.driver_work_permissions w on w.driver_id = b.user_id and w.zone_id = v_zone and w.channel = v_channel and w.service_key = k.key
        where k.on_zone and coalesce(w.status, case when k.key = 'ride' then 'approved' end) = 'approved') as services,
      s.name as plan, s.expires_at as plan_expires_at,
      coalesce(w.balance, 0) as balance, debt.debt_total, debt.debt_limit,
      exists (select 1 from public.native_push_tokens n where n.user_id = b.user_id and n.channel = v_channel and n.active) as push_active,
      i.suspended_until, docs.total as docs_total, docs.pending as docs_pending, docs.rejected as docs_rejected
    from base b
    left join lateral (select case when r.service_mode = 'parcel' or r.merchant_courier then 'envio' else 'viaje' end as service
      from public.trips tr join public.ride_requests r on r.id = tr.ride_request_id
      where tr.driver_id = b.user_id and tr.status not in ('completed', 'cancelled') order by tr.created_at desc limit 1) t on true
    left join lateral (select exists (select 1 from public.delivery_requests dr where dr.courier_id = b.user_id
      and dr.status not in ('delivered', 'cancelled')) as busy) e on true
    left join lateral (select p.name, x.expires_at from public.driver_zone_subscriptions x join public.driver_subscription_plans p on p.id = x.plan_id
      where x.driver_id = b.user_id and x.zone_id = v_zone and x.status = 'active' and x.expires_at > now()
      order by x.expires_at desc limit 1) s on true
    left join public.wallet_country_accounts w on w.user_id = b.user_id and w.country_code = v_country and w.channel = v_channel
    left join lateral public.wallet_debt_limit_status_v1(b.user_id, v_zone, v_channel, 'driver') debt on true
    left join public.driver_integrity_state i on i.driver_id = b.user_id
    left join lateral (select count(*) as total, count(*) filter (where dd.status = 'pending') as pending,
        count(*) filter (where dd.status = 'rejected') as rejected
      from public.driver_documents dd where dd.driver_id = b.user_id) docs on true
  ), flagged as materialized (
    select f.*, array_remove(case when f.approval_status = 'pending' then array[
        case when f.docs_total = 0 then 'sin_documentos' when f.docs_rejected > 0 then 'documento_rechazado' else 'por_revisar' end]
      when f.approval_status <> 'approved' then array[]::text[]
      else array[
        case when f.account_status <> 'active' then 'cuenta' end,
        case when f.suspended_until > now() then 'sancion' end,
        case when public.driver_has_expired_required_document(f.user_id) then 'documento_vencido' end,
        case when exists (select 1 from public.document_review_cases c where c.driver_id = f.user_id and c.status in ('pending', 'rejected') and c.blocks_online)
          and public.doc_review_enforced_v1(f.user_id) or f.docs_pending + f.docs_rejected > 0 then 'documento' end,
        case when f.debt_total > f.debt_limit then 'deuda' end,
        case when not public.driver_subscription_allows_dispatch(f.user_id) then 'plan' end,
        case when f.services = '[]'::jsonb then 'sin_servicios' end,
        case when not f.push_active then 'sin_avisos' end] end, null) as issues
    from facts f
  ), marked as materialized (
    select g.*, array_remove(array['todos',
      case when g.approval_status = 'approved' and g.now_state <> '' then 'conectados' end,
      case when g.approval_status = 'pending' then 'por_aprobar' end,
      case when g.approval_status = 'approved' and g.active_mode = 'driver' and cardinality(g.issues) > 0 then 'problema' end,
      case when g.approval_status = 'approved' and g.active_mode = 'driver' then 'activos' end,
      case when g.approval_status = 'suspended' then 'suspendidos' end,
      case when g.approval_status = 'rejected' then 'rechazados' end,
      case when g.approval_status = 'approved' and g.active_mode <> 'driver' then 'modo_pasajero' end], null) as tabs
    from flagged g
  )
  select jsonb_build_object(
    'currency_code', v_currency, 'money', v_money,
    'services_active', (select jsonb_agg(k) from unnest(array_remove(array['ride', case when v_parcel then 'parcel' end, case when v_market then 'market' end], null)) k),
    'counts', (select jsonb_object_agg(q.tab, q.n) from (select x.tab, (select count(*) from marked m where x.tab = any(m.tabs)) as n
      from unnest(array['todos','conectados','por_aprobar','problema','activos','suspendidos','rechazados','modo_pasajero']) x(tab)) q),
    'rows', coalesce((select jsonb_agg(case when v_money then to_jsonb(p) else to_jsonb(p) - 'balance' - 'debt_total' - 'debt_limit' - 'plan' - 'plan_expires_at' end
        - 'tabs' - 'docs_total' order by p.ord)
      from (select m.*, row_number() over (order by case m.approval_status when 'pending' then 0 when 'approved' then 1 else 2 end,
          (m.now_state = ''), m.created_at desc) as ord
        from marked m where v_tab = any(m.tabs) order by ord
        limit greatest(1, least(coalesce(p_limit, 50), 500)) offset greatest(0, coalesce(p_offset, 0))) p), '[]'::jsonb))
  into v_result;
  return v_result;
end $function$;

-- Pedidos de una persona en los cuatro servicios. Solo para las funciones de este archivo.
create or replace function public.admin_person_services_v1(p_user uuid, p_role text, p_channel text)
returns table (id uuid, kind text, service text, state text, created_at timestamptz, completed_at timestamptz, origin text, destination text, total numeric, currency text)
language sql stable security definer set search_path to 'public' as $$
  select r.id, 'ride', case when r.service_mode = 'parcel' or r.merchant_courier then 'envio' else 'viaje' end,
    case t.status when 'completed' then 'fin' when 'cancelled' then 'canc' else 'curso' end,
    t.created_at, t.completed_at, r.pickup_address, r.destination_address, coalesce(t.final_fare, r.proposed_fare), r.currency
  from public.trips t join public.ride_requests r on r.id = t.ride_request_id
  where t.channel = p_channel and case when p_role = 'driver' then t.driver_id = p_user else t.passenger_id = p_user and not coalesce(r.merchant_courier, false) end
    and coalesce(t.cancellation_reason, '') not like 'Liberado por soporte%'
  union all
  select o.id, 'order', case when m.category_key = 'markets' then 'super' else 'rest' end,
    case o.status when 'delivered' then 'fin' when 'cancelled' then 'canc' else 'curso' end,
    o.created_at, o.completed_at, m.name, o.dropoff_address, case when p_role = 'driver' then o.driver_payout + o.tip_amount else o.total_amount end, o.currency_code
  from public.marketplace_orders o join public.marketplace_merchants m on m.id = o.merchant_id
  left join public.delivery_requests d on d.id = o.delivery_request_id
  where o.channel = p_channel and case when p_role = 'driver' then coalesce(d.courier_id, o.assigned_driver_id) = p_user else o.customer_id = p_user end
  union all
  select d.id, 'delivery', 'envio', case d.status when 'delivered' then 'fin' when 'cancelled' then 'canc' else 'curso' end,
    d.created_at, d.completed_at, d.pickup_address, d.dropoff_address, coalesce(d.customer_charge_amount, d.proposed_fare), d.currency
  from public.delivery_requests d
  where d.marketplace_order_id is null and d.channel = p_channel and case when p_role = 'driver' then d.courier_id = p_user else d.customer_id = p_user end;
$$;
revoke all on function public.admin_person_services_v1(uuid, text, text) from public, anon, authenticated;

create or replace function public.admin_driver_summary_v1(p_driver_id uuid, p_channel text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_channel text := public.admin_assert_target_environment(p_driver_id, p_channel);
  v_money boolean := public.is_admin(); v_zone uuid; v_country text; v_currency text; v_row jsonb; v_name text;
begin
  if public.admin_zone_role_now() = 'operator' then
    perform public.admin_operator_assert_record('drivers', 'driver', p_driver_id);
  elsif not v_money then
    raise exception 'No autorizado';
  end if;
  select d.zone_id, z.country_code, z.currency_code, u.full_name into v_zone, v_country, v_currency, v_name
    from public.driver_profiles d join public.users u on u.id = d.id left join public.service_zones z on z.id = d.zone_id where d.id = p_driver_id;
  if v_name is null and not found then raise exception 'Conductor no encontrado'; end if;
  if v_zone is not null then
    select r into v_row from jsonb_array_elements(public.admin_drivers_board_v1(v_channel, v_zone, v_name, 'todos', 500, 0)->'rows') r
      where r->>'user_id' = p_driver_id::text;
  end if;
  return jsonb_build_object(
    'row', coalesce(v_row, '{}'::jsonb),
    'services_active', (select coalesce(jsonb_agg(k.key order by k.n), '[]'::jsonb) from (values ('ride', 1), ('parcel', 2), ('market', 3)) k(key, n)
      where v_zone is not null and public.work_permission_service_enabled(v_zone, k.key, v_channel)),
    'currency_code', v_currency, 'money', v_money,
    'level', public.driver_level_compute(p_driver_id, v_channel),
    'position', (select jsonb_build_object('latitude', d.latitude, 'longitude', d.longitude, 'updated_at', d.location_updated_at)
      from public.driver_profiles d where d.id = p_driver_id and d.online_status <> 'offline'),
    'done', (select count(*) from public.admin_person_services_v1(p_driver_id, 'driver', v_channel) s where s.state = 'fin'),
    'cancelled', (select count(*) from public.admin_person_services_v1(p_driver_id, 'driver', v_channel) s where s.state = 'canc'),
    'services', coalesce((select jsonb_agg(to_jsonb(q) order by q.created_at desc) from (
      select s.* from public.admin_person_services_v1(p_driver_id, 'driver', v_channel) s order by s.created_at desc limit 30) q), '[]'::jsonb),
    'earned', case when v_money and v_zone is not null then (select jsonb_build_object(
        'day', coalesce(sum(s.total) filter (where s.completed_at >= public.zone_period_start_v1(v_zone, 'day')), 0),
        'week', coalesce(sum(s.total) filter (where s.completed_at >= public.zone_period_start_v1(v_zone, 'day') - interval '6 days'), 0),
        'month', coalesce(sum(s.total) filter (where s.completed_at >= public.zone_period_start_v1(v_zone, 'month')), 0))
      from public.admin_person_services_v1(p_driver_id, 'driver', v_channel) s where s.state = 'fin') end,
    'movements', case when v_money then coalesce((select jsonb_agg(to_jsonb(q) order by q.created_at desc) from (
      select t.id, t.type, t.amount, t.status, t.reference, t.created_at from public.wallet_transactions t
      where t.user_id = p_driver_id and t.country_code = v_country and t.channel = v_channel order by t.created_at desc limit 10) q), '[]'::jsonb) end,
    'log', coalesce((select jsonb_agg(to_jsonb(q) order by q.created_at desc) from (
      select l.created_at, l.action, coalesce(nullif(trim(a.full_name), ''), 'Sistema') as actor,
        jsonb_strip_nulls(jsonb_build_object('status', coalesce(l.details->>'to_status', l.details->>'status', l.details->>'approval_status'),
          'slot', l.details->>'slot', 'document_type', l.details->>'document_type', 'kind', l.details->>'kind', 'service', l.details->>'service_key',
          'new_name', l.details->>'new_name', 'reason', l.details->>'reason')) as details
      from public.admin_audit_log l left join public.users a on a.id = l.admin_user_id
      where l.action <> 'admin_scope_confirmed' and (l.entity_id::text = p_driver_id::text or l.details->>'driver_id' = p_driver_id::text
        or l.entity_id::text in (select dd.id::text from public.driver_documents dd where dd.driver_id = p_driver_id))
      order by l.created_at desc limit 40) q), '[]'::jsonb));
end $function$;

create or replace function public.admin_customers_board_v1(p_channel text, p_zone_id uuid, p_search text default null,
  p_tab text default 'todos', p_limit integer default 50, p_offset integer default 0)
returns jsonb language plpgsql stable security definer set search_path to 'public', 'auth' as $function$
declare
  v_channel text := public.normalize_runtime_channel(p_channel);
  v_zone uuid := public.admin_effective_zone_id(p_zone_id);
  v_tab text := lower(coalesce(nullif(trim(p_tab), ''), 'todos'));
  v_search text := lower(trim(coalesce(p_search, '')));
  v_money boolean := public.is_admin(); v_country text; v_currency text; v_result jsonb;
begin
  perform public.admin_operator_assert_module('users');
  perform public.admin_assert_environment(v_channel);
  if v_tab not in ('todos','frecuentes','nuevos','sin_pedir','sin_avisos','con_deuda','por_activar','suspendidos','bloqueados') then
    raise exception 'Filtro de clientes inválido';
  end if;
  select z.country_code, z.currency_code into v_country, v_currency from public.service_zones z where z.id = v_zone;
  with pedidos as materialized (
    select q.uid, count(*) filter (where q.ok) as done, max(q.at) as last_at from (
      select t.passenger_id as uid, t.status = 'completed' as ok, t.created_at as at from public.trips t join public.ride_requests r on r.id = t.ride_request_id
        where t.channel = v_channel and not coalesce(r.merchant_courier, false)
      union all select o.customer_id, o.status = 'delivered', o.created_at from public.marketplace_orders o where o.channel = v_channel
      union all select d.customer_id, d.status = 'delivered', d.created_at from public.delivery_requests d where d.channel = v_channel and d.marketplace_order_id is null) q
    group by q.uid
  ), notas as materialized (
    select r.to_user_id as uid, round(avg(r.score)::numeric, 2) as rating, count(*) as n from public.ratings r
    where r.rated_role = 'passenger' and (r.trip_id is null or not public.is_merchant_courier_trip(r.trip_id)) group by r.to_user_id
  ), base as materialized (
    select u.id as user_id, u.full_name, au.email, u.phone, u.account_status, u.created_at, coalesce(w.balance, 0) as balance,
      n.rating, coalesce(n.n, 0) as rating_count, coalesce(p.done, 0) as orders, p.last_at as last_order_at,
      exists (select 1 from public.native_push_tokens t where t.user_id = u.id and t.channel = v_channel and t.active) as push_active,
      (d.id is not null) as is_driver
    from public.users u
    left join auth.users au on au.id = u.id
    left join public.driver_profiles d on d.id = u.id
    left join public.account_runtime_bindings rb on rb.user_id = u.id
    left join public.wallet_country_accounts w on w.user_id = u.id and w.country_code = v_country and w.channel = v_channel
    left join pedidos p on p.uid = u.id left join notas n on n.uid = u.id
    where coalesce(u.last_zone_id, d.zone_id) = v_zone
      and (v_search <> '' or coalesce(u.active_mode, 'passenger') = 'passenger' or d.id is null)
      and public.admin_people_channel_v1(u.id, rb.environment) = v_channel
      and public.admin_person_search_match_v1(v_search, u.full_name, au.email, u.phone)
  ), marked as materialized (
    select b.*, array_remove(array['todos', case when b.orders >= 10 then 'frecuentes' end,
      case when b.created_at >= now() - interval '30 days' then 'nuevos' end, case when b.last_order_at is null then 'sin_pedir' end,
      case when not b.push_active then 'sin_avisos' end, case when v_money and b.balance < 0 then 'con_deuda' end,
      case when b.account_status = 'pending' then 'por_activar' end, case when b.account_status = 'suspended' then 'suspendidos' end,
      case when b.account_status = 'blocked' then 'bloqueados' end], null) as tabs from base b
  )
  select jsonb_build_object('currency_code', v_currency, 'money', v_money,
    'counts', (select jsonb_object_agg(q.tab, q.n) from (select x.tab, (select count(*) from marked m where x.tab = any(m.tabs)) as n
      from unnest(array['todos','frecuentes','nuevos','sin_pedir','sin_avisos','con_deuda','por_activar','suspendidos','bloqueados']) x(tab)) q),
    'rows', coalesce((select jsonb_agg(case when v_money then to_jsonb(p) else to_jsonb(p) - 'balance' end - 'tabs' order by p.ord)
      from (select m.*, row_number() over (order by m.created_at desc, m.full_name) as ord from marked m where v_tab = any(m.tabs) order by ord
        limit greatest(1, least(coalesce(p_limit, 50), 500)) offset greatest(0, coalesce(p_offset, 0))) p), '[]'::jsonb))
  into v_result;
  return v_result;
end $function$;

create or replace function public.admin_customer_summary_v1(p_user_id uuid, p_channel text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_channel text := public.admin_assert_target_environment(p_user_id, p_channel);
  v_money boolean := public.is_admin(); v_zone uuid; v_country text; v_currency text;
begin
  if public.admin_zone_role_now() = 'operator' then
    perform public.admin_operator_assert_record('users', 'user', p_user_id);
  elsif not v_money then
    raise exception 'No autorizado';
  end if;
  select z.id, z.country_code, z.currency_code into v_zone, v_country, v_currency
    from public.users u left join public.driver_profiles d on d.id = u.id
    left join public.service_zones z on z.id = coalesce(u.last_zone_id, d.zone_id) where u.id = p_user_id;
  if not found then raise exception 'Usuario no encontrado'; end if;
  return jsonb_build_object('currency_code', v_currency, 'money', v_money,
    'by_service', coalesce((select jsonb_object_agg(q.service, q.n) from (select s.service, count(*) as n
      from public.admin_person_services_v1(p_user_id, 'customer', v_channel) s where s.state = 'fin' group by s.service) q), '{}'::jsonb),
    'last_at', (select max(s.created_at) from public.admin_person_services_v1(p_user_id, 'customer', v_channel) s),
    'services', coalesce((select jsonb_agg(to_jsonb(q) order by q.created_at desc) from (
      select s.* from public.admin_person_services_v1(p_user_id, 'customer', v_channel) s order by s.created_at desc limit 30) q), '[]'::jsonb),
    'push_active', exists (select 1 from public.native_push_tokens t where t.user_id = p_user_id and t.channel = v_channel and t.active),
    'balance', case when v_money then coalesce((select w.balance from public.wallet_country_accounts w
      where w.user_id = p_user_id and w.country_code = v_country and w.channel = v_channel), 0) end,
    'spent_month', case when v_money and v_zone is not null then coalesce((select sum(s.total) from public.admin_person_services_v1(p_user_id, 'customer', v_channel) s
      where s.state = 'fin' and s.completed_at >= public.zone_period_start_v1(v_zone, 'month')), 0) end,
    'coupons_used', (select count(*) from public.benefit_user_coupons c where c.user_id = p_user_id and c.channel = v_channel and c.redeemed_trip_id is not null)
      + (select count(*) from public.marketplace_orders o where o.customer_id = p_user_id and o.channel = v_channel and o.status = 'delivered' and o.coupon_id is not null),
    'movements', case when v_money then coalesce((select jsonb_agg(to_jsonb(q) order by q.created_at desc) from (
      select t.id, t.type, t.amount, t.status, t.reference, t.created_at from public.wallet_transactions t
      where t.user_id = p_user_id and t.country_code = v_country and t.channel = v_channel order by t.created_at desc limit 10) q), '[]'::jsonb) end);
end $function$;

revoke all on function public.admin_drivers_board_v1(text, uuid, text, text, integer, integer) from public, anon;
revoke all on function public.admin_driver_summary_v1(uuid, text) from public, anon;
revoke all on function public.admin_customers_board_v1(text, uuid, text, text, integer, integer) from public, anon;
revoke all on function public.admin_customer_summary_v1(uuid, text) from public, anon;
grant execute on function public.admin_drivers_board_v1(text, uuid, text, text, integer, integer) to authenticated;
grant execute on function public.admin_driver_summary_v1(uuid, text) to authenticated;
grant execute on function public.admin_customers_board_v1(text, uuid, text, text, integer, integer) to authenticated;
grant execute on function public.admin_customer_summary_v1(uuid, text) to authenticated;
