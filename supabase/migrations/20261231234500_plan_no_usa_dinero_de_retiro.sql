-- El plan no se paga con dinero apartado para un retiro en revisión (propietario, 2026-12-26).
do $patch$
declare v_def text; i int;
  v_fn constant text[] := array['pay_driver_subscription_with_country_wallet(bigint)', 'pay_driver_subscription_with_wallet(bigint)'];
  v_old constant text[] := array[
    'public.driver_commission_held_v1(v_uid, v_zone.country_code, v_channel) < v_plan.amount then',
    'if coalesce(v_wallet.balance, 0) < v_plan.amount then'];
  v_new constant text[] := array[
    'public.driver_commission_held_v1(v_uid, v_zone.country_code, v_channel)
     - coalesce((select sum(q.amount) from public.wallet_withdrawal_requests q
                  where q.user_id = v_uid and q.country_code = v_zone.country_code
                    and q.channel = v_channel and q.status = ''pending''), 0) < v_plan.amount then',
    'if coalesce(v_wallet.balance, 0)
     - coalesce((select sum(q.amount) from public.wallet_withdrawal_requests q
                  where q.user_id = v_uid and q.country_code = v_zone.country_code
                    and q.channel = public.admin_user_runtime_environment(v_uid)
                    and q.status = ''pending''), 0) < v_plan.amount then'];
begin
  for i in 1..array_length(v_fn, 1) loop
    v_def := pg_get_functiondef(('public.' || v_fn[i])::regprocedure);
    if length(v_def) - length(replace(v_def, v_old[i], '')) <> length(v_old[i]) then
      raise exception 'No se encontró el fragmento esperado en %', v_fn[i];
    end if;
    execute replace(v_def, v_old[i], v_new[i]);
  end loop;
end $patch$;
