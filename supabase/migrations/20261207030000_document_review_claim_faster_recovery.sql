-- Recuperación más rápida de lecturas atascadas. Si la función muere a mitad de una lectura (límite de
-- recursos), el trabajo queda «running». Antes se reclamaba a los 5 minutos; ahora a los 3 (una lectura
-- viva dura segundos: dos llamadas al lector de 30 s como máximo cada una, así que 3 minutos no la pisa). Se reintenta hasta
-- doc_review_max_attempts y, al agotarse, el caso pasa a revisión manual («unreadable»); nunca se
-- aprueba ni se rechaza solo. Única diferencia con la versión anterior: 5 -> 3 minutos.
create or replace function public.document_review_claim_v1(p_driver uuid, p_limit integer default 2)
returns jsonb
language plpgsql security definer set search_path to 'public' as $function$
declare
  s record; j record; v_used integer; v_day integer; v_out jsonb := '[]'::jsonb; v_taken integer := 0;
  v_name text; v_ct text; v_typed record; v_capped boolean := false;
begin
  perform pg_advisory_xact_lock(hashtext('document_review_claim'));
  select * into s from public.app_settings where id = true;
  select coalesce(sum(case when status = 'running' then 1 else calls_spent end), 0)
    into v_used from public.document_review_jobs where created_at >= date_trunc('month', now())
      or started_at >= date_trunc('month', now());
  for j in
    select * from public.document_review_jobs
    where status = 'running' and started_at < now() - interval '3 minutes'
      and attempts >= coalesce(s.doc_review_max_attempts, 3)
    for update skip locked
  loop
    update public.document_review_jobs set status = 'error', error = 'abandoned', finished_at = now() where id = j.id;
    perform public.document_review_upsert_case_v1(j.id, array['unreadable'], null, 0, null, null, null);
  end loop;
  for j in
    select * from public.document_review_jobs
    where (status = 'pending' or (status = 'running' and started_at < now() - interval '3 minutes'))
      and attempts < coalesce(s.doc_review_max_attempts, 3)
      and next_attempt_at <= now()
      and (p_driver is null or driver_id = p_driver)
    order by created_at
    limit greatest(1, least(coalesce(p_limit, 2), 10))
    for update skip locked
  loop
    if public.doc_review_access_v1(j.driver_id) is not null then continue; end if;
    if v_used + v_taken + 1 > coalesce(s.doc_review_monthly_cap, 300) then v_capped := true; exit; end if;
    select coalesce(sum(case when status = 'running' then 1 else calls_spent end), 0) into v_day
      from public.document_review_jobs
      where driver_id = j.driver_id and started_at >= now() - interval '24 hours' and id <> j.id;
    if v_day >= coalesce(s.doc_review_max_per_driver_day, 8) then continue; end if;

    select d.document_number, d.expires_at, d.front_object_path, d.back_object_path into v_typed
      from public.driver_documents d where d.id = j.document_id;
    if v_typed.front_object_path is null then
      update public.document_review_jobs set status = 'error', error = 'missing_photos', finished_at = now()
        where id = j.id;
      continue;
    end if;
    select nullif(trim(full_name), '') into v_name from public.users where id = j.driver_id;
    select card_type into v_ct from public.document_review_card_types where driver_id = j.driver_id;
    update public.document_review_jobs
      set status = 'running', attempts = attempts + 1, started_at = now()
      where id = j.id;
    v_taken := v_taken + 1;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'job_id', j.id, 'driver_id', j.driver_id, 'kind', j.kind, 'front_path', v_typed.front_object_path,
      'back_path', case when j.kind = 'identity_card' and v_typed.back_object_path is distinct from v_typed.front_object_path then v_typed.back_object_path end,
      'card_type', case when j.kind = 'identity_card' then v_ct end,
      'typed_number', v_typed.document_number, 'typed_expires_at', v_typed.expires_at, 'full_name', v_name));
  end loop;
  return jsonb_build_object('jobs', v_out, 'capped', v_capped);
end $function$;
