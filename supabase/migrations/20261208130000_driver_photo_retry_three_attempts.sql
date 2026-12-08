-- Aprobación automática de conductores: hasta 3 intentos con las fotos antes de la revisión manual.
-- Antes solo había una segunda oportunidad y solo si fallaba la prueba de vida; un parecido bajo con el carné
-- (face_low_similarity) o no encontrar la cara iba directo a revisión manual. Ahora cualquier fallo de las fotos
-- (prueba de vida, parecido o cara no encontrada) da hasta 3 intentos con aviso genérico; al cuarto fallo pasa a
-- revisión manual como hoy. No hay interruptor nuevo.

CREATE OR REPLACE FUNCTION public.driver_auto_approval_evaluate_v1(p_driver uuid, p_face_unavailable boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  s record; v_mode text; v_prof public.driver_profiles%rowtype;
  v_reasons text[] := '{}'; v_missing text[] := '{}'; v_scores jsonb := '{}'::jsonb;
  v_idd public.driver_documents%rowtype; v_lic public.driver_documents%rowtype;
  v_ri jsonb; v_rl jsonb; v_ph jsonb; v_face public.driver_auto_approval_face_checks%rowtype;
  v_sig text; v_decision text; v_dec_id uuid; v_existing public.driver_auto_approval_decisions%rowtype;
  v_a text[]; v_b text[]; v_common integer; v_ratio numeric; v_case_ids uuid[] := '{}';
  rq record; v_others text := ''; v_my_etags text[]; v_err text; v_final text;
  v_prior_retries integer := 0; v_env text;
begin
  perform pg_advisory_xact_lock(hashtext('driver_auto_approval'), hashtext(p_driver::text));
  v_mode := public.driver_auto_approval_mode_v1(p_driver);
  if v_mode is null then return jsonb_build_object('ok', true, 'status', 'not_enabled'); end if;
  select * into s from public.app_settings where id = true;
  select * into v_prof from public.driver_profiles where id = p_driver for update;
  if not found or v_prof.approval_status is distinct from 'pending' then
    return jsonb_build_object('ok', true, 'status', 'not_pending', 'mode', v_mode);
  end if;
  if nullif(trim(coalesce(v_prof.country_code, '')), '') is null then v_reasons := array_append(v_reasons, 'country_missing'); end if;

  select x.* into v_idd from public.driver_documents x join public.driver_document_requirements r on r.id = x.requirement_id
    where x.driver_id = p_driver and public.driver_auto_approval_code_kind_v1(r.code) = 'identity'
    order by x.updated_at desc nulls last limit 1 for update of x;
  select x.* into v_lic from public.driver_documents x join public.driver_document_requirements r on r.id = x.requirement_id
    where x.driver_id = p_driver and public.driver_auto_approval_code_kind_v1(r.code) = 'license'
    order by x.updated_at desc nulls last limit 1 for update of x;

  if v_idd.id is null then v_missing := array_append(v_missing, 'identity_document');
  else
    v_ri := public.driver_auto_approval_read_check_v1(v_idd.id, 'identity_card');
    v_reasons := v_reasons || coalesce(array(select jsonb_array_elements_text(v_ri->'reasons')), '{}');
    v_missing := v_missing || coalesce(array(select jsonb_array_elements_text(v_ri->'missing')), '{}');
  end if;
  if v_lic.id is null then v_missing := array_append(v_missing, 'license_document');
  else
    v_rl := public.driver_auto_approval_read_check_v1(v_lic.id, 'driver_license');
    v_reasons := v_reasons || coalesce(array(select jsonb_array_elements_text(v_rl->'reasons')), '{}');
    v_missing := v_missing || coalesce(array(select jsonb_array_elements_text(v_rl->'missing')), '{}');
  end if;
  v_scores := jsonb_build_object(
    'identity_min_confidence', v_ri->'min_confidence', 'license_min_confidence', v_rl->'min_confidence');

  if v_ri ? 'hashes' and v_rl ? 'hashes' and (v_ri->'reasons') = '[]'::jsonb and (v_rl->'reasons') = '[]'::jsonb then
    select coalesce(array(select jsonb_array_elements_text(v_ri->'hashes')), '{}'),
           coalesce(array(select jsonb_array_elements_text(v_rl->'hashes')), '{}') into v_a, v_b;
    if coalesce(array_length(v_a, 1), 0) = 0 or coalesce(array_length(v_b, 1), 0) = 0 then
      v_reasons := array_append(v_reasons, 'names_unreadable');
    else
      select count(*) into v_common from unnest(v_a) x where x = any(v_b);
      v_ratio := v_common::numeric / least(array_length(v_a, 1), array_length(v_b, 1));
      v_scores := v_scores || jsonb_build_object('name_common_words', v_common, 'name_ratio', round(v_ratio, 2));
      if v_common < coalesce(s.auto_approval_name_min_common, 3) or v_ratio < coalesce(s.auto_approval_name_min_ratio, 0.8) then
        v_reasons := array_append(v_reasons, 'names_differ');
      end if;
    end if;
  end if;

  for rq in
    select q.id, q.code, q.require_number, q.require_front, q.require_back, q.require_selfie
    from public.driver_document_requirements q
    where q.active and q.required
      and (q.country_code is null or upper(q.country_code) = upper(coalesce(v_prof.country_code, '')))
      and (q.zone_id is null or q.zone_id = v_prof.zone_id)
      and public.driver_auto_approval_code_kind_v1(q.code) = 'other'
  loop
    if not exists (select 1 from public.driver_documents o
                   where o.driver_id = p_driver and o.requirement_id = rq.id
                     and (not rq.require_number or nullif(trim(coalesce(o.document_number, '')), '') is not null)
                     and (not rq.require_front or nullif(trim(coalesce(o.front_object_path, '')), '') is not null)
                     and (not rq.require_back or nullif(trim(coalesce(o.back_object_path, '')), '') is not null)
                     and (not rq.require_selfie or nullif(trim(coalesce(o.selfie_object_path, '')), '') is not null)) then
      v_missing := array_append(v_missing, 'document_' || lower(rq.code));
    end if;
  end loop;

  select coalesce(array_agg(c.id), '{}') into v_case_ids from public.document_review_cases c
    where c.driver_id = p_driver and c.blocks_online and c.status in ('pending', 'rejected');
  if array_length(v_case_ids, 1) > 0 then v_reasons := array_append(v_reasons, 'open_blocking_case'); end if;

  v_ph := public.driver_auto_approval_photos_v1(p_driver);
  if v_ph->>'profile_path' is null then v_missing := array_append(v_missing, 'profile_photo'); end if;
  if v_ph->>'profile_etag' is not null and v_ph->>'front_etag' is not null then
    if v_ph->>'profile_etag' = v_ph->>'front_etag' then v_reasons := array_append(v_reasons, 'face_same_image'); end if;
    v_my_etags := array[v_ph->>'profile_etag', v_ph->>'front_etag'];
    if exists (
      select 1 from storage.objects so
      join (select profile_photo_path as p from public.driver_profiles where id <> p_driver and profile_photo_path is not null
            union all select front_object_path from public.driver_documents where driver_id <> p_driver
            union all select back_object_path from public.driver_documents where driver_id <> p_driver
            union all select selfie_object_path from public.driver_documents where driver_id <> p_driver) x on x.p = so.name
      where so.bucket_id = 'driver-onboarding' and so.metadata->>'eTag' = any(v_my_etags)) then
      v_reasons := array_append(v_reasons, 'duplicate_image');
    end if;
  end if;

  if array_length(v_reasons, 1) is null and array_length(v_missing, 1) is null then
    if v_ph->>'sig' is null then
      v_reasons := array_append(v_reasons, 'face_unavailable');
    else
      select * into v_face from public.driver_auto_approval_face_checks
        where driver_id = p_driver and photos_signature = v_ph->>'sig' and status = 'done'
        order by created_at desc limit 1;
      if not found then
        if p_face_unavailable then v_reasons := array_append(v_reasons, 'face_unavailable');
        else return jsonb_build_object('ok', true, 'status', 'needs_face', 'mode', v_mode); end if;
      else
        v_scores := v_scores || jsonb_build_object('face_similarity', v_face.similarity_score,
          'face_liveness', v_face.liveness_score, 'face_is_live', v_face.liveness_live);
        if v_face.document_face_found is false then v_reasons := array_append(v_reasons, 'face_no_face_in_document');
        elsif v_face.similarity_score is null or v_face.liveness_live is null then v_reasons := array_append(v_reasons, 'face_unavailable');
        else
          if v_face.liveness_live is not true or coalesce(v_face.liveness_score, 1) < coalesce(s.auto_approval_face_liveness_min, 0.6) then
            v_reasons := array_append(v_reasons, 'face_not_live');
          end if;
          if v_face.similarity_score < coalesce(s.auto_approval_face_similarity_min, 0.85) then
            v_reasons := array_append(v_reasons, 'face_low_similarity');
          end if;
        end if;
      end if;
    end if;
  end if;

  v_reasons := (select coalesce(array_agg(distinct x order by x), '{}') from unnest(v_reasons) x);
  if array_length(v_reasons, 1) is null and array_length(v_missing, 1) is not null then
    return jsonb_build_object('ok', true, 'status', 'pending_data', 'mode', v_mode, 'missing', to_jsonb(v_missing));
  end if;

  select coalesce(string_agg(coalesce(o.requirement_id::text, '') || ':' || coalesce(o.front_object_path, '') || ':' ||
           coalesce(o.back_object_path, '') || ':' || coalesce(o.selfie_object_path, '') || ':' ||
           coalesce(o.document_number, '') || ':' || coalesce(o.expires_at::text, ''), '|' order by o.id), '')
    into v_others from public.driver_documents o where o.driver_id = p_driver;
  v_sig := md5(v_others || '#' || coalesce(v_ph->>'sig', coalesce(v_prof.profile_photo_path, '')));

  v_decision := case when array_length(v_reasons, 1) is null then (case v_mode when 'real' then 'approved' else 'would_approve' end)
                     else 'manual_review' end;
  v_scores := v_scores || jsonb_build_object('face_check_id', v_face.id);

  -- Segunda oportunidad: solo en modo real, con la prueba facial ya respondida (no por un fallo técnico), cuando lo
  -- único que falla es el reconocimiento de una persona o de una cara, y solo si antes no se pidió ya otra foto distinta.
  if v_decision = 'manual_review' and v_mode = 'real' and v_face.id is not null
     and array_length(v_missing, 1) is null
     and v_reasons <@ array['face_unavailable', 'face_not_live', 'face_low_similarity', 'face_no_face_in_document']::text[] then
    select count(*) into v_prior_retries from public.driver_auto_approval_decisions d
      where d.driver_id = p_driver and d.mode = v_mode and d.decision = 'photo_retry'
        and d.evidence_signature <> v_sig and d.human_outcome is null
        and d.created_at > coalesce((select max(a.created_at) from public.driver_auto_approval_decisions a
                                     where a.driver_id = p_driver and a.decision = 'approved'), '-infinity'::timestamptz);
    if v_prior_retries < 3 then v_decision := 'photo_retry'; end if;
  end if;

  select * into v_existing from public.driver_auto_approval_decisions
    where driver_id = p_driver and evidence_signature = v_sig and mode = v_mode for update;
  if found and v_existing.decision = 'approved' then
    return jsonb_build_object('ok', true, 'status', 'decided', 'mode', v_mode, 'decision', 'approved',
                              'decision_id', v_existing.id, 'reasons', '[]'::jsonb);
  end if;
  if found and v_decision <> 'approved' and v_existing.decision = v_decision and v_existing.reasons = v_reasons then
    return jsonb_build_object('ok', true, 'status', 'decided', 'mode', v_mode, 'decision', v_existing.decision,
                              'decision_id', v_existing.id, 'reasons', to_jsonb(v_existing.reasons));
  end if;
  if found and v_existing.human_outcome is not null then
    return jsonb_build_object('ok', true, 'status', 'decided', 'mode', v_mode, 'decision', v_existing.decision,
                              'decision_id', v_existing.id, 'reasons', to_jsonb(v_existing.reasons));
  end if;

  if found then
    update public.driver_auto_approval_decisions set
      decision = case when v_decision = 'approved' then 'manual_review' else v_decision end,
      reasons = v_reasons, scores = v_scores, case_ids = v_case_ids,
      identity_job_id = nullif(v_ri->>'job_id', '')::uuid, license_job_id = nullif(v_rl->>'job_id', '')::uuid,
      face_check_id = v_face.id, revisions = revisions + 1, updated_at = now()
     where id = v_existing.id returning id into v_dec_id;
  else
    insert into public.driver_auto_approval_decisions(driver_id, mode, decision, reasons, scores, evidence_signature,
        identity_job_id, license_job_id, face_check_id, case_ids)
    values (p_driver, v_mode, case when v_decision = 'approved' then 'manual_review' else v_decision end,
        v_reasons, v_scores, v_sig, nullif(v_ri->>'job_id', '')::uuid, nullif(v_rl->>'job_id', '')::uuid,
        v_face.id, v_case_ids)
    returning id into v_dec_id;
  end if;
  v_final := case when v_decision = 'approved' then 'manual_review' else v_decision end;

  if v_decision = 'photo_retry' then
    -- Un solo aviso por decisión. Motivo genérico (no se explica qué detectó el sistema).
    select coalesce((select b.environment from public.account_runtime_bindings b where b.user_id = p_driver limit 1), 'production')
      into v_env;
    if not exists (select 1 from public.notifications n
                   where n.user_id = p_driver and n.type = 'driver_photo_retry'
                     and n.metadata->>'decision_id' = v_dec_id::text) then
      insert into public.notifications(user_id, title, body, type, channel, metadata)
      values (p_driver, 'Vuelve a cargar tus fotos',
              'No pudimos verificar tu identidad con las fotos. Entra a Mis documentos y súbelas de nuevo con buena luz, de frente y sin reflejos. Te quedan ' || (3 - v_prior_retries - 1) || ' intentos antes de pasar a revisión.',
              'driver_photo_retry', v_env, jsonb_build_object('decision_id', v_dec_id));
    end if;
  end if;

  if v_decision = 'approved' then
    begin
      perform public.driver_auto_approval_apply_v1(p_driver, v_dec_id);
      update public.driver_auto_approval_decisions set decision = 'approved', updated_at = now() where id = v_dec_id;
      v_final := 'approved';
    exception when others then
      get stacked diagnostics v_err = message_text;
      update public.driver_auto_approval_decisions
         set decision = 'manual_review', reasons = array['approval_failed'],
             scores = scores || jsonb_build_object('error', left(v_err, 120)), updated_at = now()
       where id = v_dec_id;
      v_reasons := array['approval_failed'];
    end;
  end if;

  return jsonb_build_object('ok', true, 'status', 'decided', 'mode', v_mode, 'decision', v_final,
                            'decision_id', v_dec_id, 'reasons', to_jsonb(v_reasons));
end $function$;

revoke all on function public.driver_auto_approval_evaluate_v1(uuid, boolean) from public, anon, authenticated;
grant execute on function public.driver_auto_approval_evaluate_v1(uuid, boolean) to service_role;
