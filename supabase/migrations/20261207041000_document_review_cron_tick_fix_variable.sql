-- Corrige document_review_cron_tick_v1: la variable de bucle «j» chocaba con el alias «j» de las subconsultas
-- (record "j" is not assigned yet) y el disparo automático devolvía siempre 'error'.
create or replace function public.document_review_cron_tick_v1()
returns text
language plpgsql
security definer
set search_path = public, vault, net
as $$
declare
  s record; st record; jb record; v_token text; v_work boolean := false; v_id bigint; v_used integer; v_day integer;
begin
  select * into s from public.app_settings where id = true;
  if s is null then return 'no_settings'; end if;
  if not (coalesce(s.doc_review_shadow_enabled, false)
          or coalesce(s.auto_approval_shadow_enabled, false)
          or coalesce(s.auto_approval_real_enabled, false)) then
    return 'off';
  end if;

  select * into st from public.document_review_cron_state where id = true for update;
  if st.last_called_at is not null and st.last_called_at > now() - interval '3 minutes'
     and st.last_request_id is not null
     and not exists (select 1 from net._http_response r where r.id = st.last_request_id) then
    return 'in_flight';
  end if;

  if coalesce(s.doc_review_shadow_enabled, false) then
    if exists (select 1 from public.document_review_jobs q
               where q.status = 'running' and q.started_at < now() - interval '3 minutes'
                 and q.attempts >= coalesce(s.doc_review_max_attempts, 3)) then
      v_work := true;
    else
      select coalesce(sum(case when q.status = 'running' then 1 else q.calls_spent end), 0) into v_used
        from public.document_review_jobs q
        where q.created_at >= date_trunc('month', now()) or q.started_at >= date_trunc('month', now());
      if v_used + 1 <= coalesce(s.doc_review_monthly_cap, 300) then
        for jb in
          select * from public.document_review_jobs q
          where (q.status = 'pending' or (q.status = 'running' and q.started_at < now() - interval '3 minutes'))
            and q.attempts < coalesce(s.doc_review_max_attempts, 3) and q.next_attempt_at <= now()
          order by q.created_at limit 20
        loop
          if public.doc_review_access_v1(jb.driver_id) is not null then continue; end if;
          select coalesce(sum(case when q.status = 'running' then 1 else q.calls_spent end), 0) into v_day
            from public.document_review_jobs q
            where q.driver_id = jb.driver_id and q.started_at >= now() - interval '24 hours' and q.id <> jb.id;
          if v_day >= coalesce(s.doc_review_max_per_driver_day, 8) then continue; end if;
          v_work := true; exit;
        end loop;
      end if;
    end if;
  end if;

  if not v_work
     and (coalesce(s.auto_approval_shadow_enabled, false) or coalesce(s.auto_approval_real_enabled, false))
     and (st.last_called_at is null or st.last_called_at < now() - interval '10 minutes') then
    select exists (
      select 1 from public.driver_profiles dp
      join public.account_runtime_bindings b on b.user_id = dp.id and b.environment = 'preview'
      where dp.approval_status = 'pending'
        and public.driver_auto_approval_access_v1(dp.id) is null
        and not exists (select 1 from public.document_review_jobs q
                        where q.driver_id = dp.id and q.status in ('pending', 'running'))
        and (select max(q.finished_at) from public.document_review_jobs q where q.driver_id = dp.id)
              > now() - interval '30 minutes'
        and coalesce((select max(d.created_at) from public.driver_auto_approval_decisions d where d.driver_id = dp.id),
                     '-infinity'::timestamptz)
            < (select max(q.finished_at) from public.document_review_jobs q where q.driver_id = dp.id)
    ) into v_work;
  end if;

  if not v_work then return 'idle'; end if;

  select decrypted_secret into v_token from vault.decrypted_secrets where name = 'document_review_cron_token' limit 1;
  if v_token is null then return 'no_token'; end if;

  select net.http_post(
    url := 'https://zgpijrznvaskgcmauwxx.supabase.co/functions/v1/document-review-run',
    body := '{"cron":true}'::jsonb,
    headers := jsonb_build_object('Content-Type', 'application/json', 'Authorization', 'Bearer ' || v_token),
    timeout_milliseconds := 60000
  ) into v_id;
  update public.document_review_cron_state set last_request_id = v_id, last_called_at = now() where id = true;
  return 'called';
exception when others then
  raise warning 'document_review_cron_tick_v1 sqlstate %', sqlstate;
  return 'error';
end $$;
revoke all on function public.document_review_cron_tick_v1() from public, anon, authenticated;
grant execute on function public.document_review_cron_tick_v1() to service_role;
