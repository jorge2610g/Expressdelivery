-- Qué puede retirar un conductor (propietario, 2026-12-31).
-- Solo lo que Express paga en nombre del pasajero: cupones y viajes gratis ('benefit:coupon:%';
-- un viaje gratis es un cupón del 100 %). Recargas, adicionales por barrio, retos, referidos,
-- incentivos y cualquier otro ingreso se usan dentro de la app y nunca se retiran.
--
-- Antes solo se apartaban los adicionales: un premio o una recarga que llegaba después de gastar
-- lo de los cupones podía salir como retirable. Ahora se recorre la billetera en orden y se separa
-- en dos partes. Cada gasto consume primero lo no retirable; un retiro sale solo de lo de cupones;
-- lo que entra paga primero lo que se deba.

create or replace function public.driver_wallet_parts_v1(p_user uuid, p_country text, p_channel text)
returns table(cupones numeric, no_retirable numeric)
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  m record; v_paga numeric;
begin
  cupones := 0; no_retirable := 0;
  for m in
    select t.amount, coalesce(t.reference, '') like 'benefit:coupon:%' as cupon,
           exists (select 1 from public.wallet_withdrawal_requests q
                    where q.wallet_transaction_id = t.id) as retiro
      from public.wallet_transactions t
     where t.user_id = p_user and t.country_code = p_country and t.channel = p_channel
       and t.status = 'completed'
     order by t.created_at, t.id
  loop
    if m.cupon or m.retiro then
      cupones := cupones + m.amount;
    elsif m.amount > 0 then
      v_paga := least(m.amount, greatest(0, -cupones));
      cupones := cupones + v_paga;
      no_retirable := no_retirable + m.amount - v_paga;
    else
      v_paga := least(-m.amount, no_retirable);
      no_retirable := no_retirable - v_paga;
      cupones := cupones - (-m.amount - v_paga);
    end if;
  end loop;
  return next;
end;
$function$;
revoke all on function public.driver_wallet_parts_v1(uuid,text,text) from public, anon, authenticated;

create or replace function public.driver_withdrawable_v1(p_user uuid, p_country text, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_balance numeric; v_held numeric; v_pending numeric; v_retirable numeric; v_non numeric;
  p record;
begin
  select coalesce(w.balance, 0) into v_balance from public.wallet_country_accounts w
   where w.user_id = p_user and w.country_code = p_country and w.channel = p_channel;
  v_balance := coalesce(v_balance, 0);
  v_held := public.mixed_wallet_held_total_v1(p_user, p_country, p_channel);
  select coalesce(sum(q.amount), 0) into v_pending from public.wallet_withdrawal_requests q
   where q.user_id = p_user and q.country_code = p_country and q.channel = p_channel and q.status = 'pending';
  select * into p from public.driver_wallet_parts_v1(p_user, p_country, p_channel);
  -- Lo retenido para un pago mixto o una comisión también se cubre primero con lo no retirable.
  v_retirable := greatest(0, least(
    p.cupones - v_pending - greatest(0, v_held - p.no_retirable),
    v_balance - v_held - v_pending));
  v_non := greatest(0, v_balance - v_held - v_pending - v_retirable);
  return jsonb_build_object('balance', v_balance, 'held', v_held, 'pending', v_pending,
    'retirable', v_retirable, 'non_retirable', v_non);
end;
$function$;

-- La reemplaza driver_wallet_parts_v1; solo la usaba driver_withdrawable_v1.
drop function if exists public.driver_zone_extra_unspent_v1(uuid,text,text);
