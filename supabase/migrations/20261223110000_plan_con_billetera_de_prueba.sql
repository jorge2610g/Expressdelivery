-- Pagar el plan con billetera también en Prueba, siempre con la billetera del
-- entorno de la cuenta. Antes se cobraba siempre de la de Producción y la app
-- ocultaba el pago en Prueba. En Producción no cambia nada.
create or replace function public.pay_driver_subscription_with_country_wallet(p_plan_id bigint)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_channel text;
  v_plan public.driver_subscription_plans%rowtype;
  v_zone public.service_zones%rowtype;
  v_group uuid;
  v_enabled boolean := false;
  v_wallet public.wallet_country_accounts%rowtype;
  v_payment public.driver_subscription_payments%rowtype;
  v_result jsonb;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'Sesión requerida';
  end if;

  if not exists(select 1 from public.driver_profiles d where d.id = v_uid) then
    raise exception 'Perfil de conductor requerido';
  end if;

  -- El entorno lo decide la cuenta, nunca la app.
  v_channel := public.admin_user_runtime_environment(v_uid);

  select z.* into v_zone
  from public.driver_profiles d
  join public.service_zones z on z.id = d.zone_id
  where d.id = v_uid and z.active = true;
  if not found then raise exception 'No se pudo determinar la zona del conductor'; end if;

  select p.* into v_plan
  from public.driver_subscription_plans p
  where p.id = p_plan_id and p.active = true and p.zone_key = v_zone.zone_key;
  if not found then raise exception 'Plan no disponible en tu zona actual'; end if;

  v_group := public.subscription_group_for_driver(v_uid, v_zone.id);
  if v_plan.partner_id is distinct from v_group then
    raise exception 'Este plan no corresponde a tu grupo de suscripción';
  end if;

  select f.enabled into v_enabled
  from public.subscription_group_flags(v_zone.id, v_group) f;

  if not coalesce(v_enabled, false) then
    raise exception 'Las suscripciones no están habilitadas para tu grupo';
  end if;

  perform public.ensure_country_wallet_v2(v_channel);

  select * into v_wallet
  from public.wallet_country_accounts
  where user_id = v_uid
    and country_code = v_zone.country_code
    and channel = v_channel
  for update;

  if upper(coalesce(v_wallet.currency, '')) <> upper(coalesce(v_plan.currency_code, '')) then
    raise exception 'La billetera del país está en % y este plan se cobra en %.',
      v_wallet.currency, v_plan.currency_code;
  end if;
  if coalesce(v_wallet.balance, 0) < v_plan.amount then
    raise exception 'Saldo insuficiente en la billetera';
  end if;

  insert into public.driver_subscription_payments(
    driver_id, plan_id, amount, currency_code,
    provider, status, provider_data, paid_at, expires_at, zone_key
  )
  values (
    v_uid, v_plan.id, v_plan.amount, v_plan.currency_code,
    'wallet', 'pending',
    jsonb_build_object(
      'source', 'country_wallet', 'country_code', v_zone.country_code,
      'channel', v_channel, 'balance_before', v_wallet.balance
    ),
    now(), now() + interval '15 minutes', v_plan.zone_key
  )
  returning * into v_payment;

  insert into public.wallet_transactions(
    user_id, amount, type, status, reference, country_code, channel, created_at
  )
  values (
    v_uid, -v_plan.amount, 'payment', 'completed',
    'driver_subscription:' || v_payment.id::text,
    v_zone.country_code, v_channel, now()
  );

  -- La billetera antigua es solo de Producción.
  if v_channel = 'production' then
    perform public.mirror_legacy_wallet_delta(v_uid, v_plan.currency_code, -v_plan.amount);
  end if;

  v_result := public.service_finalize_driver_subscription_payment(
    v_payment.id,
    'country-wallet-' || v_payment.id::text,
    jsonb_build_object(
      'source', 'country_wallet', 'country_code', v_zone.country_code,
      'channel', v_channel, 'balance_before', v_wallet.balance,
      'balance_after', v_wallet.balance - v_plan.amount
    )
  );

  return v_result || jsonb_build_object(
    'provider', 'wallet', 'payment_id', v_payment.id,
    'country_code', v_zone.country_code, 'channel', v_channel,
    'balance_before', v_wallet.balance,
    'balance_after', v_wallet.balance - v_plan.amount,
    'currency_code', v_plan.currency_code
  );
end;
$function$;
