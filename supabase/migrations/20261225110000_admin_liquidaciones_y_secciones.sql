-- Panel: liquidaciones completas y secciones de portada que se puedan guardar.
--
-- 1. «Secciones del inicio» no se podía guardar: la lista no traía la configuración ni las
--    fechas y la función de donde el panel intentaba completarlas no tiene permiso. Ahora
--    la propia lista las trae.
-- 2. Liquidaciones: además de los cortes cerrados devuelve la semana en curso, lo que
--    Express debe a cada local (cobros por el QR de Express) y los pedidos de cada corte.
--    Solo lectura: los pagos se siguen confirmando con las funciones de siempre.

create or replace function public.admin_marketplace_list_home_sections()
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  return coalesce((
    select jsonb_agg(to_jsonb(s) order by s.sort_order, s.created_at)
    from (
      select h.id,h.zone_id,h.country_code,h.section_key,h.title,h.subtitle,
             h.section_type,h.source_rule,h.sort_order,h.active,
             h.preview_visible,h.production_visible,h.merchant_category_key,
             h.config,h.starts_at,h.ends_at,
             z.name as zone_name,h.created_at
      from public.marketplace_home_sections h
      left join public.service_zones z on z.id=h.zone_id
    ) s
  ), '[]'::jsonb);
end;
$function$;

create or replace function public.admin_marketplace_settlements_v1(
  p_zone_id uuid, p_channel text)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare
  v_access jsonb := public.admin_access_context();
begin
  if auth.uid() is null or not public.is_admin()
     or not public.admin_environment_allowed(p_channel)
     or (v_access->>'zone_id' is not null
         and (v_access->>'zone_id')::uuid is distinct from p_zone_id) then
    raise exception 'No autorizado';
  end if;

  return jsonb_build_object(
    'currency', (select z.currency_code from public.service_zones z where z.id = p_zone_id),
    'can_review', v_access->>'role' = 'super_admin',
    'cuts', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', c.id, 'merchant_id', c.merchant_id, 'merchant_name', m.name,
        'week_start', c.week_start, 'week_end', c.week_end - 1,
        'status', c.status, 'amount', c.amount, 'currency_code', c.currency_code,
        'payment_method', c.payment_method, 'reference', c.reference,
        'receipt_path', c.receipt_path,
        'reported_at', c.reported_at, 'reviewed_at', c.reviewed_at,
        'service_fee', d.service_fee,
        'commission', d.commission,
        'delivery_spread', c.amount - d.service_fee - d.commission,
        'orders', d.orders
      ) order by c.week_start desc, m.name), '[]'::jsonb)
      from public.marketplace_weekly_cuts c
      join public.marketplace_merchants m on m.id = c.merchant_id
      cross join lateral (
        select
          coalesce(sum(o.customer_service_fee), 0) as service_fee,
          coalesce(sum(o.express_commission_amount), 0) as commission,
          coalesce(jsonb_agg(jsonb_build_object(
            'id', o.id, 'at', o.completed_at, 'total', o.total_amount,
            'payment_method', o.payment_method, 'due', ci.express_due
          ) order by o.completed_at desc), '[]'::jsonb) as orders
        from public.marketplace_weekly_cut_items ci
        join public.marketplace_orders o on o.id = ci.order_id
        where ci.cut_id = c.id
      ) d
      where c.zone_id = p_zone_id and c.channel = p_channel
    ),
    -- Entregas que todavía no entraron en un corte: se cierran el lunes.
    'open_week', (
      select coalesce(jsonb_agg(to_jsonb(x) order by x.amount desc), '[]'::jsonb)
      from (
        select o.merchant_id, m.name as merchant_name,
               sum(f.merchant_owes_express) as amount, count(*) as orders
        from public.marketplace_orders o
        join public.marketplace_order_financials f on f.order_id = o.id
        join public.marketplace_merchants m on m.id = o.merchant_id
        where o.zone_id = p_zone_id and o.channel = p_channel
          and o.status = 'delivered' and f.merchant_owes_express > 0
          and (o.collector = 'merchant'
               or (o.collector = 'driver' and o.express_commission_percent is not null))
          and not exists (select 1 from public.marketplace_weekly_cut_items ci
                          where ci.order_id = o.id)
        group by o.merchant_id, m.name
      ) x
    ),
    -- Cobros que recibió Express y que falta entregar al local.
    'payable', (
      select coalesce(jsonb_agg(to_jsonb(x) order by x.amount desc), '[]'::jsonb)
      from (
        select o.merchant_id, m.name as merchant_name,
               sum(f.express_owes_merchant) as amount,
               jsonb_agg(jsonb_build_object(
                 'id', o.id, 'at', o.completed_at, 'total', o.total_amount,
                 'payment_method', o.payment_method, 'due', f.express_owes_merchant
               ) order by o.completed_at desc) as orders,
               (select coalesce(jsonb_agg(jsonb_build_object(
                  'bank_name', b.bank_name, 'account_type', b.account_type,
                  'account_number', b.account_number, 'holder_name', b.holder_name,
                  'holder_tax_id', b.holder_tax_id, 'email', b.email
                ) order by b.sort_order), '[]'::jsonb)
                from public.marketplace_merchant_bank_accounts b
                where b.merchant_id = o.merchant_id and b.active) as bank_accounts
        from public.marketplace_orders o
        join public.marketplace_order_financials f on f.order_id = o.id
        join public.marketplace_merchants m on m.id = o.merchant_id
        where o.zone_id = p_zone_id and o.channel = p_channel
          and o.status = 'delivered' and f.express_owes_merchant > 0
        group by o.merchant_id, m.name
      ) x
    )
  );
end;
$function$;

revoke all on function public.admin_marketplace_settlements_v1(uuid, text) from public, anon;
grant execute on function public.admin_marketplace_settlements_v1(uuid, text) to authenticated, service_role;
