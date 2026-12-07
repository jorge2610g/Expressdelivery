-- Aviso de lluvia (Trinidad, Beni): una sola fila con el último estado del clima.
-- Solo la lee y escribe la Edge Function weather-rain (service role); los clientes no tocan la tabla.
create table if not exists public.weather_status (
  id boolean primary key default true check (id),
  checked_at timestamptz not null default now(),
  raining_now boolean not null default false,
  rain_soon boolean not null default false,
  precipitation_mm numeric not null default 0,
  source text not null default 'met.no'
);
alter table public.weather_status enable row level security;
revoke all on public.weather_status from anon, authenticated;
