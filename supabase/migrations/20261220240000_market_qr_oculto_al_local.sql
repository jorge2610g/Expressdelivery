-- Market · pedido con QR oculto al local hasta que se paga (pedido del propietario, 2026-12-20).
-- El cliente paga el QR ANTES de entrar al seguimiento. Mientras el pedido
-- global_qr no esté pagado (status awaiting_payment / payment_status qr_pending)
-- el local no lo ve en su lista. Al confirmarse el pago, el servidor lo pasa a
-- payment_status 'paid' y status 'pending' y aparece solo.
-- Definición vigente: 20261012205500_delivery_private_chat_receipts.sql; solo se
-- añade el filtro de abajo. Misma firma, security definer, search_path y permisos.

CREATE OR REPLACE FUNCTION public.marketplace_merchant_orders(p_merchant_id uuid, p_limit integer DEFAULT 50)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_uid uuid:=auth.uid();
begin
  if v_uid is null then raise exception 'No autorizado'; end if;

  if not public.is_admin()
     and not exists(
       select 1
       from public.marketplace_merchant_users mu
       where mu.merchant_id=p_merchant_id
         and mu.user_id=v_uid
         and mu.active=true
     ) then
    raise exception 'No autorizado';
  end if;

  return (
    select coalesce(
      jsonb_agg(to_jsonb(x) order by x.created_at desc),
      '[]'::jsonb
    )
    from (
      select
        o.id,o.status,o.payment_method,o.payment_status,
        o.currency_code,o.total_amount,o.tip_amount,
        o.driver_payout,o.created_at,
        o.transfer_receipt_url,o.transfer_submitted_at,
        o.assigned_driver_id,o.is_priority,
        u.full_name customer_name,
        u.phone customer_phone
      from public.marketplace_orders o
      left join public.users u on u.id=o.customer_id
      where o.merchant_id=p_merchant_id
        and exists(select 1 from public.account_runtime_bindings arb
          where arb.user_id=v_uid and arb.environment=o.channel)
        and not (o.payment_method='global_qr' and o.status='awaiting_payment')
      order by o.created_at desc
      limit greatest(least(coalesce(p_limit,50),100),1)
    ) x
  );
end;
$function$;

revoke execute on function public.marketplace_merchant_orders(uuid,integer)
  from public,anon;
grant execute on function public.marketplace_merchant_orders(uuid,integer)
  to authenticated;
