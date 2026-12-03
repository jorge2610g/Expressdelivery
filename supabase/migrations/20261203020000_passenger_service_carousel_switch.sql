-- Interruptor del panel: tarjeta de viaje con carrusel de tipos de servicio.
-- Encendido: arriba un carrusel (Moto, Auto, Motocar, Carga…) cuando hay 2 o más tipos;
-- abajo las variantes del tipo elegido, Precio fijo / Ofertado, cupón y pago.
-- Apagado (por defecto): la lista de servicios de siempre.
alter table public.app_settings
  add column if not exists passenger_service_carousel_enabled boolean not null default false;

create or replace function public.admin_passenger_service_carousel_set_v1(p_enabled boolean)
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
     set passenger_service_carousel_enabled = coalesce(p_enabled, false)
   where id = true;
  return coalesce(p_enabled, false);
end;
$$;
revoke all on function public.admin_passenger_service_carousel_set_v1(boolean) from public, anon;
grant execute on function public.admin_passenger_service_carousel_set_v1(boolean) to authenticated;
