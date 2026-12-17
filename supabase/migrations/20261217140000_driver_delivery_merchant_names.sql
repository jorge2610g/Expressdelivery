-- Pedidos de restaurante en la app del conductor: nombre/foto/teléfono del local, estado del
-- pedido, productos y montos para la oferta y el flujo de entrega. Solo para las ofertas que el
-- conductor puede ver (en búsqueda, mismo alcance operativo) y para sus propios pedidos.
create or replace function public.driver_delivery_merchants_v1(p_delivery_ids uuid[])
returns table(
  delivery_id uuid,
  merchant_name text,
  merchant_image_url text,
  merchant_phone text,
  order_status text,
  items jsonb,
  driver_payout numeric,
  driver_tip numeric,
  products_amount numeric
)
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;
  if not exists (
    select 1 from public.driver_profiles dp
    where dp.id = v_uid and dp.approval_status = 'approved'
  ) then
    return;
  end if;
  return query
  select d.id,
         m.name::text,
         nullif(btrim(coalesce(m.image_url, '')), '')::text,
         (select nullif(btrim(coalesce(u.phone, '')), '')::text
            from public.marketplace_merchant_users mu
            join public.users u on u.id = mu.user_id
           where mu.merchant_id = o.merchant_id and mu.active
           order by mu.created_at limit 1),
         o.status::text,
         coalesce((select jsonb_agg(jsonb_build_object('name', i.product_name, 'quantity', i.quantity))
                     from public.marketplace_order_items i where i.order_id = o.id), '[]'::jsonb),
         coalesce(f.driver_payout, o.driver_payout, 0)::numeric,
         coalesce(f.driver_tip, o.tip_amount, 0)::numeric,
         coalesce(f.merchant_products_amount, o.merchant_products_amount, 0)::numeric
  from public.delivery_requests d
  join public.marketplace_orders o on o.id = d.marketplace_order_id
  join public.marketplace_merchants m on m.id = o.merchant_id
  left join public.marketplace_order_financials f on f.order_id = o.id
  where d.id = any(coalesce(p_delivery_ids, '{}'::uuid[]))
    and cardinality(coalesce(p_delivery_ids, '{}'::uuid[])) <= 60
    and (
      d.courier_id = v_uid
      or (d.status = 'searching' and d.courier_id is null
          and public.same_operational_scope(d.customer_id, v_uid))
    );
end;
$$;
revoke all on function public.driver_delivery_merchants_v1(uuid[]) from public, anon;
grant execute on function public.driver_delivery_merchants_v1(uuid[]) to authenticated;
