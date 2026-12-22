-- Rubro del local (restaurants o markets) de cada entrega que el conductor ya
-- puede ver, para decir «Solicitud de supermercado» o «Solicitud de restaurante».
-- Los permisos son los de driver_delivery_merchants_v1: aquí no se amplían.
create or replace function public.driver_delivery_merchant_categories_v1(
  p_delivery_ids uuid[]
) returns jsonb
language sql stable security definer set search_path=public
as $$
  select coalesce(jsonb_object_agg(x.delivery_id, m.category_key), '{}'::jsonb)
  from public.driver_delivery_merchants_v1(p_delivery_ids) x
  join public.delivery_requests d on d.id = x.delivery_id
  join public.marketplace_orders o on o.id = d.marketplace_order_id
  join public.marketplace_merchants m on m.id = o.merchant_id;
$$;

revoke all on function public.driver_delivery_merchant_categories_v1(uuid[]) from public, anon;
grant execute on function public.driver_delivery_merchant_categories_v1(uuid[]) to authenticated;
