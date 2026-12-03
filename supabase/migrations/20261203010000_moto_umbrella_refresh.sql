-- La sombrilla de una oferta debe seguir el modo actual del conductor:
-- 1) al reofertar (upsert = UPDATE) se recalcula;
-- 2) si el conductor cambia de modo, sus ofertas pendientes se actualizan solas.
-- Sigue controlado por app_settings.moto_offer_unified_enabled (interruptor del panel).

drop trigger if exists aa_set_driver_offer_moto_umbrella on public.driver_offers;
create trigger aa_set_driver_offer_moto_umbrella
  before insert or update of proposed_fare, status, expires_at, eta_minutes
  on public.driver_offers
  for each row execute function public.set_driver_offer_moto_umbrella();

create or replace function public.refresh_pending_offers_moto_umbrella()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  begin
    if coalesce((select moto_offer_unified_enabled from public.app_settings where id = true), false)
       and (new.moto_service_mode is distinct from old.moto_service_mode
            or new.moto_comfort_blocked is distinct from old.moto_comfort_blocked) then
      update public.driver_offers o
         set moto_umbrella = (new.moto_service_mode = 'comfort' and new.moto_comfort_blocked = false)
       where o.driver_id = new.id
         and o.status = 'pending'
         and o.moto_umbrella is not null;
    end if;
  exception when others then
    null;
  end;
  return new;
end;
$$;
revoke all on function public.refresh_pending_offers_moto_umbrella() from public, anon, authenticated;

drop trigger if exists zz_refresh_pending_offers_moto_umbrella on public.driver_profiles;
create trigger zz_refresh_pending_offers_moto_umbrella
  after update of moto_service_mode, moto_comfort_blocked on public.driver_profiles
  for each row execute function public.refresh_pending_offers_moto_umbrella();
