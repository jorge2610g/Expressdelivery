-- Interruptor del panel: contador de demanda tocable (verde → rojo) con explicación al pasajero.
-- Apagado por defecto: el pasajero sigue viendo la etiqueta «Demanda xN» de siempre.
alter table public.app_settings
  add column if not exists passenger_demand_meter_enabled boolean not null default false;

create or replace function public.admin_passenger_demand_meter_set_v1(p_enabled boolean)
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
     set passenger_demand_meter_enabled = coalesce(p_enabled, false)
   where id = true;
  return coalesce(p_enabled, false);
end;
$$;
revoke all on function public.admin_passenger_demand_meter_set_v1(boolean) from public, anon;
grant execute on function public.admin_passenger_demand_meter_set_v1(boolean) to authenticated;
