-- La regla de la 094 rechazaba todo pedido con Mercado Pago para no cobrar nunca con la cuenta de
-- Express. También frenaba al local que conectó SU propia cuenta (20261216130000): esos pedidos no se
-- podían crear. Ahora solo pasa si el local tiene su cuenta conectada y el interruptor por alcance está
-- encendido (el mismo criterio que pone collector='merchant'); en cualquier otro caso se sigue rechazando.
create or replace function public.prevent_marketplace_admin_gateway_payment()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if new.payment_method='mercado_pago'
     and not (
       public.marketplace_merchant_payments_switch_on(new.merchant_id,new.customer_id,new.channel)
       and public.marketplace_merchant_mp_connected(new.merchant_id)
       -- El cobrador se fija al crear; un pedido ya creado no puede pasar a cobrarse con Express.
       and (tg_op='INSERT' or new.collector='merchant')
     ) then
    raise exception 'Mercado Pago de Express está reservado para suscripciones y recargas';
  end if;
  return new;
end;
$function$;
revoke all on function public.prevent_marketplace_admin_gateway_payment() from public, anon, authenticated;
