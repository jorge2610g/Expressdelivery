-- «Velocidad imposible» daba falsas alarmas en viajes normales: contaba saltos
-- aislados del GPS repartidos por todo el viaje (p. ej. 286 m en 4.8 s y 215 m en
-- 4.2 s, con minutos de diferencia, en un viaje de 14 min con recorrido y destino
-- correctos). Un salto aislado es ruido del GPS, no velocidad real.
-- Ahora exige al menos 2 tramos rápidos SEGUIDOS (> 120 km/h dos tramos consecutivos).
do $mig$
declare
  fn text;
  d text;
  d2 text;
begin
  foreach fn in array array['public.trip_integrity_evaluate(uuid)', 'public.trip_integrity_review_only(uuid)'] loop
    d := pg_get_functiondef(fn::regprocedure);
    d2 := d;
    d2 := replace(d2,
      'select coalesce(sum(seg), 0), coalesce(max(kmh), 0), count(*) filter (where kmh > 120) into v_path_km, v_max_kmh, v_fast from (',
      'select coalesce(sum(seg), 0), coalesce(max(kmh), 0), count(*) filter (where kmh > 120 and prev_kmh > 120) into v_path_km, v_max_kmh, v_fast from (select seg, kmh, coalesce(lag(kmh) over (order by rec_at), 0) as prev_kmh from (');
    d2 := replace(d2,
      'select public.geo_distance_km(plat, plng, latitude, longitude) as seg,',
      'select recorded_at as rec_at, public.geo_distance_km(plat, plng, latitude, longitude) as seg,');
    d2 := replace(d2,
      ') q where plat is not null
    ) s;',
      ') q where plat is not null
    ) s1) s;');
    if d2 = d or position('prev_kmh > 120' in d2) = 0 or position('rec_at' in d2) = 0 or position(') s1) s;' in d2) = 0 then
      raise exception 'No se pudo actualizar %: la función cambió', fn;
    end if;
    execute d2;
  end loop;
end
$mig$;
