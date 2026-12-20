-- Market · tiempo real para el local (2026-12-20).
-- La política anterior leía marketplace_merchant_users, tabla sin permiso para
-- `authenticated`, así que Realtime nunca entregaba eventos al local.

-- a) Pertenencia al local, evaluada con permisos del dueño de la función.
create or replace function public.marketplace_is_merchant_member(p_merchant_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.marketplace_merchant_users mu
    where mu.merchant_id = p_merchant_id
      and mu.user_id = auth.uid()
      and mu.active
  );
$$;

revoke all on function public.marketplace_is_merchant_member(uuid) from public, anon;
grant execute on function public.marketplace_is_merchant_member(uuid) to authenticated;

-- b) Política de lectura recreada con la función.
drop policy if exists marketplace_order_live_read on public.marketplace_order_live;
create policy marketplace_order_live_read on public.marketplace_order_live
  for select to authenticated
  using (
    customer_id = (select auth.uid())
    or public.marketplace_is_merchant_member(merchant_id)
  );

-- c) Los cambios del repartidor (solo delivery_requests) también avisan al pedido.
create or replace function public.marketplace_order_live_from_delivery()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.marketplace_order_id is not null then
    begin
      perform public.marketplace_order_live_touch(new.marketplace_order_id);
    exception when others then
      null; -- el aviso en vivo nunca debe romper la operación del repartidor
    end;
  end if;
  return new;
end;
$$;

revoke all on function public.marketplace_order_live_from_delivery() from public, anon, authenticated;

drop trigger if exists zz_marketplace_order_live on public.delivery_requests;
create trigger zz_marketplace_order_live
after insert or update of status, courier_id on public.delivery_requests
for each row execute function public.marketplace_order_live_from_delivery();
