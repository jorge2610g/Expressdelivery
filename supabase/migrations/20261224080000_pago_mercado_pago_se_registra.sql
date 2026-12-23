-- El aviso de Mercado Pago marca el pedido como pagado. Antes terminaba pidiendo
-- marketplace_order_detail, que exige un usuario con sesión: fallaba con «No
-- autorizado» y se deshacía el registro del pago.
create or replace function public.marketplace_order_mark_paid(p_order_id uuid, p_provider_reference text, p_provider_data jsonb default '{}'::jsonb)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_order public.marketplace_orders%rowtype;
begin
  select * into v_order
  from public.marketplace_orders
  where id=p_order_id
  for update;
  if not found then raise exception 'Pedido no encontrado'; end if;

  if v_order.payment_status<>'paid' then
    update public.marketplace_orders
    set
      payment_status='paid',
      status=case when status in ('pending','awaiting_transfer','payment_review')
        then 'confirmed' else status end,
      provider_reference=coalesce(
        nullif(trim(coalesce(p_provider_reference,'')),''),
        provider_reference
      ),
      provider_data=coalesce(provider_data,'{}'::jsonb)||coalesce(p_provider_data,'{}'::jsonb),
      updated_at=now()
    where id=p_order_id
    returning * into v_order;
  end if;

  -- Quien registra el pago es el servidor (aviso de Mercado Pago), sin usuario:
  -- pedir aquí marketplace_order_detail fallaba y deshacía el pago.
  return jsonb_build_object('order',jsonb_build_object(
    'id',v_order.id,'status',v_order.status,'payment_status',v_order.payment_status));
end;
$function$;
