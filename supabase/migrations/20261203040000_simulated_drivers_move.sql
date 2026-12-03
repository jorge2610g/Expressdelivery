-- Interruptor: los conductores de simulación (sim-*@example.invalid) en línea se mueven por el mapa.
-- Apagado por defecto. Solo mueve cuentas sim-* en línea y sin viaje activo.
alter table public.app_settings
  add column if not exists simulated_drivers_move_enabled boolean not null default false;

create or replace function public.sim_move_drivers_v1()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $$
declare n integer := 0;
begin
  if coalesce((select s.simulated_drivers_move_enabled from public.app_settings s where s.id = true), false) = false then
    return 0;
  end if;
  with cand as (
    select d.id,
           coalesce(d.heading_degrees, (random()*360))::numeric as h0,
           d.latitude::numeric as lat, d.longitude::numeric as lng
    from public.driver_profiles d
    join auth.users u on u.id = d.id
    where u.email like 'sim-%@example.invalid'
      and d.online_status = 'online'
      and d.latitude is not null and d.longitude is not null
      and not exists (select 1 from public.trips t where t.driver_id = d.id and t.status in ('accepted','arrived','in_progress','started'))
  ), step as (
    select id, lat, lng,
           ((h0 + (random()-0.5)*60)::numeric + 360) % 360 as h
    from cand
  ), nxt as (
    select id,
           lat + 0.00022 * cos(radians(h)) as nlat,
           lng + 0.00022 * sin(radians(h)) as nlng,
           h
    from step
  )
  update public.driver_profiles d set
    latitude  = least(-20.2200, greatest(-20.2380, nxt.nlat)),
    longitude = least(-70.1320, greatest(-70.1450, nxt.nlng)),
    heading_degrees = case when nxt.nlat < -20.2380 or nxt.nlat > -20.2200 or nxt.nlng < -70.1450 or nxt.nlng > -70.1320
                           then ((nxt.h + 180)::numeric % 360) else nxt.h end,
    location_updated_at = now()
  from nxt where d.id = nxt.id;
  get diagnostics n = row_count;
  return n;
end;
$$;
revoke all on function public.sim_move_drivers_v1() from public, anon, authenticated;

select cron.schedule('sim-move-drivers', '10 seconds', 'select public.sim_move_drivers_v1()');
