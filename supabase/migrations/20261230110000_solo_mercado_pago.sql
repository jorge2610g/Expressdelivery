-- El local puede apagar efectivo y transferencia si tiene Mercado Pago conectado
-- («quiero que me deje solo activar con tarjeta», propietario, 2026-12-25).
create or replace function public.marketplace_merchant_payments_set(
  p_merchant_id uuid, p_cash_enabled boolean, p_transfer_enabled boolean, p_channel text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  perform public.marketplace_merchant_payments_require_editor(p_merchant_id, p_channel);
  if not coalesce(p_cash_enabled, false) and not coalesce(p_transfer_enabled, false)
     and not (public.marketplace_merchant_mp_connected(p_merchant_id)
              and exists (
                select 1 from public.marketplace_merchants m
                join public.marketplace_zone_settings z on z.zone_id = m.zone_id
                where m.id = p_merchant_id and z.online_enabled)) then
    raise exception 'Deja al menos un método de pago activo';
  end if;
  insert into public.marketplace_merchant_payment_settings(merchant_id, cash_enabled, transfer_enabled, updated_at)
  values (p_merchant_id, coalesce(p_cash_enabled, false), coalesce(p_transfer_enabled, false), now())
  on conflict (merchant_id) do update
    set cash_enabled = excluded.cash_enabled,
        transfer_enabled = excluded.transfer_enabled,
        updated_at = now();
  return jsonb_build_object('ok', true);
end $function$;
