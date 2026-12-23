-- Los métodos de pago de un local cambian en vivo en la pantalla de pago del cliente. Se reutiliza la
-- tabla espejo marketplace_merchant_live (ya en Realtime): al cambiar los pagos solo se renueva
-- updated_at, y la app vuelve a pedir la cotización. No se expone ningún dato de pago ni hay interruptor.
create or replace function public.marketplace_merchant_live_touch_payments()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_row jsonb := case when tg_op='DELETE' then to_jsonb(old) else to_jsonb(new) end;
begin
  begin
    if tg_table_name in ('marketplace_merchant_payment_settings','marketplace_merchant_mp_credentials') then
      update public.marketplace_merchant_live set updated_at=now()
      where merchant_id=(v_row->>'merchant_id')::uuid;
    elsif tg_table_name='marketplace_zone_settings' then
      update public.marketplace_merchant_live set updated_at=now()
      where zone_id=(v_row->>'zone_id')::uuid;
    elsif v_row->>'switch_key'='marketplace_merchant_payments_enabled' then
      update public.marketplace_merchant_live l set updated_at=now()
      from public.service_zones z
      where z.id=l.zone_id
        and (v_row->>'zone_id' is null or l.zone_id=(v_row->>'zone_id')::uuid)
        and (v_row->>'country_code' is null or z.country_code=v_row->>'country_code');
    end if;
  exception when others then
    raise warning 'marketplace_merchant_live_touch_payments: %', sqlerrm;
  end;
  return null;
end;
$function$;
revoke all on function public.marketplace_merchant_live_touch_payments() from public, anon, authenticated;

create or replace trigger zz_live_touch_payments
after insert or update or delete on public.marketplace_merchant_payment_settings
for each row execute function public.marketplace_merchant_live_touch_payments();
create or replace trigger zz_live_touch_payments
after insert or update or delete on public.marketplace_merchant_mp_credentials
for each row execute function public.marketplace_merchant_live_touch_payments();
create or replace trigger zz_live_touch_payments
after insert or update on public.marketplace_zone_settings
for each row execute function public.marketplace_merchant_live_touch_payments();
create or replace trigger zz_live_touch_payments
after insert or update or delete on public.feature_switch_scopes
for each row execute function public.marketplace_merchant_live_touch_payments();
