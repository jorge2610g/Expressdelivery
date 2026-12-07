-- Disparo automático de la lectura de documentos y de la aprobación automática (sin pulsar nada en el panel).
-- Un trabajo programado (pg_cron, cada minuto) mira en SQL si hay trabajo de verdad y, solo entonces, llama
-- con pg_net a la Edge `document-review-run` con un secreto propio guardado en Vault (se genera aquí dentro,
-- no sale de la base ni está en Git). La Edge procesa pocos trabajos y luego pide la evaluación.
-- NO crea interruptores: respeta doc_review_shadow_enabled, auto_approval_shadow_enabled y
-- auto_approval_real_enabled, y los topes de document_review_claim_v1 (mensual, por conductor, intentos,
-- doc_review_access_v1: Producción sigue apagada). No toca el estado de ningún interruptor.

create extension if not exists pg_net;

-- 1) Secreto propio del disparador (aleatorio, solo en Vault).
do $$
begin
  if not exists (select 1 from vault.secrets where name = 'document_review_cron_token') then
    perform vault.create_secret(
      replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
      'document_review_cron_token',
      'Secreto del trabajo programado que dispara document-review-run');
  end if;
end $$;

-- 2) Estado mínimo para no apilar llamadas.
create table if not exists public.document_review_cron_state (
  id boolean primary key default true check (id),
  last_request_id bigint,
  last_called_at timestamptz
);
alter table public.document_review_cron_state enable row level security;
revoke all on public.document_review_cron_state from public, anon, authenticated;
insert into public.document_review_cron_state (id) values (true) on conflict (id) do nothing;

-- 3) La Edge pregunta aquí si el secreto recibido es el correcto (se comparan huellas SHA-256).
create or replace function public.document_review_cron_token_ok_v1(p_token text)
returns boolean
language plpgsql
stable
security definer
set search_path = public, vault
as $$
declare v_secret text;
begin
  if p_token is null or length(p_token) < 32 or length(p_token) > 200 then return false; end if;
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'document_review_cron_token' limit 1;
  if v_secret is null then return false; end if;
  return sha256(convert_to(p_token, 'utf8')) = sha256(convert_to(v_secret, 'utf8'));
end $$;
revoke all on function public.document_review_cron_token_ok_v1(text) from public, anon, authenticated;
grant execute on function public.document_review_cron_token_ok_v1(text) to service_role;

-- 4) El disparo: solo llama si hay algo que hacer y no hay una llamada anterior en curso.
create or replace function public.document_review_cron_tick_v1()
returns text
language plpgsql
security definer
set search_path = public, vault, net
as $$
declare
  s record; st record; j record; v_token text; v_work boolean := false; v_id bigint; v_used integer; v_day integer;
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

  -- Lectura pendiente: solo cuenta si la función podría avanzar (mismos topes que document_review_claim_v1).
  if coalesce(s.doc_review_shadow_enabled, false) then
    if exists (select 1 from public.document_review_jobs j
               where j.status = 'running' and j.started_at < now() - interval '3 minutes'
                 and j.attempts >= coalesce(s.doc_review_max_attempts, 3)) then
      v_work := true; -- cierra como «abandonado» los trabajos que agotaron sus intentos
    else
      select coalesce(sum(case when status = 'running' then 1 else calls_spent end), 0) into v_used
        from public.document_review_jobs
        where created_at >= date_trunc('month', now()) or started_at >= date_trunc('month', now());
      if v_used + 1 <= coalesce(s.doc_review_monthly_cap, 300) then
        for j in
          select * from public.document_review_jobs
          where (status = 'pending' or (status = 'running' and started_at < now() - interval '3 minutes'))
            and attempts < coalesce(s.doc_review_max_attempts, 3) and next_attempt_at <= now()
          order by created_at limit 20
        loop
          if public.doc_review_access_v1(j.driver_id) is not null then continue; end if;
          select coalesce(sum(case when status = 'running' then 1 else calls_spent end), 0) into v_day
            from public.document_review_jobs
            where driver_id = j.driver_id and started_at >= now() - interval '24 hours' and id <> j.id;
          if v_day >= coalesce(s.doc_review_max_per_driver_day, 8) then continue; end if;
          v_work := true; exit;
        end loop;
      end if;
    end if;
  end if;

  -- Solo evaluación (la lectura ya terminó, p. ej. la función murió antes de pedirla): como mucho una vez cada
  -- 10 minutos y solo durante 30 minutos después de terminar la lectura. La evaluación no siempre deja una
  -- decisión (faltan datos), por eso no se puede usar «decisión nueva» como señal de trabajo hecho.
  if not v_work
     and (coalesce(s.auto_approval_shadow_enabled, false) or coalesce(s.auto_approval_real_enabled, false))
     and (st.last_called_at is null or st.last_called_at < now() - interval '10 minutes') then
    select exists (
      select 1 from public.driver_profiles dp
      join public.account_runtime_bindings b on b.user_id = dp.id and b.environment = 'preview'
      where dp.approval_status = 'pending'
        and public.driver_auto_approval_access_v1(dp.id) is null
        and not exists (select 1 from public.document_review_jobs j
                        where j.driver_id = dp.id and j.status in ('pending', 'running'))
        and (select max(j.finished_at) from public.document_review_jobs j where j.driver_id = dp.id)
              > now() - interval '30 minutes'
        and coalesce((select max(q.created_at) from public.driver_auto_approval_decisions q where q.driver_id = dp.id),
                     '-infinity'::timestamptz)
            < (select max(j.finished_at) from public.document_review_jobs j where j.driver_id = dp.id)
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

-- 5) Cada minuto (idempotente).
do $$
begin
  perform cron.unschedule('document-review-auto-trigger') where exists (select 1 from cron.job where jobname = 'document-review-auto-trigger');
  perform cron.schedule('document-review-auto-trigger', '* * * * *', 'select public.document_review_cron_tick_v1();');
end $$;
