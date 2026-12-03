-- Interruptor del panel: cupones también con precio ofertado.
-- Con cupón en «Ofrece tu precio» la tarifa queda en el precio base por km, se oculta
-- el −/+ y el conductor solo acepta o rechaza (el servidor ya lo convierte a precio fijo
-- con apply_benefit_coupon_fixed_price). Apagado por defecto.
alter table public.app_settings
  add column if not exists coupon_in_offer_mode_enabled boolean not null default false;

create or replace function public.admin_coupon_in_offer_mode_set_v1(p_enabled boolean)
returns boolean
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if not public.is_admin() then
    raise exception 'No autorizado';
  end if;
  update public.app_settings
     set coupon_in_offer_mode_enabled = coalesce(p_enabled, false)
   where id = true;
  return coalesce(p_enabled, false);
end;
$$;
revoke all on function public.admin_coupon_in_offer_mode_set_v1(boolean) from public, anon;
grant execute on function public.admin_coupon_in_offer_mode_set_v1(boolean) to authenticated;
