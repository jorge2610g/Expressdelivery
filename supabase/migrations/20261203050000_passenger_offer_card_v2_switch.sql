-- Interruptor del panel: rediseño de las ofertas de conductores que ve el pasajero.
-- Encendido: encabezado «Tienes N ofertas», foto grande, precio protagonista, chips de llegada/distancia
-- y cuenta regresiva dentro de Aceptar. Apagado (por defecto): el diseño de siempre.
alter table public.app_settings
  add column if not exists passenger_offer_card_v2_enabled boolean not null default false;

create or replace function public.admin_passenger_offer_card_v2_set_v1(p_enabled boolean)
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
     set passenger_offer_card_v2_enabled = coalesce(p_enabled, false)
   where id = true;
  return coalesce(p_enabled, false);
end;
$$;
revoke all on function public.admin_passenger_offer_card_v2_set_v1(boolean) from public, anon;
grant execute on function public.admin_passenger_offer_card_v2_set_v1(boolean) to authenticated;
