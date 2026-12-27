-- El límite diario de comparaciones de cara (3) cuenta solo las que no coincidieron: tomar varias fotos buenas no
-- bloquea al conductor. Como mucho 10 al día. Solo donde está activa la revisión de la foto (Prueba); el tope
-- mensual de Luxand no cambia.
do $do$
declare
  f text := pg_get_functiondef('public.driver_auto_approval_face_reserve_v1(uuid)'::regprocedure);
  a text := $a$  if v_day >= coalesce(s.auto_approval_luxand_max_checks_driver_day, 3) then$a$;
begin
  if position('driver_photo_quality_enabled_v1' in f) > 0 then return; end if;
  if length(f) - length(replace(f, a, '')) <> length(a) then raise exception 'driver_auto_approval_face_reserve_v1 cambió'; end if;
  execute replace(f, a, $n$  if v_day < 10 and public.driver_photo_quality_enabled_v1(p_driver) then
    select count(*) into v_day from public.driver_auto_approval_face_checks
      where driver_id = p_driver and created_at >= now() - interval '24 hours'
        and not (status = 'done' and liveness_live is true
                 and coalesce(liveness_score, 1) >= coalesce(s.auto_approval_face_liveness_min, 0.6)
                 and coalesce(similarity_score, 0) >= coalesce(s.auto_approval_face_similarity_min, 0.85));
  end if;
$n$ || a);
end $do$;
