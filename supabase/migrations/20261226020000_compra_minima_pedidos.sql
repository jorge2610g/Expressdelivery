-- Compra mínima del local (propietario, 26-12-2026): un pedido no entra si sus productos
-- (subtotal, antes de envío, propina y cupón) no llegan a marketplace_merchants.minimum_order.
-- El único camino que crea pedidos es marketplace_create_order* (lo llama el cliente).

create or replace function public.marketplace_minimum_order_guard_v1()
returns trigger language plpgsql security definer set search_path=public as $f$
declare
  v_min numeric;
  v_money text;
begin
  select m.minimum_order into v_min
  from public.marketplace_merchants m where m.id=new.merchant_id;
  if coalesce(v_min,0)<=0 or coalesce(new.subtotal,0)>=v_min then
    return new;
  end if;
  v_money:=case upper(new.currency_code)
    when 'CLP' then '$ '||replace(to_char(round(v_min),'FM999,999,999,990'),',','.')
    else case upper(new.currency_code) when 'BOB' then 'Bs' else upper(new.currency_code) end
      ||' '||case when v_min=trunc(v_min) then trunc(v_min)::text
                  else to_char(v_min,'FM999999999990.00') end
    end;
  raise exception 'La compra mínima en este local es %. Agrega más productos.', v_money;
end $f$;
revoke all on function public.marketplace_minimum_order_guard_v1() from public, anon, authenticated;

drop trigger if exists a1_marketplace_minimum_order on public.marketplace_orders;
create trigger a1_marketplace_minimum_order
before insert on public.marketplace_orders
for each row execute function public.marketplace_minimum_order_guard_v1();
