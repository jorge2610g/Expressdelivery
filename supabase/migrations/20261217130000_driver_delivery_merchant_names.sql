-- La oferta de un pedido de restaurante decía «Restaurante» y no el nombre del local.
-- Devuelve nombre e imagen del local para las ofertas que el conductor puede ver
-- (en búsqueda, mismo alcance operativo) y para sus propios pedidos.
create or replace function public.driver_delivery_merchants_v1(p_delivery_ids uuid[])
returns table(delivery_id uuid, merchant_name text, merchant_image_url text)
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
  select d.id, m.name::text, nullif(btrim(coalesce(m.image_url, '')), '')::text
  from public.delivery_requests d
  join public.marketplace_orders o on o.id = d.marketplace_order_id
  join public.marketplace_merchants m on m.id = o.merchant_id
  where d.id = any(coalesce(p_delivery_ids, '{}'::uuid[]))
    and (
      d.courier_id = v_uid
      or (d.status = 'searching' and d.courier_id is null
          and public.same_operational_scope(d.customer_id, v_uid))
    );
end;
$$;
revoke all on function public.driver_delivery_merchants_v1(uuid[]) from public, anon;
grant execute on function public.driver_delivery_merchants_v1(uuid[]) to authenticated;
