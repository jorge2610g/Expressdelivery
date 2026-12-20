-- Market QR (2026-12-20): el QR no cargaba («Solo disponible para el servicio de pagos»).
-- Las tres funciones del QR revisaban el rol con el ajuste antiguo
-- request.jwt.claim.role, que ya no llega con las claves nuevas. Ahora usan auth.role(),
-- igual que service_finalize_verified_wallet_gateway. Siguen ejecutables solo por
-- service_role (los permisos no cambian). Resto del cuerpo copiado sin cambios de la base.

CREATE OR REPLACE FUNCTION public.service_marketplace_global_qr_claim(p_order_id uuid, p_expires_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_order public.marketplace_orders%rowtype;
begin
  if coalesce(auth.role(),'')<>'service_role' then
    raise exception 'Solo disponible para el servicio de pagos';
  end if;
  select * into v_order from public.marketplace_orders
  where id=p_order_id for update;
  if not found or v_order.payment_method<>'global_qr'
     or v_order.channel not in ('production','preview')
     or (v_order.currency_code<>'BOB'
         and not (v_order.channel='preview'
                  and v_order.provider_data->>'preview_real_qr'='true')) then
    raise exception 'Pedido QR no válido';
  end if;
  if v_order.payment_status='paid' then
    return jsonb_build_object('state','paid','order',to_jsonb(v_order));
  end if;
  if v_order.payment_status<>'qr_pending' or v_order.status<>'awaiting_payment' then
    raise exception 'El pago QR ya no está pendiente';
  end if;
  if v_order.payment_expires_at<=now() then
    update public.marketplace_orders set payment_status='expired',status='cancelled',
      updated_at=now() where id=v_order.id returning * into v_order;
    return jsonb_build_object('state','expired','order',to_jsonb(v_order));
  end if;
  if v_order.provider_reference is not null
     and nullif(v_order.online_checkout_url,'') is not null then
    return jsonb_build_object('state','ready','order',to_jsonb(v_order));
  end if;
  if nullif(v_order.provider_data->>'global_qr_generation_started_at','') is not null then
    return jsonb_build_object('state','generating','order',to_jsonb(v_order));
  end if;
  update public.marketplace_orders
  set payment_expires_at=least(coalesce(payment_expires_at,p_expires_at),p_expires_at),
      provider_data=coalesce(provider_data,'{}'::jsonb)||jsonb_build_object(
        'global_qr_generation_started_at',now()),updated_at=now()
  where id=v_order.id returning * into v_order;
  return jsonb_build_object('state','claimed','order',to_jsonb(v_order));
end;
$function$;

CREATE OR REPLACE FUNCTION public.service_marketplace_global_qr_finish(p_order_id uuid, p_status text, p_provider_reference text DEFAULT NULL::text, p_provider_data jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_order public.marketplace_orders%rowtype;
begin
  if coalesce(auth.role(),'')<>'service_role' then
    raise exception 'Solo disponible para el servicio de pagos';
  end if;
  if p_status not in ('paid','cancelled','expired','disabled') then
    raise exception 'Estado de QR no válido';
  end if;
  select * into v_order from public.marketplace_orders
  where id=p_order_id and payment_method='global_qr' for update;
  if not found then raise exception 'Pedido QR no encontrado'; end if;

  if v_order.payment_status='paid' then
    return jsonb_build_object('state','paid','order',to_jsonb(v_order));
  end if;
  if v_order.payment_status in ('cancelled','expired','disabled') and p_status<>'paid' then
    return jsonb_build_object('state',v_order.payment_status,'order',to_jsonb(v_order));
  end if;

  if p_status='paid' then
    update public.marketplace_orders
    set payment_status='paid',
        status=case when status='awaiting_payment' then 'pending' else status end,
        provider_reference=coalesce(p_provider_reference,provider_reference),
        provider_data=(coalesce(provider_data,'{}'::jsonb)-'global_qr_generation_started_at')
          ||coalesce(p_provider_data,'{}'::jsonb),updated_at=now()
    where id=v_order.id returning * into v_order;
  else
    update public.marketplace_orders
    set payment_status=p_status,status='cancelled',updated_at=now(),
        provider_data=(coalesce(provider_data,'{}'::jsonb)-'global_qr_generation_started_at')
          ||coalesce(p_provider_data,'{}'::jsonb)
    where id=v_order.id returning * into v_order;
  end if;
  return jsonb_build_object('state',v_order.payment_status,'order',to_jsonb(v_order));
end;
$function$;

CREATE OR REPLACE FUNCTION public.service_marketplace_global_qr_save(p_order_id uuid, p_provider_reference text, p_qr_payload text, p_provider_data jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_order public.marketplace_orders%rowtype;
begin
  if coalesce(auth.role(),'')<>'service_role' then
    raise exception 'Solo disponible para el servicio de pagos';
  end if;
  update public.marketplace_orders
  set provider_reference=p_provider_reference,
      online_checkout_url=p_qr_payload,
      provider_data=(coalesce(provider_data,'{}'::jsonb)-'global_qr_generation_started_at')
        ||coalesce(p_provider_data,'{}'::jsonb),
      updated_at=now()
  where id=p_order_id and payment_method='global_qr'
    and payment_status='qr_pending' and status='awaiting_payment'
    and payment_expires_at>now()
  returning * into v_order;
  if not found then raise exception 'El pedido QR ya no está pendiente'; end if;
  return to_jsonb(v_order);
end;
$function$;

revoke all on function public.service_marketplace_global_qr_claim(uuid,timestamptz) from public, anon, authenticated;
revoke all on function public.service_marketplace_global_qr_save(uuid,text,text,jsonb) from public, anon, authenticated;
revoke all on function public.service_marketplace_global_qr_finish(uuid,text,text,jsonb) from public, anon, authenticated;
grant execute on function public.service_marketplace_global_qr_claim(uuid,timestamptz) to service_role;
grant execute on function public.service_marketplace_global_qr_save(uuid,text,text,jsonb) to service_role;
grant execute on function public.service_marketplace_global_qr_finish(uuid,text,text,jsonb) to service_role;
