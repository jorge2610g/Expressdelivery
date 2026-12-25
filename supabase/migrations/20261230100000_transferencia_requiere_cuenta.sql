-- «Oculta Transferencia en los locales sin cuenta bancaria» (propietario, 2026-12-25).
-- Solo Producción. En Bolivia la transferencia es el QR automático que cobra Express y no usa la
-- cuenta del local; Prueba queda igual. Los pedidos ya creados no cambian.

create or replace function public.marketplace_transfer_missing_account_v1(p_merchant_id uuid, p_channel text)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select lower(coalesce(nullif(p_channel, ''), 'production')) = 'production'
    and exists (
      select 1 from public.marketplace_merchants m
      join public.service_zones z on z.id = m.zone_id
      where m.id = p_merchant_id and z.country_code is distinct from 'BO')
    and not exists (
      select 1 from public.marketplace_merchant_bank_accounts b
      where b.merchant_id = p_merchant_id and b.active)
$$;
revoke all on function public.marketplace_transfer_missing_account_v1(uuid, text) from public, anon, authenticated;

do $do$
declare
  v_def text;
  v_old text;
begin
  -- La cotización decide lo que ve el cliente, y crear el pedido valida con ella.
  v_def := pg_get_functiondef(
    'public.marketplace_compute_quote(uuid,uuid,jsonb,numeric,numeric,boolean,text)'::regprocedure);
  if position('marketplace_transfer_missing_account_v1' in v_def) = 0 then
    v_old := '''transfer_enabled'',(v_cfg.transfer_enabled and (not public.marketplace_merchant_payments_switch_on(p_merchant_id,p_customer_id,p_channel) or coalesce((select s.transfer_enabled from public.marketplace_merchant_payment_settings s where s.merchant_id=p_merchant_id),true)))';
    if (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old) <> 1 then
      raise exception 'marketplace_compute_quote cambió: revisar antes de aplicar';
    end if;
    execute replace(v_def, v_old, '''transfer_enabled'',(v_cfg.transfer_enabled and (not public.marketplace_merchant_payments_switch_on(p_merchant_id,p_customer_id,p_channel) or (coalesce((select s.transfer_enabled from public.marketplace_merchant_payment_settings s where s.merchant_id=p_merchant_id),true) and not public.marketplace_transfer_missing_account_v1(p_merchant_id,p_channel))))');
  end if;

  -- El panel del local avisa por qué sus clientes no la ven.
  v_def := pg_get_functiondef('public.marketplace_merchant_payments_get(uuid,text)'::regprocedure);
  if position('transfer_missing_account' in v_def) = 0 then
    v_old := '''role'', v_role,
    ''settings''';
    if (length(v_def) - length(replace(v_def, v_old, ''))) / length(v_old) <> 1 then
      raise exception 'marketplace_merchant_payments_get cambió: revisar antes de aplicar';
    end if;
    execute replace(v_def, v_old, '''role'', v_role,
    ''transfer_missing_account'', public.marketplace_transfer_missing_account_v1(p_merchant_id, p_channel),
    ''settings''');
  end if;
end $do$;
