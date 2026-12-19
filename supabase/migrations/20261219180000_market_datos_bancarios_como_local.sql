-- Market (2026-12-19): «Enviar estos datos al cliente» fallaba con «No se pudo
-- completar la acción» cuando la misma cuenta es cliente del pedido y usuario
-- del local (caso de las cuentas de Prueba). marketplace_send_order_message
-- toma primero el rol de cliente y rechaza los datos bancarios.
-- marketplace_merchant_send_bank_account ya valida el acceso al portal del
-- local, así que guarda el mensaje directamente como enviado por el local.
create or replace function public.marketplace_merchant_send_bank_account(
  p_order_id uuid, p_account_id uuid, p_channel text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_order public.marketplace_orders%rowtype;
  v_acc public.marketplace_merchant_bank_accounts%rowtype;
  v_body text;
  v_message public.marketplace_order_messages%rowtype;
begin
  if auth.uid() is null then raise exception 'No autorizado'; end if;
  select * into v_order from public.marketplace_orders where id = p_order_id;
  if not found then raise exception 'Pedido no encontrado'; end if;
  if v_order.channel is distinct from lower(coalesce(p_channel, '')) then
    raise exception 'Pedido de otro entorno no autorizado';
  end if;
  perform public.marketplace_portal_role(v_order.merchant_id, p_channel);
  if not public.marketplace_merchant_payments_switch_on(v_order.merchant_id, auth.uid(), p_channel) then
    raise exception 'Función no disponible';
  end if;
  select * into v_acc from public.marketplace_merchant_bank_accounts
  where id = p_account_id and merchant_id = v_order.merchant_id and active;
  if not found then raise exception 'Cuenta no encontrada'; end if;
  v_body := concat_ws(E'\n',
    nullif('Banco: ' || coalesce(nullif(trim(coalesce(v_acc.bank_name, '')), ''), v_acc.label), ''),
    case when nullif(trim(coalesce(v_acc.account_type, '')), '') is not null
         then 'Tipo: ' || v_acc.account_type end,
    'N.º de cuenta: ' || v_acc.account_number,
    case when nullif(trim(coalesce(v_acc.holder_name, '')), '') is not null
         then 'Titular: ' || v_acc.holder_name end,
    case when nullif(trim(coalesce(v_acc.holder_tax_id, '')), '') is not null
         then 'RUT: ' || v_acc.holder_tax_id end,
    case when nullif(trim(coalesce(v_acc.email, '')), '') is not null
         then 'Correo: ' || v_acc.email end);

  if v_order.payment_method <> 'transfer' then
    raise exception 'Este pedido no se paga por transferencia';
  end if;
  if v_order.status = 'awaiting_merchant'
     and v_order.payment_status = 'awaiting_merchant' then
    update public.marketplace_orders
    set status = 'awaiting_transfer', payment_status = 'awaiting_receipt',
        updated_at = now()
    where id = p_order_id;
  elsif v_order.status not in ('awaiting_transfer', 'payment_review') then
    raise exception 'Datos bancarios solo tras aceptación del restaurante';
  end if;

  insert into public.marketplace_order_messages(
    order_id, sender_id, sender_role, message_type, body, attachment_url)
  values (p_order_id, auth.uid(), 'merchant', 'bank_details', v_body, null)
  returning * into v_message;

  return to_jsonb(v_message);
end $function$;
