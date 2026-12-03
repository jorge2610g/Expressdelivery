-- Interruptor: horario de cupones (6:00 a 24:00 hora de la zona).
-- Encendido (por defecto, como hasta ahora): los cupones solo funcionan desde las 6:00.
-- Apagado: los cupones funcionan las 24 horas.
alter table public.app_settings
  add column if not exists coupons_window_enforced boolean not null default true;

create or replace function public.coupons_window_open_v1(p_zone_id uuid default null, p_at timestamptz default now())
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select
    coalesce((select s.coupons_window_enforced from public.app_settings s where s.id = true), true) = false
    or extract(hour from (p_at at time zone coalesce(
         (select z.timezone from public.service_zones z where z.id = p_zone_id),
         'America/La_Paz')))::int >= 6;
$$;

create or replace function public.admin_coupons_window_set_v1(p_enforced boolean)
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
     set coupons_window_enforced = coalesce(p_enforced, true)
   where id = true;
  return coalesce(p_enforced, true);
end;
$$;
revoke all on function public.admin_coupons_window_set_v1(boolean) from public, anon;
grant execute on function public.admin_coupons_window_set_v1(boolean) to authenticated;
