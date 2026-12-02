-- Menos falsas alarmas en «Viajes sospechosos».
-- 1) «Velocidad imposible» exige al menos 2 tramos rápidos seguidos: un único salto de GPS
--    (p. ej. 160 km/h en 1 de 165 puntos) ya no marca un viaje normal.
-- 2) Solo las irregularidades de severidad ALTA generan aviso/suspensión automática al
--    conductor. Las de severidad MEDIA (un solo indicio débil, como terminar a 1 km del
--    destino) quedan visibles para revisión del administrador sin avisar al conductor.
do $mig$
declare d text;
begin
  foreach d in array array['public.trip_integrity_evaluate(uuid)', 'public.trip_integrity_review_only(uuid)'] loop
    d := pg_get_functiondef(d::regprocedure);
    d := replace(d, 'v_inprog_sec numeric; v_spread_km numeric := 0; v_total_points integer := 0;',
                    'v_inprog_sec numeric; v_spread_km numeric := 0; v_total_points integer := 0; v_fast integer := 0;');
    d := replace(d, 'select coalesce(sum(seg), 0), coalesce(max(kmh), 0) into v_path_km, v_max_kmh from (',
                    'select coalesce(sum(seg), 0), coalesce(max(kmh), 0), count(*) filter (where kmh > 120) into v_path_km, v_max_kmh, v_fast from (');
    d := replace(d, 'if v_max_kmh > 120 then', 'if v_max_kmh > 120 and v_fast >= 2 then');
    execute d;
  end loop;

  d := pg_get_functiondef('public.driver_integrity_apply(uuid)'::regprocedure);
  d := replace(d, '  insert into public.driver_integrity_state(driver_id) values (f.driver_id)',
'  if f.severity is distinct from ''high'' then
    update public.trip_integrity_flags set action_taken = ''none'' where id = f.id;
    return ''none'';
  end if;

  insert into public.driver_integrity_state(driver_id) values (f.driver_id)');
  execute d;
end
$mig$;
