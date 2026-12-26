-- Recarga del conductor en Prueba: abona saldo ficticio al momento, sin pasarela ni cobro.
-- Solo cuentas de Prueba. El saldo entra con canal 'preview' y, como toda recarga, no se puede retirar.
create or replace function public.preview_simulate_driver_topup_v1(p_amount numeric)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare v_uid uuid := auth.uid(); v_country text; v_amount numeric := round(p_amount, 2);
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  if coalesce((select b.environment from public.account_runtime_bindings b where b.user_id = v_uid), '') <> 'preview' then
    raise exception 'Solo las cuentas de Prueba pueden simular una recarga';
  end if;
  if v_amount is null or not (v_amount >= 1 and v_amount <= 5000) then
    raise exception 'Monto permitido: entre 1 y 5.000 de la moneda local';
  end if;
  select z.country_code into v_country
    from public.driver_profiles d join public.service_zones z on z.id = d.zone_id where d.id = v_uid;
  if v_country is null then raise exception 'Elige tu ciudad antes de recargar'; end if;
  perform set_config('app.runtime_channel', 'preview', true);
  insert into public.wallet_transactions(user_id, amount, type, status, reference, country_code, channel)
  values (v_uid, v_amount, 'topup', 'completed', 'Recarga simulada (Prueba):' || gen_random_uuid()::text, v_country, 'preview');
  perform public.apply_admin_adjustment_debt_credit(v_uid, v_country, 'preview', v_amount);
  return jsonb_build_object('paid', true, 'simulated', true, 'amount', v_amount);
end;
$function$;
revoke all on function public.preview_simulate_driver_topup_v1(numeric) from public, anon;
grant execute on function public.preview_simulate_driver_topup_v1(numeric) to authenticated, service_role;
