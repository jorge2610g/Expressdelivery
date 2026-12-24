-- Panel: conteo de Demanda, detalle de Reportes y permisos «Nada, Ver o Todo» de los operadores.
-- Autorizado por el propietario el 2026-12-24. Demanda y Reportes solo leen.

-- 1. Demanda: cuántas veces subió o bajó el precio en la ciudad.
create or replace function public.admin_demand_summary_v1(p_channel text, p_zone_id uuid, p_days integer default 30)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare v_channel text; v_zone uuid; v_days integer := greatest(1, least(coalesce(p_days, 30), 90));
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  v_channel := public.admin_assert_environment(p_channel);
  v_zone := public.admin_effective_zone_id(p_zone_id);
  return (select jsonb_build_object('days', v_days, 'total', count(*),
      'normal', count(*) filter (where m = 1), 'raised', count(*) filter (where m > 1), 'lowered', count(*) filter (where m < 1))
    from (select coalesce(r.demand_multiplier, 1) as m from public.ride_requests r
      where r.channel = v_channel and r.zone_id = v_zone and r.created_at >= now() - make_interval(days => v_days)) q);
end $function$;

-- 2. Reportes: pedidos por día y por servicio, y por qué no se concretan. Días con la hora de la ciudad.
create or replace function public.admin_report_detail_v1(p_channel text, p_zone_id uuid, p_from timestamptz, p_to timestamptz)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare v_channel text; v_zone uuid; v_tz text; v_currency text; v_from timestamptz; v_to timestamptz := coalesce(p_to, now());
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  v_channel := public.admin_assert_environment(p_channel);
  v_zone := public.admin_effective_zone_id(p_zone_id);
  v_from := coalesce(p_from, v_to - interval '30 days');
  if v_to <= v_from or v_to - v_from > interval '400 days' then raise exception 'Rango de fechas inválido'; end if;
  select coalesce(z.timezone, 'America/La_Paz'), upper(z.currency_code) into v_tz, v_currency from public.service_zones z where z.id = v_zone;
  if not found then raise exception 'Zona no encontrada'; end if;
  return (
    with rides as (
      select r.created_at, case when r.service_mode = 'parcel' or r.merchant_courier then 'envio' else 'viaje' end as service,
        case when t.status = 'completed' then 'fin' when t.status = 'cancelled' or (t.id is null and r.status = 'cancelled') then 'canc'
             when t.id is null and r.status in ('searching', 'offers_received') and r.expires_at < now()
               and coalesce(r.scheduled_for, r.created_at) < now() then 'canc' else 'abierto' end as state,
        coalesce(t.final_fare, r.proposed_fare) as total, t.id as trip_id, t.driver_id, r.passenger_id,
        coalesce(t.cancellation_reason, r.cancellation_reason) as reason
      from public.ride_requests r left join public.trips t on t.ride_request_id = r.id
      where r.channel = v_channel and r.zone_id = v_zone and r.created_at >= v_from and r.created_at < v_to
        and coalesce(t.cancellation_reason, '') not like 'Liberado por soporte%'
    ), x as (
      select r.created_at, r.service, r.state, r.total, case when r.state <> 'canc' then null
        when r.reason like 'Cancelado por soporte%' then 'administracion'
        when r.trip_id is null then case when r.reason is null or r.reason in ('Tiempo de búsqueda vencido', 'Sin respuesta al vencer la búsqueda') then 'sin_conductor' else 'cliente' end
        when h.changed_by = r.driver_id then 'conductor' when h.changed_by = r.passenger_id then 'cliente' else 'otro' end as why
      from rides r left join lateral (select s.changed_by from public.trip_status_history s
        where s.trip_id = r.trip_id and s.status::text = 'cancelled' order by s.created_at desc limit 1) h on true
      union all
      select o.created_at, case when m.category_key = 'markets' then 'super' else 'rest' end,
        case o.status when 'delivered' then 'fin' when 'cancelled' then 'canc' else 'abierto' end, o.total_amount,
        case when o.status <> 'cancelled' then null when o.cancelled_by in ('merchant', 'restaurant') then 'local'
          when o.cancelled_by = 'admin' then 'administracion' when o.cancelled_by in ('customer', 'passenger') then 'cliente' else 'otro' end
      from public.marketplace_orders o join public.marketplace_merchants m on m.id = o.merchant_id
      where o.channel = v_channel and o.zone_id = v_zone and o.created_at >= v_from and o.created_at < v_to
      union all
      select d.created_at, 'envio', case d.status when 'delivered' then 'fin' when 'cancelled' then 'canc' else 'abierto' end,
        coalesce(d.customer_charge_amount, d.proposed_fare), case when d.status = 'cancelled' then case when d.courier_id is null then 'sin_conductor' else 'otro' end end
      from public.delivery_requests d
      where d.marketplace_order_id is null and d.channel = v_channel and d.created_at >= v_from and d.created_at < v_to
        and public.service_zone_id_for_point(d.pickup_latitude::numeric, d.pickup_longitude::numeric) = v_zone
    )
    select jsonb_build_object('currency', v_currency, 'total', (select count(*) from x), 'completed', (select count(*) from x where state = 'fin'),
      'cancelled', (select count(*) from x where state = 'canc'), 'amount', (select coalesce(sum(total), 0) from x where state = 'fin'),
      'new_customers', (select count(*) from public.users u where u.last_zone_id = v_zone and u.created_at >= v_from and u.created_at < v_to
        and public.comm_user_in_channel(u.id, v_channel) and not exists (select 1 from public.driver_profiles p where p.id = u.id)),
      'by_day', (select coalesce(jsonb_agg(jsonb_build_object('day', g.day::date, 'total', coalesce(c.n, 0), 'completed', coalesce(c.f, 0)) order by g.day), '[]')
        from generate_series((v_from at time zone v_tz)::date, ((v_to - interval '1 microsecond') at time zone v_tz)::date, interval '1 day') g(day)
        left join (select (created_at at time zone v_tz)::date as day, count(*) n, count(*) filter (where state = 'fin') f from x group by 1) c on c.day = g.day::date),
      'by_service', (select coalesce(jsonb_agg(jsonb_build_object('service', service, 'total', n, 'completed', f) order by n desc), '[]')
        from (select service, count(*) n, count(*) filter (where state = 'fin') f from x group by 1) s),
      'why', (select coalesce(jsonb_agg(jsonb_build_object('reason', why, 'total', n) order by n desc), '[]')
        from (select why, count(*) n from x where why is not null group by 1) w)));
end $function$;

revoke all on function public.admin_demand_summary_v1(text, uuid, integer) from public, anon;
revoke all on function public.admin_report_detail_v1(text, uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.admin_demand_summary_v1(text, uuid, integer) to authenticated;
grant execute on function public.admin_report_detail_v1(text, uuid, timestamptz, timestamptz) to authenticated;

-- 3. Permisos: «Ver» no puede cambiar nada. Estas acciones solo pedían tener el módulo.
insert into public.admin_permission_catalog (key, module_key, group_label, label, sort_order, sensitive) values
  ('payments.withdrawals', 'payments', 'Pagos / Billetera', 'Pagar o rechazar retiros', 104, true),
  ('notifications.support', 'notifications', 'Notificaciones / Avisos', 'Responder y cerrar conversaciones de soporte', 152, false)
on conflict (key) do nothing;

do $do$
declare r record; v_def text;
begin
  for r in select * from (values
    ('admin_resolve_wallet_withdrawal_v1', $q$v_country := s->>'country_code';$q$, $q$ perform public.admin_require_permission('payments.withdrawals', v_zone);$q$),
    ('admin_notification_schedule_save_v1', $q$v_zone := public.notification_schedule_assert_access(p_channel, p_zone_id);$q$, $q$ perform public.admin_require_permission('notifications.send', v_zone);$q$),
    ('admin_notification_schedule_delete_v1', $q$v_zone := public.notification_schedule_assert_access(p_channel, p_zone_id);$q$, $q$ perform public.admin_require_permission('notifications.send', v_zone);$q$),
    ('admin_notification_schedule_set_active_v1', $q$v_zone := public.notification_schedule_assert_access(p_channel, p_zone_id);$q$, $q$ perform public.admin_require_permission('notifications.send', v_zone);$q$),
    ('admin_support_ticket_reply_v1', $q$perform public.admin_comm_scope(p_channel, null, false);$q$, $q$ perform public.admin_require_permission('notifications.support');$q$),
    ('admin_support_ticket_close_v1', $q$perform public.admin_comm_scope(p_channel, null, false);$q$, $q$ perform public.admin_require_permission('notifications.support');$q$),
    ('admin_support_ticket_reopen_v1', $q$perform public.admin_comm_scope(p_channel, null, false);$q$, $q$ perform public.admin_require_permission('notifications.support');$q$),
    ('admin_landing_banner_delete_v1', $q$v_ctx:=public.admin_access_context();$q$, $q$ perform public.admin_require_permission('marketplace.edit', p_zone_id);$q$),
    ('admin_landing_banner_save_v2', $q$v_ctx:=public.admin_access_context();$q$, $q$ perform public.admin_require_permission('marketplace.edit', p_zone_id);$q$),
    ('admin_landing_banner_save_v3', $q$v_ctx:=public.admin_access_context();$q$, $q$ perform public.admin_require_permission('marketplace.edit', p_zone_id);$q$)
  ) v(fn, ancla, extra)
  loop
    select pg_get_functiondef(p.oid) into strict v_def from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = r.fn;
    if (length(v_def) - length(replace(v_def, r.ancla, ''))) / length(r.ancla) <> 1 then raise exception 'No se reconoce %', r.fn; end if;
    execute replace(v_def, r.ancla, r.ancla || r.extra);
  end loop;

  -- El historial de acciones es de todas las ciudades: solo el administrador central.
  select pg_get_functiondef(p.oid) into strict v_def from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'admin_audit_list_v2';
  if v_def not like E'%\nbegin\n  return (%' then raise exception 'No se reconoce admin_audit_list_v2'; end if;
  execute replace(v_def, E'\nbegin\n  return (', E'\nbegin\n  if not public.is_admin() then raise exception ''No autorizado''; end if;\n  return (');

  -- «Clientes» también puede quedar en Nada; antes se añadía siempre.
  select pg_get_functiondef(p.oid) into strict v_def from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = 'admin_set_operator_permissions_v1';
  if v_def not like $q$%|| array['users']) m;%$q$ or v_def not like '%select array_agg(distinct m order by m) into v_modules%'
     or v_def not like '%set allowed_permissions = v_perms, allowed_modules%' then raise exception 'No se reconoce admin_set_operator_permissions_v1'; end if;
  v_def := replace(v_def, $q$
    || array['users']) m;$q$, ') m;');
  v_def := replace(v_def, 'select array_agg(distinct m order by m) into v_modules', 'select coalesce(array_agg(distinct m order by m), array[]::text[]) into v_modules');
  v_def := replace(v_def, 'update public.admin_users set allowed_permissions = v_perms,', 'v_perms := coalesce(v_perms, array[]::text[]);
  update public.admin_users set allowed_permissions = v_perms,');
  if v_def like $q$%array['users']%$q$ then raise exception 'Quedó el módulo users forzado'; end if;
  execute v_def;
end $do$;
