-- Aprobacion automatica de conductores: hasta 3 intentos tambien con los DOCUMENTOS (carnet / licencia)
-- antes de pasar a revision manual. Antes cualquier problema de lectura del carnet iba directo a revision.
-- Sigue sin mandar a reintento lo que necesita a una persona: numero repetido en otra cuenta, caso abierto,
-- imagen duplicada o fallo del sistema. Al cuarto fallo pasa a revision manual (el panel la muestra).
-- No hay interruptor nuevo: depende de la aprobacion automatica en modo real (apagada en produccion).
alter table public.driver_auto_approval_decisions drop constraint if exists driver_auto_approval_decisions_decision_check;
alter table public.driver_auto_approval_decisions add constraint driver_auto_approval_decisions_decision_check
  check (decision = any (array['would_approve','manual_review','approved','photo_retry','document_retry']));

create or replace function pg_temp.patch_fn(p_sig text, p_old text, p_new text)
returns void language plpgsql as $$
declare v_def text;
begin
  select pg_get_functiondef(p_sig::regprocedure) into v_def;
  if position(p_old in v_def) = 0 then
    raise exception 'No se encontro el texto a cambiar en %: %', p_sig, p_old;
  end if;
  execute replace(v_def, p_old, p_new);
end $$;

select pg_temp.patch_fn('public.driver_auto_approval_evaluate_v1(uuid,boolean)',
  'v_prior_retries integer := 0; v_env text;',
  'v_prior_retries integer := 0; v_env text; v_prior_docs integer := 0;');

select pg_temp.patch_fn('public.driver_auto_approval_evaluate_v1(uuid,boolean)',
  E'  select * into v_existing from public.driver_auto_approval_decisions\n    where driver_id = p_driver and evidence_signature = v_sig and mode = v_mode for update;',
  E'  -- Reintento de documentos: hasta 3 veces, solo en modo real y solo con motivos que el conductor puede corregir.\n'
  '  if v_decision = ''manual_review'' and v_mode = ''real'' and v_face.id is null\n'
  '     and array_length(v_reasons, 1) is not null and array_length(v_missing, 1) is null\n'
  '     and not exists (select 1 from unnest(v_reasons) r\n'
  '                     where r in (''open_blocking_case'', ''duplicate_image'', ''face_same_image'', ''approval_failed'', ''country_missing'')\n'
  '                        or right(r, 17) = ''_number_duplicate'') then\n'
  '    select count(*) into v_prior_docs from public.driver_auto_approval_decisions d\n'
  '      where d.driver_id = p_driver and d.mode = v_mode and d.decision = ''document_retry''\n'
  '        and d.evidence_signature <> v_sig and d.human_outcome is null\n'
  '        and d.created_at > coalesce((select max(a.created_at) from public.driver_auto_approval_decisions a\n'
  '                                     where a.driver_id = p_driver and a.decision = ''approved''), ''-infinity''::timestamptz);\n'
  '    if v_prior_docs < 3 then v_decision := ''document_retry''; end if;\n'
  '  end if;\n\n'
  '  select * into v_existing from public.driver_auto_approval_decisions\n    where driver_id = p_driver and evidence_signature = v_sig and mode = v_mode for update;');

select pg_temp.patch_fn('public.driver_auto_approval_evaluate_v1(uuid,boolean)',
  E'  v_final := case when v_decision = ''approved'' then ''manual_review'' else v_decision end;\n',
  E'  v_final := case when v_decision = ''approved'' then ''manual_review'' else v_decision end;\n\n'
  '  if v_decision = ''document_retry'' then\n'
  '    select coalesce((select b.environment from public.account_runtime_bindings b where b.user_id = p_driver limit 1), ''production'')\n'
  '      into v_env;\n'
  '    if not exists (select 1 from public.notifications n\n'
  '                   where n.user_id = p_driver and n.type = ''driver_document_retry''\n'
  '                     and n.metadata->>''decision_id'' = v_dec_id::text) then\n'
  '      insert into public.notifications(user_id, title, body, type, channel, metadata)\n'
  '      values (p_driver, ''Vuelve a subir tus documentos'',\n'
  '              ''No pudimos leer bien tus documentos. Entra a Mis documentos y súbelos de nuevo con buena luz, completos, de frente y sin reflejos. Te quedan '' || (3 - v_prior_docs - 1) || '' intentos antes de pasar a revisión.'',\n'
  '              ''driver_document_retry'', v_env, jsonb_build_object(''decision_id'', v_dec_id));\n'
  '    end if;\n'
  '  end if;\n');
