-- Aprobación automática: si lo único que falla es que el número del carnet o licencia no
-- coincide con el escrito, el caso pasa a revisión manual en lugar de pedir que el conductor
-- suba otra vez. Así no gasta uno de sus 3 intentos ni recibe un aviso por un error que
-- puede ser del lector (carnets con el número tenue). Cualquier otro motivo sigue igual.
do $mig$
declare
  v_def text;
  v_old constant text := 'where r in (''open_blocking_case'', ''duplicate_image'', ''face_same_image'', ''approval_failed'', ''country_missing'')';
  v_new constant text := 'where r in (''open_blocking_case'', ''duplicate_image'', ''face_same_image'', ''approval_failed'', ''country_missing'')
                        or (r like ''%\_number\_mismatch'' and v_reasons <@ array[''identity_number_mismatch'', ''license_number_mismatch'']::text[])';
begin
  v_def := pg_get_functiondef('public.driver_auto_approval_evaluate_v1(uuid,boolean)'::regprocedure);
  if position(v_old in v_def) = 0 then
    raise exception 'texto esperado no encontrado';
  end if;
  execute replace(v_def, v_old, v_new);
end
$mig$;
