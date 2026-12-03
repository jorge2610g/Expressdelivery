-- Interruptor del panel: la tarjeta del inicio del pasajero se achica/agranda deslizando
-- para dejar ver el mapa (se esconden el banner y los lugares guardados). Apagado por defecto.
alter table public.app_settings
  add column if not exists passenger_home_sheet_collapsible_enabled boolean not null default false;

create or replace function public.admin_passenger_home_sheet_collapsible_set_v1(p_enabled boolean)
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
     set passenger_home_sheet_collapsible_enabled = coalesce(p_enabled, false)
   where id = true;
  return coalesce(p_enabled, false);
end;
$$;
revoke all on function public.admin_passenger_home_sheet_collapsible_set_v1(boolean) from public, anon;
grant execute on function public.admin_passenger_home_sheet_collapsible_set_v1(boolean) to authenticated;
