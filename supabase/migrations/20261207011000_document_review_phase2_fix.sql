-- Corrección de document_review_finish_v1: agregar motivos con array_append (el literal solo fallaba al concatenar).
create or replace function public.document_review_finish_v1(p_job uuid, p_result jsonb)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare
  j public.document_review_jobs%rowtype;
  v_core text := nullif(p_result->>'core', '');
  v_country text := p_result->>'country';
  v_hmac text := nullif(left(p_result->>'number_hmac', 64), '');
  v_reasons text[] := '{}';
  v_linked uuid; v_count integer := 0; v_expired boolean := null; v_expiry date;
  v_read_type text := p_result->>'document_type';
  v_is_doc boolean := coalesce((p_result->>'is_identity_document')::boolean, false);
  v_read_kind text;
begin
  select * into j from public.document_review_jobs where id = p_job and status = 'running';
  if not found then return jsonb_build_object('ok', false); end if;

  if not v_is_doc then
    v_reasons := array['not_a_document'];
  else
    v_read_kind := case when v_read_type = 'licencia_conducir' then 'driver_license'
                        when v_read_type in ('cedula_identidad', 'cedula_extranjero') then 'identity_card' end;
    if v_read_kind is not null and v_read_kind <> j.kind then
      v_reasons := array_append(v_reasons, 'wrong_document_type');
    end if;
    if v_core is null or length(v_core) < 5 then
      v_reasons := array_append(v_reasons, 'unreadable');
    else
      -- Duplicado exacto del número: mismo tipo, otro conductor, mismo país (si se sabe).
      -- Se excluyen las cuentas que un revisor ya aprobó o marcó como «misma persona» para este conductor.
      with hits as (
        select d.driver_id, max(d.updated_at) as seen
        from public.driver_documents d
        left join public.driver_profiles op on op.id = d.driver_id
        where d.driver_id <> j.driver_id
          and d.document_type = j.kind
          and d.document_number is not null
          and v_core = any(public.document_number_keys_v1(d.document_number, v_country))
          and (op.country_code is null or v_country not in ('BO', 'CL') or op.country_code = v_country)
        group by d.driver_id
        union
        select c.driver_id, max(c.updated_at)
        from public.document_review_cases c
        where v_hmac is not null and c.number_hmac = v_hmac and c.kind = j.kind and c.driver_id <> j.driver_id
        group by c.driver_id
      ), open_hits as (
        select h.driver_id, h.seen from hits h
        where not exists (
          select 1 from public.document_review_cases r
          where r.driver_id = j.driver_id and r.kind = j.kind
            and r.status in ('approved', 'same_person') and r.linked_driver_id = h.driver_id)
      )
      select (array_agg(driver_id order by seen desc))[1], count(*) into v_linked, v_count from open_hits;
      if v_count > 0 then v_reasons := array_append(v_reasons, 'number_duplicate'); end if;
    end if;
    if p_result->>'matches_typed' in ('no_coincide', 'revisar') then v_reasons := array_append(v_reasons, 'number_mismatch'); end if;
    if p_result->>'name_matches' = 'false' then v_reasons := array_append(v_reasons, 'name_mismatch'); end if;
    begin
      v_expiry := nullif(p_result->>'expiry', '')::date;
    exception when others then v_expiry := null;
    end;
    if v_expiry is not null then
      v_expired := v_expiry < current_date;
      if v_expired then v_reasons := array_append(v_reasons, 'expired'); end if;
    end if;
  end if;

  update public.document_review_jobs set
    status = 'done', finished_at = now(), error = null,
    country = left(v_country, 10), read_document_type = left(v_read_type, 30),
    is_identity_document = v_is_doc,
    rut_valid = (p_result->>'rut_valid')::boolean,
    matches_typed = case when p_result->>'matches_typed' in ('coincide', 'revisar', 'no_coincide', 'sin_tecleado')
                         then p_result->>'matches_typed' end,
    name_matches = (p_result->>'name_matches')::boolean,
    expired = v_expired,
    confidence = case when jsonb_typeof(p_result->'confidence') = 'object' then p_result->'confidence' end,
    number_hmac = v_hmac,
    model = left(p_result->>'model', 60),
    estimated_cost_usd = coalesce((p_result->>'estimated_cost_usd')::numeric, 0),
    latency_ms = (p_result->>'latency_ms')::integer,
    input_tokens = (p_result->>'input_tokens')::integer,
    output_tokens = (p_result->>'output_tokens')::integer,
    calls_spent = j.calls_spent + coalesce((p_result->>'calls_spent')::integer, 1)
  where id = p_job;

  perform public.document_review_upsert_case_v1(
    p_job, v_reasons, v_linked, v_count, v_country, v_hmac, p_result->'confidence');
  return jsonb_build_object('ok', true, 'reasons', to_jsonb(v_reasons), 'duplicates', v_count);
end $$;
revoke all on function public.document_review_finish_v1(uuid, jsonb) from public, anon, authenticated;
grant execute on function public.document_review_finish_v1(uuid, jsonb) to service_role;
