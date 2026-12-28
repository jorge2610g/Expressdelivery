-- Recargas de billetera (propietario, 2026-12-28): en pesos chilenos de $ 1.000 a $ 100.000,
-- y una recarga nueva reemplaza a la que quedó sin pagar.
alter table public.wallet_gateway_checkouts add column if not exists replaced_at timestamptz;
comment on column public.wallet_gateway_checkouts.replaced_at is
  'Cuándo la reemplazó otra recarga. Si aun así la pagan, se acredita.';

alter table public.wallet_gateway_checkouts
  drop constraint wallet_gateway_checkouts_amount_check,
  add constraint wallet_gateway_checkouts_amount_check
    check (amount >= 1 and amount <= case when currency_code = 'CLP' then 100000 else 5000 end),
  drop constraint wallet_gateway_checkouts_status_check,
  add constraint wallet_gateway_checkouts_status_check
    check (status = any (array['pending','paid','failed','expired','replaced']));

alter table public.wallet_topup_requests
  drop constraint wallet_topup_requests_amount_check,
  add constraint wallet_topup_requests_amount_check
    check (amount > 0 and amount <= case when currency = 'CLP' then 100000 else 5000 end);

-- Igual que antes, pero también acredita una recarga reemplazada que se pagó de todos modos.
create or replace function public.service_finalize_verified_wallet_gateway(
  p_checkout_id uuid, p_provider_order_id text, p_verified_amount numeric, p_verified_currency text)
returns jsonb language plpgsql security definer set search_path to '' as $function$
declare
  v_item public.wallet_gateway_checkouts%rowtype;
  v_topup_id uuid;
  v_debt_paid numeric:=0;
begin
  if coalesce(auth.role(),'')<>'service_role' then raise exception 'Solo disponible para el servicio de pagos'; end if;
  select * into v_item from public.wallet_gateway_checkouts where id=p_checkout_id for update;
  if not found then raise exception 'Operación no encontrada'; end if;
  if v_item.status='paid' then return jsonb_build_object('paid',true,'already_processed',true); end if;
  if v_item.status not in ('pending','replaced') then raise exception 'Recarga no pendiente'; end if;
  if v_item.provider_order_id is null or v_item.provider_order_id<>p_provider_order_id
     or v_item.amount<>round(p_verified_amount,2)
     or v_item.currency_code<>upper(trim(p_verified_currency)) then
    raise exception 'No coinciden referencia, monto o moneda verificados';
  end if;
  if v_item.channel<>'production' or public.is_active_audit_user(v_item.user_id)
     or not public.is_production_runtime_user(v_item.user_id) then
    raise exception 'Las cuentas Preview no pueden recibir dinero real';
  end if;
  update public.wallet_gateway_checkouts set status='paid',paid_at=now() where id=v_item.id;
  insert into public.wallet_topup_requests(user_id,amount,currency,country_code,channel,
    method,provider_reference,status,resolved_at)
  values(v_item.user_id,v_item.amount,v_item.currency_code,v_item.country_code,
    v_item.channel,v_item.provider,v_item.provider_order_id,'approved',now())
  returning id into v_topup_id;
  perform set_config('app.runtime_channel','production',true);
  insert into public.wallet_transactions(user_id,amount,type,status,reference,country_code,channel)
  values(v_item.user_id,v_item.amount,'topup','completed',
    'Recarga pasarela:'||v_item.id::text,v_item.country_code,'production');
  v_debt_paid:=public.apply_admin_adjustment_debt_credit(
    v_item.user_id,v_item.country_code,'production',v_item.amount);
  perform public.mirror_legacy_wallet_delta(v_item.user_id,v_item.currency_code,v_item.amount);
  insert into public.notifications(user_id,title,body,type,metadata,channel)
  values(v_item.user_id,'Recarga confirmada',
    'Se confirmó tu pago. El saldo abonado se aplicó primero a cualquier ajuste pendiente.',
    'wallet_topup',jsonb_build_object('checkout_id',v_item.id,
      'country_code',v_item.country_code,'channel','production',
      'admin_adjustment_debt_paid',v_debt_paid),'production');
  return jsonb_build_object('paid',true,'already_processed',false,
    'topup_id',v_topup_id,'checkout_id',v_item.id,
    'admin_adjustment_debt_paid',v_debt_paid);
end $function$;
revoke all on function public.service_finalize_verified_wallet_gateway(uuid,text,numeric,text) from public, anon, authenticated;
grant execute on function public.service_finalize_verified_wallet_gateway(uuid,text,numeric,text) to service_role;

-- La recarga simulada de Prueba usa los mismos límites.
create or replace function public.preview_simulate_driver_topup_v1(p_amount numeric)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare v_uid uuid := auth.uid(); v_country text; v_amount numeric := round(p_amount, 2);
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  if coalesce((select b.environment from public.account_runtime_bindings b where b.user_id = v_uid), '') <> 'preview' then
    raise exception 'Solo las cuentas de Prueba pueden simular una recarga';
  end if;
  select z.country_code into v_country
    from public.driver_profiles d join public.service_zones z on z.id = d.zone_id where d.id = v_uid;
  if v_country is null then raise exception 'Elige tu ciudad antes de recargar'; end if;
  if v_country = 'CL' and (v_amount is null or not (v_amount between 1000 and 100000)) then
    raise exception 'Monto permitido: entre $ 1.000 y $ 100.000';
  elsif v_amount is null or (v_country <> 'CL' and not (v_amount between 1 and 5000)) then
    raise exception 'Monto permitido: entre 1 y 5.000 de la moneda local';
  end if;
  perform set_config('app.runtime_channel', 'preview', true);
  insert into public.wallet_transactions(user_id, amount, type, status, reference, country_code, channel)
  values (v_uid, v_amount, 'topup', 'completed', 'Recarga simulada (Prueba):' || gen_random_uuid()::text, v_country, 'preview');
  perform public.apply_admin_adjustment_debt_credit(v_uid, v_country, 'preview', v_amount);
  return jsonb_build_object('paid', true, 'simulated', true, 'amount', v_amount);
end;
$function$;
revoke all on function public.preview_simulate_driver_topup_v1(numeric) from public, anon;
grant execute on function public.preview_simulate_driver_topup_v1(numeric) to authenticated, service_role;
