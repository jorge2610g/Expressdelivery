-- Foto, carnet y licencia renovados: la verificación automática corre sola (pedido del propietario).
-- No crea interruptores ni cambia límites. Con la aprobación automática apagada en la ciudad sigue la
-- revisión manual. Nada se aprueba con menos comprobaciones que antes:
--   * con un servicio en curso no se puede cambiar la foto ni los documentos;
--   * un conductor suspendido sigue suspendido y uno rechazado vuelve a revisión de una persona;
--   * si faltan lecturas de documentos vigentes (conductores aprobados a mano) se ponen en cola.

alter table public.driver_profiles
  add column if not exists manual_review_required boolean not null default false,
  add column if not exists renewal_requested_at timestamptz;

-- SECURITY INVOKER a propósito: current_user distingue una escritura directa de la app de una RPC.
create or replace function public.trg_driver_manual_review_guard()
returns trigger
language plpgsql
set search_path to 'public'
as $$
begin
  if current_user in ('authenticated', 'anon') then
    new.manual_review_required := old.manual_review_required;
    new.renewal_requested_at := old.renewal_requested_at;
  end if;
  if new.approval_status is distinct from old.approval_status then
    if old.approval_status = 'suspended' and auth.uid() = new.id then
      new.approval_status := 'suspended';
      new.online_status := 'offline';
    elsif old.approval_status = 'rejected' and new.approval_status = 'pending' and auth.uid() = new.id then
      new.manual_review_required := true;
    elsif new.approval_status = 'approved' then
      new.manual_review_required := false;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists a2_driver_manual_review_guard on public.driver_profiles;
create trigger a2_driver_manual_review_guard
  before update on public.driver_profiles
  for each row execute function public.trg_driver_manual_review_guard();

create or replace function public.driver_has_active_service_v1(p_driver uuid)
returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (select 1 from public.trips t
                 where t.driver_id = p_driver
                   and t.status in ('driver_assigned', 'driver_arriving', 'driver_waiting', 'in_progress', 'emergency'))
      or exists (select 1 from public.delivery_requests d
                 where d.courier_id = p_driver and d.status in ('accepted', 'picked_up', 'in_transit'))
$$;
revoke all on function public.driver_has_active_service_v1(uuid) from public, anon, authenticated;
grant execute on function public.driver_has_active_service_v1(uuid) to service_role;

-- Tras renovar: marca la hora, encola las lecturas que falten y dice si la verificación corre sola.
create or replace function public.driver_renewal_started_v1(p_driver uuid)
returns boolean
language plpgsql security definer set search_path to 'public' as $$
declare v_prof public.driver_profiles%rowtype; d record;
begin
  update public.driver_profiles set renewal_requested_at = now()
   where id = p_driver returning * into v_prof;
  -- Un documento que una persona rechazó y sigue sin corregir no lo puede aprobar el sistema.
  if exists (select 1 from public.driver_documents x where x.driver_id = p_driver and x.status = 'rejected') then
    update public.driver_profiles set manual_review_required = true where id = p_driver returning * into v_prof;
  end if;
  if v_prof.approval_status is distinct from 'pending' or v_prof.manual_review_required
     or public.driver_auto_approval_mode_v1(p_driver) is distinct from 'real' then
    return false;
  end if;
  for d in select x.id from public.driver_documents x where x.driver_id = p_driver loop
    begin
      perform public.document_review_enqueue_v1(d.id, 'submit', null);
    exception when others then
      null; -- sin lectura queda en revisión manual, como antes
    end;
  end loop;
  return true;
end $$;
revoke all on function public.driver_renewal_started_v1(uuid) from public, anon, authenticated;
grant execute on function public.driver_renewal_started_v1(uuid) to service_role;

-- Última definición: 20261118150000.
create or replace function public.update_my_driver_profile_photo_for_review(p_profile_photo_path text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_uid uuid := auth.uid();
  v_status text;
  v_auto boolean;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;
  if not public.driver_owns_onboarding_object(p_profile_photo_path) then
    raise exception 'Foto de perfil inválida';
  end if;
  perform 1 from public.driver_profiles where id = v_uid for update;
  if public.driver_has_active_service_v1(v_uid) then
    raise exception 'Termina tu servicio antes de cambiar tu foto.';
  end if;

  update public.driver_profiles
  set profile_photo_path = nullif(trim(coalesce(p_profile_photo_path,'')),''),
      approval_status = 'pending',
      online_status = 'offline',
      updated_at = now()
  where id = v_uid;

  if not found then
    raise exception 'Perfil de conductor no encontrado';
  end if;

  v_auto := public.driver_renewal_started_v1(v_uid);
  select approval_status into v_status from public.driver_profiles where id = v_uid;

  return jsonb_build_object(
    'ok', true,
    'approval_status', v_status,
    'auto_verification', v_auto,
    'profile_photo_path', p_profile_photo_path
  );
end;
$function$;

-- Documentos: la última definición (20261013054500) queda igual por dentro; se envuelve.
alter function public.update_my_driver_documents_for_review(jsonb)
  rename to update_my_driver_documents_for_review_base;
revoke all on function public.update_my_driver_documents_for_review_base(jsonb) from public, anon, authenticated;

create or replace function public.update_my_driver_documents_for_review(p_documents jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_uid uuid := auth.uid();
  v_result jsonb;
  v_auto boolean := false;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;
  perform 1 from public.driver_profiles where id = v_uid for update;
  if public.driver_has_active_service_v1(v_uid) then
    raise exception 'Termina tu servicio antes de cambiar tus documentos.';
  end if;
  v_result := public.update_my_driver_documents_for_review_base(p_documents);
  if coalesce((v_result->>'submitted')::boolean, false) then
    v_auto := public.driver_renewal_started_v1(v_uid);
  end if;
  return v_result || jsonb_build_object('auto_verification', v_auto);
end;
$function$;
revoke all on function public.update_my_driver_documents_for_review(jsonb) from public, anon;
grant execute on function public.update_my_driver_documents_for_review(jsonb) to authenticated;

-- La evaluación no aprueba a quien necesita que lo revise una persona.
do $mig$
declare
  v_def text := pg_get_functiondef('public.driver_auto_approval_evaluate_v1(uuid,boolean)'::regprocedure);
  v_old constant text := 'if nullif(trim(coalesce(v_prof.country_code, '''')), '''') is null then';
begin
  if position(v_old in v_def) = 0 then raise exception 'texto esperado no encontrado'; end if;
  execute replace(v_def, v_old,
    'if v_prof.manual_review_required then
    return jsonb_build_object(''ok'', true, ''status'', ''manual_only'', ''mode'', v_mode);
  end if;
  ' || v_old);
end
$mig$;

-- Candidatos (última definición: 20261207080000): además de Prueba, las renovaciones recientes.
create or replace function public.driver_auto_approval_candidates_v1(p_limit integer default 3)
returns uuid[]
language sql stable security definer set search_path to 'public' as $function$
  select coalesce(array_agg(x.id), '{}') from (
    select dp.id from public.driver_profiles dp
    left join public.account_runtime_bindings b on b.user_id = dp.id
    where dp.approval_status = 'pending'
      and not dp.manual_review_required
      and (b.environment = 'preview' or dp.renewal_requested_at > now() - interval '30 minutes')
      and public.driver_auto_approval_access_v1(dp.id) is null
      and exists (select 1 from public.driver_documents d where d.driver_id = dp.id)
      and not exists (select 1 from public.driver_auto_approval_decisions q
                      where q.driver_id = dp.id and q.created_at > now() - interval '10 minutes'
                        and q.created_at >= dp.updated_at)
    order by (dp.renewal_requested_at > now() - interval '30 minutes') desc nulls last, dp.updated_at desc
    limit greatest(1, least(coalesce(p_limit, 3), 10))) x
$function$;

-- El trabajo de cada minuto (última definición: 20261207080000) también despierta las renovaciones.
CREATE OR REPLACE FUNCTION public.document_review_cron_tick_v1()
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'vault', 'net'
AS $function$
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

  -- Otra foto de perfil subida después de pedirla (decisión photo_retry): se vuelve a evaluar sin releer documentos.
  if not v_work
     and (coalesce(s.auto_approval_shadow_enabled, false) or coalesce(s.auto_approval_real_enabled, false))
     and (st.last_called_at is null or st.last_called_at < now() - interval '2 minutes') then
    select exists (
      select 1 from public.driver_profiles dp
      join public.account_runtime_bindings b on b.user_id = dp.id and b.environment = 'preview'
      where dp.approval_status = 'pending'
        and dp.updated_at > now() - interval '30 minutes'
        and public.driver_auto_approval_access_v1(dp.id) is null
        and not exists (select 1 from public.document_review_jobs q
                        where q.driver_id = dp.id and q.status in ('pending', 'running'))
        and exists (select 1 from public.driver_auto_approval_decisions d
                    where d.driver_id = dp.id and d.decision = 'photo_retry' and d.human_outcome is null)
        and dp.updated_at > (select max(d.created_at) from public.driver_auto_approval_decisions d where d.driver_id = dp.id)
    ) into v_work;
  end if;

  -- Foto o documentos renovados: se evalúa aunque no haya nada nuevo que leer (por si el pedido de la app no llegó).
  if not v_work
     and (st.last_called_at is null or st.last_called_at < now() - interval '1 minute') then
    select exists (
      select 1 from public.driver_profiles dp
      where dp.approval_status = 'pending'
        and dp.renewal_requested_at > now() - interval '10 minutes'
        and not dp.manual_review_required
        and public.driver_auto_approval_mode_v1(dp.id) = 'real'
        and not exists (select 1 from public.document_review_jobs q
                        where q.driver_id = dp.id and q.status in ('pending', 'running'))
        and not exists (select 1 from public.driver_auto_approval_decisions d
                        where d.driver_id = dp.id and d.created_at >= dp.renewal_requested_at)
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
end $function$;
