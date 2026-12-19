-- Market · transferencia al local (flujo pedido por el propietario, 2026-12-19):
-- 1) Al enviar su cuenta guardada, el local acepta el pedido: pasa de
--    «esperando al local» a «esperando tu transferencia».
-- 2) Cuando el local aprueba el comprobante, el pedido pasa directo a
--    «preparando» (antes quedaba en «confirmado» y había que tocar otro botón).
do $mig$
declare
  v_def text;
  v_old text;
  v_new text;
begin
  -- 1) marketplace_merchant_send_bank_account
  v_def := pg_get_functiondef(
    'public.marketplace_merchant_send_bank_account(uuid,uuid,text)'::regprocedure);
  v_old := '  return public.marketplace_send_order_message(p_order_id, v_body, null, ''bank_details'');';
  if (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old) <> 1 then
    raise exception 'send_bank_account: patrón no encontrado una sola vez';
  end if;
  v_new := '  if v_order.payment_method = ''transfer''
     and v_order.status = ''awaiting_merchant''
     and v_order.payment_status = ''awaiting_merchant'' then
    update public.marketplace_orders
    set status = ''awaiting_transfer'', payment_status = ''awaiting_receipt'',
        updated_at = now()
    where id = p_order_id;
  end if;
' || v_old;
  execute replace(v_def, v_old, v_new);

  -- 2) marketplace_review_transfer
  v_def := pg_get_functiondef(
    'public.marketplace_review_transfer(uuid,boolean,text)'::regprocedure);
  v_old := 'status=''confirmed'',';
  if (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old) <> 1 then
    raise exception 'review_transfer: patrón no encontrado una sola vez';
  end if;
  execute replace(v_def, v_old, 'status=''preparing'',');
end
$mig$;
