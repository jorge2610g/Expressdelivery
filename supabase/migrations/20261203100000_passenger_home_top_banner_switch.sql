-- Interruptor del panel: banner de anuncios arriba del mapa en el inicio del pasajero,
-- botones del menú y de ubicación abajo (sobre el mapa) y mapa encuadrado en la zona
-- visible. Apagado por defecto: todo queda como antes.
alter table public.app_settings
  add column if not exists passenger_home_top_banner_enabled boolean not null default false;

create or replace function public.admin_passenger_home_top_banner_set_v1(p_enabled boolean)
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
     set passenger_home_top_banner_enabled = coalesce(p_enabled, false)
   where id = true;
  return coalesce(p_enabled, false);
end;
$$;
revoke all on function public.admin_passenger_home_top_banner_set_v1(boolean) from public, anon;
grant execute on function public.admin_passenger_home_top_banner_set_v1(boolean) to authenticated;
