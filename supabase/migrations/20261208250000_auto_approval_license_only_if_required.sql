-- La evaluación automática exigía siempre el documento de licencia, aunque el requisito de licencia
-- esté desactivado para el país/zona del conductor (Bolivia). Ahora solo lo exige si existe un requisito
-- de licencia activo y obligatorio para ese país/zona.
-- Aplicada en la base como `auto_approval_license_only_if_required`.
do $mig$
declare
  v_def text;
  v_old constant text := 'if v_lic.id is null then v_missing := array_append(v_missing, ''license_document'');';
  v_new constant text := 'if v_lic.id is null then
    if exists (select 1 from public.driver_document_requirements q
               where q.active and q.required and public.driver_auto_approval_code_kind_v1(q.code) = ''license''
                 and (q.country_code is null or upper(q.country_code) = upper(coalesce(v_prof.country_code, '''')))
                 and (q.zone_id is null or q.zone_id = v_prof.zone_id)) then
      v_missing := array_append(v_missing, ''license_document'');
    end if;';
begin
  v_def := pg_get_functiondef('public.driver_auto_approval_evaluate_v1(uuid,boolean)'::regprocedure);
  if position(v_old in v_def) = 0 then raise exception 'texto esperado no encontrado'; end if;
  execute replace(v_def, v_old, v_new);
end
$mig$;
