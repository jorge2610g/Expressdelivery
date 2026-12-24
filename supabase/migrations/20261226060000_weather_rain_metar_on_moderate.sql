-- Se reactiva el aviso de lluvia de Trinidad (aprobado por el propietario). Se había apagado el
-- 2026-12-16 porque la llovizna o la lluvia débil en el aeropuerto marcaban «está lloviendo» con
-- la ciudad solo nublada.
-- * «Está lloviendo» solo con lluvia moderada o fuerte (RA, SHRA, TSRA, GR, GS, PL, UP sin «-»).
-- * La llovizna (DZ) y la lluvia débil (-RA, -SHRA) no avisan nada: «lluvia pronto» también se ve en la app.
-- * «Lluvia pronto»: lluvia o tormenta en las cercanías (VC…) o tormenta (TS).
-- No toca el recargo por lluvia ni su interruptor.

create or replace function public.weather_metar_classify_v1(p_wx text)
returns jsonb
language plpgsql
immutable
set search_path = public
as $$
declare
  t text;
  v_light boolean;
  v_rain boolean := false;
  v_soon boolean := false;
begin
  foreach t in array regexp_split_to_array(btrim(coalesce(p_wx, '')), '\s+') loop
    continue when t = '';
    if t like 'VC%' then
      if t ~ '(SH|TS|RA)' then v_soon := true; end if;
      continue;
    end if;
    v_light := t like '-%';
    t := ltrim(t, '+-');
    if not v_light and t ~ '(RA|GR|GS|PL|UP)' then
      v_rain := true;
    elsif t ~ 'TS' then
      v_soon := true;
    end if;
  end loop;
  return jsonb_build_object('raining_now', v_rain, 'rain_soon', v_soon or v_rain);
end;
$$;
revoke all on function public.weather_metar_classify_v1(text) from public, anon, authenticated;

do $$
declare c record; r jsonb;
begin
  for c in
    select * from (values
      ('-RA', false, false), ('-DZ', false, false), ('DZ', false, false), ('+DZ', false, false),
      ('-SHRA', false, false), ('-DZ BR', false, false), ('', false, false), (null, false, false),
      ('RA', true, true), ('+RA', true, true), ('SHRA', true, true), ('+TSRA', true, true),
      ('TSRA', true, true), ('GR', true, true), ('RADZ', true, true), ('-RADZ', false, false),
      ('VCSH', false, true), ('VCTS', false, true), ('TS', false, true), ('-TSRA', false, true)
    ) as x(wx, now_expected, soon_expected)
  loop
    r := public.weather_metar_classify_v1(c.wx);
    assert (r->>'raining_now')::boolean = c.now_expected
       and (r->>'rain_soon')::boolean = c.soon_expected,
      format('clasificación inesperada de %s: %s', c.wx, r);
  end loop;
end $$;

select cron.unschedule(jobid) from cron.job where jobname = 'weather-metar-trinidad';
select cron.schedule('weather-metar-trinidad', '*/5 * * * *', 'select public.weather_metar_tick_v1()');
