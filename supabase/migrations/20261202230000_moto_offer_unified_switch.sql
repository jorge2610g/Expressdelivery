-- Interruptor del panel: «Pon tu precio» de moto unificado.
-- Encendido: el pasajero oferta una sola moto (económica, categoría `motorcycle`) y cada
-- oferta de conductor indica si trae sombrilla (driver_offers.moto_umbrella: true = el conductor
-- está en modo Plus (con sombrilla), false = Express). Apagado (por defecto): todo sigue como antes.
alter table public.app_settings
  add column if not exists moto_offer_unified_enabled boolean not null default false;

alter table public.driver_offers
  add column if not exists moto_umbrella boolean;

create or replace function public.admin_moto_offer_unified_set_v1(p_enabled boolean)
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
     set moto_offer_unified_enabled = coalesce(p_enabled, false)
   where id = true;
  return coalesce(p_enabled, false);
end;
$$;
revoke all on function public.admin_moto_offer_unified_set_v1(boolean) from public, anon;
grant execute on function public.admin_moto_offer_unified_set_v1(boolean) to authenticated;

-- Marca la oferta con el modo de moto del conductor. Nunca bloquea una oferta.
create or replace function public.set_driver_offer_moto_umbrella()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  begin
    if coalesce((select moto_offer_unified_enabled from public.app_settings where id = true), false)
       and exists (select 1 from public.ride_requests rr
                    where rr.id = new.ride_request_id
                      and lower(coalesce(rr.category, '')) = 'motorcycle') then
      new.moto_umbrella := exists (select 1 from public.driver_profiles dp
                                    where dp.id = new.driver_id
                                      and dp.moto_service_mode = 'comfort'
                                      and dp.moto_comfort_blocked = false);
    end if;
  exception when others then
    null;
  end;
  return new;
end;
$$;
revoke all on function public.set_driver_offer_moto_umbrella() from public, anon, authenticated;

drop trigger if exists aa_set_driver_offer_moto_umbrella on public.driver_offers;
create trigger aa_set_driver_offer_moto_umbrella
  before insert on public.driver_offers
  for each row execute function public.set_driver_offer_moto_umbrella();
