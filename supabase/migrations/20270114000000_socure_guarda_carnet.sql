-- Al aprobar Socure el carnet queda guardado solo (RUT, vencimiento y fotos): el conductor no pasa por el formulario.
-- Solo al corregir o completar documentos ya enviados; en el registro nuevo sigue el asistente.

-- Guarda el resultado de Socure y, si fue aprobado y trae el RUT y las tres fotos, también el carnet, con las mismas
-- reglas que si lo enviara el conductor. Todo a la vez: cuando la app ve «aprobado», ya está guardado.
-- Si no se puede guardar, el resultado queda igual y el conductor lo termina en el formulario.
create or replace function public.socure_docv_finish_v1(p_check uuid, p_result jsonb, p_rut text default null)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  c public.socure_docv_checks; v_req public.driver_document_requirements%rowtype;
  v_claims text := current_setting('request.jwt.claims', true); v_sub text := current_setting('request.jwt.claim.sub', true);
  v_sent jsonb;
begin
  update public.socure_docv_checks set
    status = p_result->>'status', review_reason = p_result->>'review_reason', decision = p_result->>'decision',
    number_hmac = p_result->>'number_hmac',
    name_token_hashes = case when jsonb_typeof(p_result->'name_token_hashes') = 'array'
      then array(select jsonb_array_elements_text(p_result->'name_token_hashes')) end,
    document_expires_on = (p_result->>'document_expires_on')::date,
    photo_front_path = coalesce(p_result->>'photo_front_path', photo_front_path),
    photo_back_path = coalesce(p_result->>'photo_back_path', photo_back_path),
    photo_selfie_path = coalesce(p_result->>'photo_selfie_path', photo_selfie_path),
    number_match = null, number_match_sig = null, completed_at = coalesce(completed_at, now()), updated_at = now()
   where id = p_check returning * into c;
  if c.id is null then raise exception 'socure_check_not_found'; end if;

  if c.status <> 'accepted' or nullif(trim(coalesce(p_rut, '')), '') is null or c.photo_front_path is null
     or c.photo_back_path is null or c.photo_selfie_path is null
     or (public.socure_docv_current_v1(c.user_id)).id is distinct from c.id
     or not exists (select 1 from public.driver_documents d where d.driver_id = c.user_id)
     or exists (select 1 from public.driver_documents d
                 where d.driver_id = c.user_id and d.document_type = 'identity_card' and d.updated_at >= c.completed_at) then
    return false;
  end if;
  select r.* into v_req from public.driver_document_requirements r
    join public.driver_profiles p on p.id = c.user_id
   where r.active and public.driver_auto_approval_code_kind_v1(r.code) = 'identity'
     and (r.country_code is null or upper(r.country_code) = upper(p.country_code))
     and (r.zone_id is null or r.zone_id = p.zone_id)
   order by r.zone_id nulls last, r.country_code nulls last limit 1;
  if v_req.id is null then return false; end if;

  begin
    -- Actúa como el conductor solo para esta llamada: así valen los mismos controles y avisos de siempre.
    perform set_config('request.jwt.claim.sub', c.user_id::text, true);
    perform set_config('request.jwt.claims',
      jsonb_build_object('sub', c.user_id, 'role', 'authenticated')::text, true);
    v_sent := public.update_my_driver_documents_for_review(jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'requirement_id', v_req.id, 'document_type', v_req.code, 'document_number', trim(p_rut),
      'front_object_path', c.photo_front_path, 'back_object_path', c.photo_back_path,
      'selfie_object_path', c.photo_selfie_path, 'expires_at', c.document_expires_on))));
  exception when others then
    raise warning 'socure_docv_finish_v1 sqlstate %', sqlstate;
  end;
  perform set_config('request.jwt.claim.sub', coalesce(v_sub, ''), true);
  perform set_config('request.jwt.claims', coalesce(v_claims, ''), true);
  return coalesce((v_sent->>'submitted')::boolean, false);
end $$;
revoke all on function public.socure_docv_finish_v1(uuid, jsonb, text) from public, anon, authenticated;
grant execute on function public.socure_docv_finish_v1(uuid, jsonb, text) to service_role;

-- El estado dice si el carnet ya quedó guardado después de esta verificación.
create or replace function public.my_socure_docv_state_v1(p_zone uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_env text; c public.socure_docv_checks%rowtype; v_photos jsonb; v_status text;
begin
  if public.socure_docv_access_v1(auth.uid(), p_zone) is not null then
    return jsonb_build_object('available', false);
  end if;
  v_env := public.socure_docv_env_v1(auth.uid());
  select x.* into c from public.socure_docv_checks x
   where x.user_id = auth.uid() and x.environment = v_env and x.eval_id not like 'reserva-%'
   order by x.created_at desc limit 1;
  if v_env = 'production' and coalesce(c.status, 'error') = 'error'
     and public.socure_docv_within_budget_v1() is not true then
    return jsonb_build_object('available', false);
  end if;
  -- El carnet que envió después de esta verificación, si hay.
  select d.status into v_status from public.driver_documents d
    join public.driver_document_requirements r on r.id = d.requirement_id
   where d.driver_id = auth.uid() and d.updated_at >= c.completed_at
     and public.driver_auto_approval_code_kind_v1(r.code) = 'identity'
   order by d.updated_at desc limit 1;
  if not found and c.photo_front_path is not null and c.photo_back_path is not null and c.photo_selfie_path is not null
     and c.status in ('accepted', 'review', 'rejected') then
    v_photos := jsonb_build_object('front', c.photo_front_path, 'back', c.photo_back_path, 'selfie', c.photo_selfie_path,
      'expires_on', c.document_expires_on);
  end if;
  return jsonb_strip_nulls(jsonb_build_object('photos', v_photos,
           'saved', case when c.status = 'accepted' and v_status in ('pending', 'verified') then true end))
      || jsonb_build_object('available', true, 'status', c.status);
end $$;
revoke all on function public.my_socure_docv_state_v1(uuid) from public, anon;
grant execute on function public.my_socure_docv_state_v1(uuid) to authenticated, service_role;
