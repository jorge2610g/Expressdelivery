-- Interruptor del panel: el mapa se reajusta cuando una tarjeta se achica o se agranda
-- (inicio, selector de viaje, viaje activo del pasajero y panel del conductor).
-- Apagado por defecto: el mapa queda como antes.
alter table public.app_settings
  add column if not exists map_follow_cards_enabled boolean not null default false;

create or replace function public.admin_map_follow_cards_set_v1(p_enabled boolean)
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
     set map_follow_cards_enabled = coalesce(p_enabled, false)
   where id = true;
  return coalesce(p_enabled, false);
end;
$$;
revoke all on function public.admin_map_follow_cards_set_v1(boolean) from public, anon;
grant execute on function public.admin_map_follow_cards_set_v1(boolean) to authenticated;
