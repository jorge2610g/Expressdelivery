-- Lluvia en Trinidad con el reporte real del aeropuerto (METAR SLTR, aviationweather.gov) en lugar del pronóstico de MET Norway.
-- * Cada 5 minutos pg_cron pide el METAR más reciente y procesa la respuesta anterior.
-- * Solo vale mientras el aeropuerto reporta: si el último reporte tiene más de 75 minutos (de noche no hay), el aviso se apaga solo.
-- * Cada lectura queda en weather_rain_log para revisar si el aviso mostró bien o mal.
-- No toca tarifas: el recargo por lluvia sigue dependiendo de su interruptor (apagado).

alter table public.weather_status
  add column if not exists obs_time timestamptz,
  add column if not exists metar_raw text,
  add column if not exists wx text,
  add column if not exists pending_request_id bigint;

create table if not exists public.weather_rain_log (
  id bigserial primary key,
  checked_at timestamptz not null default now(),
  obs_time timestamptz,
  metar_raw text,
  wx text,
  raining_now boolean not null,
  rain_soon boolean not null,
  reason text not null
);
create index if not exists weather_rain_log_checked_at_idx on public.weather_rain_log (checked_at desc);
alter table public.weather_rain_log enable row level security;
revoke all on public.weather_rain_log from anon, authenticated;

-- Clasifica el tiempo presente del METAR (wxString). RA/DZ/SH/GR/GS/PL/UP = llueve; VC.. (en las cercanías) o TS sin agua = lluvia pronto.
create or replace function public.weather_metar_classify_v1(p_wx text)
returns jsonb
language plpgsql
immutable
set search_path = public
as $$
declare
  t text;
  v_rain boolean := false;
  v_soon boolean := false;
begin
  foreach t in array regexp_split_to_array(btrim(coalesce(p_wx, '')), '\s+') loop
    continue when t = '';
    if t like 'VC%' then
      if t ~ '(SH|TS|RA)' then v_soon := true; end if;
      continue;
    end if;
    t := ltrim(t, '+-');
    if t ~ '(RA|DZ|SH|GR|GS|PL|UP)' then
      v_rain := true;
    elsif t ~ 'TS' then
      v_soon := true;
    end if;
  end loop;
  return jsonb_build_object('raining_now', v_rain, 'rain_soon', v_soon or v_rain);
end;
$$;

create or replace function public.weather_metar_tick_v1()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  w record;
  r record;
  m jsonb;
  best jsonb;
  v_obs timestamptz;
  v_raw text;
  v_wx text;
  c jsonb;
  v_rain boolean;
  v_soon boolean;
  v_reason text;
begin
  insert into public.weather_status (id) values (true) on conflict (id) do nothing;
  select * into w from public.weather_status where id = true for update;
  v_obs := w.obs_time; v_raw := w.metar_raw; v_wx := w.wx;

  -- 1) Respuesta de la consulta anterior.
  if w.pending_request_id is not null then
    select status_code, content into r from net._http_response where id = w.pending_request_id;
    if found and r.status_code = 200 and r.content is not null and left(btrim(r.content), 1) = '[' then
      for m in select * from jsonb_array_elements(r.content::jsonb) loop
        if best is null or (m->>'obsTime')::bigint > (best->>'obsTime')::bigint then best := m; end if;
      end loop;
      if best is not null then
        v_obs := to_timestamp((best->>'obsTime')::bigint);
        v_raw := best->>'rawOb';
        v_wx := nullif(best->>'wxString', '');
      end if;
    end if;
  end if;

  -- 2) Decisión: solo con un reporte de menos de 75 minutos.
  if v_obs is null or v_obs < now() - interval '75 minutes' then
    v_rain := false; v_soon := false; v_reason := 'sin_reporte_reciente';
  else
    c := public.weather_metar_classify_v1(v_wx);
    v_rain := (c->>'raining_now')::boolean;
    v_soon := (c->>'rain_soon')::boolean;
    v_reason := case when v_rain then 'llueve' when v_soon then 'lluvia_cerca' else 'seco' end;
  end if;

  -- 3) Nueva consulta (la respuesta se procesa en el próximo tick).
  update public.weather_status set
    checked_at = now(), raining_now = v_rain, rain_soon = v_soon, precipitation_mm = 0,
    source = 'metar:SLTR', obs_time = v_obs, metar_raw = v_raw, wx = v_wx,
    pending_request_id = net.http_get(
      url := 'https://aviationweather.gov/api/data/metar?ids=SLTR&format=json&hours=2',
      headers := '{"User-Agent":"ExpressViajes/1.0 (+https://expressviajes.online)"}'::jsonb,
      timeout_milliseconds := 15000)
  where id = true;

  insert into public.weather_rain_log (obs_time, metar_raw, wx, raining_now, rain_soon, reason)
  values (v_obs, v_raw, v_wx, v_rain, v_soon, v_reason);
  delete from public.weather_rain_log where checked_at < now() - interval '60 days';
end;
$$;

revoke all on function public.weather_metar_tick_v1() from public, anon, authenticated;
revoke all on function public.weather_metar_classify_v1(text) from public, anon, authenticated;

select cron.unschedule(jobid) from cron.job where jobname = 'weather-metar-trinidad';
select cron.schedule('weather-metar-trinidad', '*/5 * * * *', 'select public.weather_metar_tick_v1()');
