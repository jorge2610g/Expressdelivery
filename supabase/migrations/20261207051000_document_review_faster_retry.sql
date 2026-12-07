-- Reintento más corto cuando el lector falla (p. ej. por lentitud): 1 minuto tras el primer intento y 3 tras el segundo
-- (antes 15 y 60). Los topes de intentos y de gasto no cambian.
create or replace function public.document_review_fail_v1(p_job uuid, p_error text, p_calls_spent integer default 0)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare j public.document_review_jobs%rowtype; s record; v_max integer; v_final boolean;
begin
  select * into j from public.document_review_jobs where id = p_job and status = 'running';
  if not found then return jsonb_build_object('ok', false); end if;
  select * into s from public.app_settings where id = true;
  v_max := coalesce(s.doc_review_max_attempts, 3);
  v_final := j.attempts >= v_max;
  update public.document_review_jobs set
    status = case when v_final then 'error' else 'pending' end,
    error = left(p_error, 60),
    finished_at = case when v_final then now() end,
    next_attempt_at = now() + make_interval(mins => case j.attempts when 1 then 1 else 3 end),
    calls_spent = j.calls_spent + greatest(coalesce(p_calls_spent, 0), 0)
  where id = p_job;
  if v_final then
    perform public.document_review_upsert_case_v1(p_job, array['unreadable'], null, 0, null, null, null);
  end if;
  return jsonb_build_object('ok', true, 'final', v_final);
end $$;
