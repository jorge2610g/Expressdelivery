-- Foto, carnet y licencia renovados: la verificación automática corre sola (pedido del propietario).
-- No crea interruptores ni cambia límites. Con la aprobación automática apagada en la ciudad sigue la
-- revisión manual. Nada se aprueba con menos comprobaciones que antes:
--   * con un servicio en curso no se puede cambiar la foto ni los documentos;
--   * un conductor suspendido sigue suspendido y uno rechazado vuelve a revisión de una persona;
--   * si faltan lecturas de documentos vigentes (conductores aprobados a mano) se ponen en cola.
-- Un conductor aprobado, con la aprobación automática real en su ciudad y sin documentos vencidos,
-- sigue aprobado y en línea con lo vigente mientras se verifica lo nuevo (driver_renewals). El
-- nombre nuevo que coincide con el carnet se aprueba solo.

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

-- ───────────── renovaciones de un conductor aprobado ─────────────
create table if not exists public.driver_renewals (
  id uuid primary key default gen_random_uuid(),
  driver_id uuid not null references public.users(id) on delete cascade,
  kind text not null check (kind in ('photo', 'documents')),
  photo_path text,
  snapshot jsonb not null default '[]'::jsonb,
  status text not null default 'open' check (status in ('open', 'approved', 'retry', 'manual')),
  created_at timestamptz not null default now(),
  closed_at timestamptz
);
create unique index if not exists driver_renewals_one_open on public.driver_renewals (driver_id) where status = 'open';
create index if not exists driver_renewals_driver_idx on public.driver_renewals (driver_id, created_at desc);
alter table public.driver_renewals enable row level security;
revoke all on table public.driver_renewals from public, anon, authenticated;

-- Si el conductor deja de estar aprobado por otra vía, la renovación abierta pasa a una persona.
create or replace function public.trg_driver_renewal_close()
returns trigger
language plpgsql security definer set search_path to 'public' as $$
begin
  update public.driver_renewals set status = 'manual', closed_at = now()
   where driver_id = new.id and status = 'open';
  return new;
end $$;
revoke all on function public.trg_driver_renewal_close() from public, anon, authenticated;
drop trigger if exists zz_driver_renewal_close on public.driver_profiles;
create trigger zz_driver_renewal_close
  after update of approval_status on public.driver_profiles
  for each row when (old.approval_status = 'approved' and new.approval_status is distinct from 'approved')
  execute function public.trg_driver_renewal_close();

-- ¿Puede seguir trabajando con lo vigente mientras se verifica lo nuevo?
create or replace function public.driver_renewal_keeps_online_v1(p_driver uuid, p_kind text)
returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (
      select 1 from public.driver_profiles p
      where p.id = p_driver and p.approval_status = 'approved'
        and not p.manual_review_required
        and not coalesce(p.profile_photo_reupload_required, false))
    and public.driver_auto_approval_mode_v1(p_driver) is not distinct from 'real'
    and not exists (select 1 from public.driver_documents d
                    where d.driver_id = p_driver
                      and (d.status = 'rejected' or d.expires_at <= now()))
    and not public.driver_has_expired_required_document(p_driver)
    -- Sin carnet con foto y número no hay con qué comparar la cara: revisión como hoy.
    and (p_kind <> 'photo' or exists (
      select 1 from public.driver_documents d
      join public.driver_document_requirements r on r.id = d.requirement_id
      where d.driver_id = p_driver and public.driver_auto_approval_code_kind_v1(r.code) = 'identity'
        and nullif(trim(coalesce(d.front_object_path, '')), '') is not null
        and nullif(trim(coalesce(d.document_number, '')), '') is not null))
$$;
revoke all on function public.driver_renewal_keeps_online_v1(uuid, text) from public, anon, authenticated;

create or replace function public.driver_renewal_enqueue_v1(p_driver uuid)
returns void
language plpgsql security definer set search_path to 'public' as $$
declare d record;
begin
  for d in select x.id from public.driver_documents x where x.driver_id = p_driver loop
    begin
      perform public.document_review_enqueue_v1(d.id, 'submit', null);
    exception when others then
      null; -- sin lectura, a los 15 minutos pasa a una persona
    end;
  end loop;
end $$;
revoke all on function public.driver_renewal_enqueue_v1(uuid) from public, anon, authenticated;

-- Abre la renovación de foto. El que llama ya comprobó que puede seguir en línea.
create or replace function public.driver_renewal_open_photo_v1(p_driver uuid, p_path text)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
begin
  if public.driver_has_active_service_v1(p_driver) then
    raise exception 'Termina tu servicio antes de cambiar tu foto.';
  end if;
  if exists (select 1 from public.driver_renewals where driver_id = p_driver and status = 'open') then
    raise exception 'Ya estamos verificando tu cambio anterior. Espera un momento.';
  end if;
  insert into public.driver_renewals(driver_id, kind, photo_path) values (p_driver, 'photo', p_path);
  update public.driver_profile_change_requests set status = 'cancelled'
   where driver_id = p_driver and kind = 'photo' and status = 'pending';
  perform public.driver_renewal_enqueue_v1(p_driver);
  return jsonb_build_object('ok', true, 'approval_status', 'approved', 'auto_verification', true,
    'renewal', true, 'profile_photo_path', p_path);
end $$;
revoke all on function public.driver_renewal_open_photo_v1(uuid, text) from public, anon, authenticated;

-- «Cambiar foto» del Perfil. Si no puede verificarse sola no toca nada: la app la envía a revisión como hoy.
create or replace function public.start_my_driver_photo_renewal_v1(p_profile_photo_path text)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  if not public.driver_owns_onboarding_object(p_profile_photo_path) then
    raise exception 'Foto de perfil inválida';
  end if;
  perform 1 from public.driver_profiles where id = v_uid for update;
  if not public.driver_renewal_keeps_online_v1(v_uid, 'photo') then
    return jsonb_build_object('ok', true, 'auto_verification', false, 'renewal', false);
  end if;
  return public.driver_renewal_open_photo_v1(v_uid, p_profile_photo_path);
end $$;
revoke all on function public.start_my_driver_photo_renewal_v1(text) from public, anon;
grant execute on function public.start_my_driver_photo_renewal_v1(text) to authenticated;

create or replace function public.my_driver_renewal_v1()
returns jsonb
language sql stable security definer set search_path to 'public' as $$
  select coalesce((
    select jsonb_build_object('status', r.status, 'kind', r.kind)
    from public.driver_renewals r
    where r.driver_id = auth.uid() and r.created_at > now() - interval '1 day'
    order by r.created_at desc limit 1), '{}'::jsonb)
$$;
revoke all on function public.my_driver_renewal_v1() from public, anon;
grant execute on function public.my_driver_renewal_v1() to authenticated;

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
  if public.driver_renewal_keeps_online_v1(v_uid, 'photo') then
    return public.driver_renewal_open_photo_v1(v_uid, p_profile_photo_path);
  end if;
  if exists (select 1 from public.driver_renewals where driver_id = v_uid and status = 'open') then
    raise exception 'Ya estamos verificando tu cambio anterior. Espera un momento.';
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

-- Documentos: la última definición (20261013054500) queda igual por dentro, salvo que en una
-- renovación no deja al conductor pendiente; se envuelve.
do $mig$
declare
  v_def text := pg_get_functiondef('public.update_my_driver_documents_for_review(jsonb)'::regprocedure);
  v_old constant text := 'if v_submitted then';
begin
  if position(v_old in v_def) = 0 then raise exception 'texto esperado no encontrado'; end if;
  execute replace(v_def, v_old,
    'if v_submitted and current_setting(''app.driver_renewal'', true) is distinct from ''on'' then');
end
$mig$;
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
  v_open public.driver_renewals%rowtype;
  v_snapshot jsonb;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;
  perform 1 from public.driver_profiles where id = v_uid for update;
  if public.driver_has_active_service_v1(v_uid) then
    raise exception 'Termina tu servicio antes de cambiar tus documentos.';
  end if;
  -- La app guarda primero la foto del carnet como foto de perfil y enseguida los documentos:
  -- las dos cosas son una sola renovación.
  select * into v_open from public.driver_renewals where driver_id = v_uid and status = 'open' for update;
  if v_open.id is not null and not (v_open.kind = 'photo' and v_open.created_at > now() - interval '2 minutes'
       and not exists (select 1 from public.driver_auto_approval_decisions q
                       where q.driver_id = v_uid and q.created_at >= v_open.created_at)) then
    raise exception 'Ya estamos verificando tu cambio anterior. Espera un momento.';
  end if;

  if v_open.id is null and not public.driver_renewal_keeps_online_v1(v_uid, 'documents') then
    v_result := public.update_my_driver_documents_for_review_base(p_documents);
    if coalesce((v_result->>'submitted')::boolean, false) then
      v_auto := public.driver_renewal_started_v1(v_uid);
    end if;
    return v_result || jsonb_build_object('auto_verification', v_auto);
  end if;

  select coalesce(jsonb_agg(jsonb_build_object('requirement_id', x.requirement_id,
           'row', to_jsonb(d), 'read', to_jsonb(r))), '[]'::jsonb)
    into v_snapshot
    from (select distinct nullif(e->>'requirement_id', '')::uuid as requirement_id
            from jsonb_array_elements(coalesce(p_documents, '[]'::jsonb)) e) x
    left join public.driver_documents d on d.driver_id = v_uid and d.requirement_id = x.requirement_id
    left join public.driver_document_reads r on r.document_id = d.id;

  perform set_config('app.driver_renewal', 'on', true);
  v_result := public.update_my_driver_documents_for_review_base(p_documents);
  perform set_config('app.driver_renewal', 'off', true);

  -- Solo quedan en la copia los documentos que de verdad cambiaron.
  select coalesce(jsonb_agg(s), '[]'::jsonb) into v_snapshot
    from jsonb_array_elements(v_snapshot) s
    join public.driver_documents d on d.driver_id = v_uid and d.requirement_id = (s->>'requirement_id')::uuid
   where jsonb_typeof(s->'row') <> 'object'
      or d.front_object_path is distinct from s->'row'->>'front_object_path'
      or d.back_object_path is distinct from s->'row'->>'back_object_path'
      or d.selfie_object_path is distinct from s->'row'->>'selfie_object_path'
      or d.document_number is distinct from s->'row'->>'document_number'
      or d.expires_at is distinct from (s->'row'->>'expires_at')::timestamptz;

  if v_open.id is not null then
    update public.driver_renewals set kind = 'documents', snapshot = v_snapshot where id = v_open.id;
  elsif jsonb_array_length(v_snapshot) = 0 then
    return v_result || jsonb_build_object('auto_verification', false, 'renewal', false);
  else
    insert into public.driver_renewals(driver_id, kind, snapshot) values (v_uid, 'documents', v_snapshot);
  end if;
  perform public.driver_renewal_enqueue_v1(v_uid);
  return v_result || jsonb_build_object('auto_verification', true, 'renewal', true);
end;
$function$;
revoke all on function public.update_my_driver_documents_for_review(jsonb) from public, anon;
grant execute on function public.update_my_driver_documents_for_review(jsonb) to authenticated;

-- Al restaurar la copia anterior las filas vuelven tal cual: sin recalcular partes ni releer.
do $mig$
declare
  v_fn text; v_def text; v_new text;
begin
  foreach v_fn in array array['driver_kyc_bolivia_part_states', 'driver_license_part_states',
                              'driver_generic_document_part_states', 'trg_document_review_enqueue'] loop
    v_def := pg_get_functiondef(('public.' || v_fn || '()')::regprocedure);
    v_new := regexp_replace(v_def, '\n\s*begin\s*\n',
      E'\nbegin\n  if current_setting(''app.driver_restore'', true) = ''on'' then return new; end if;\n', 'i');
    if v_new = v_def then raise exception 'texto esperado no encontrado en %', v_fn; end if;
    execute v_new;
  end loop;
end
$mig$;

-- ───────────── resultado de una renovación ─────────────
create or replace function public.driver_renewal_notify_v1(p_driver uuid, p_title text, p_body text, p_type text)
returns void
language plpgsql security definer set search_path to 'public' as $$
declare v_env text;
begin
  select coalesce((select b.environment from public.account_runtime_bindings b where b.user_id = p_driver limit 1), 'production')
    into v_env;
  insert into public.notifications(user_id, title, body, type, channel)
  values (p_driver, p_title, p_body, p_type, v_env);
end $$;
revoke all on function public.driver_renewal_notify_v1(uuid, text, text, text) from public, anon, authenticated;

-- Verificada: se pone lo nuevo. Nunca toca approval_status.
create or replace function public.driver_renewal_apply_v1(p_driver uuid, p_decision uuid)
returns void
language plpgsql security definer set search_path to 'public' as $$
declare
  v_ren public.driver_renewals%rowtype; v_prof public.driver_profiles%rowtype; d record;
  v_parts jsonb; v_slot text; v_path text; v_ver integer; v_old text; v_new_status text; v_env text;
begin
  select * into v_prof from public.driver_profiles where id = p_driver for update;
  select * into v_ren from public.driver_renewals where driver_id = p_driver and status = 'open' for update;
  if v_ren.id is null or v_prof.approval_status is distinct from 'approved' then raise exception 'not_pending'; end if;
  -- Si una persona rechazó algo mientras tanto, decide ella.
  if exists (select 1 from public.driver_documents x where x.driver_id = p_driver and x.status = 'rejected') then
    raise exception 'document_rejected';
  end if;
  select coalesce((select b.environment from public.account_runtime_bindings b where b.user_id = p_driver limit 1), 'production')
    into v_env;

  if v_ren.photo_path is not null then
    perform set_config('app.driver_restore', 'on', true); -- cambiar la foto no recalcula los documentos
    update public.driver_profiles set profile_photo_path = v_ren.photo_path, updated_at = now() where id = p_driver;
    update public.driver_documents x
       set review_parts = jsonb_set(x.review_parts, '{profile}', jsonb_build_object(
             'status', 'approved', 'reason', null, 'path', v_ren.photo_path,
             'version', coalesce((x.review_parts #>> '{profile,version}')::integer, 0) + 1,
             'reviewed_at', now(), 'reviewed_by', null, 'origin', 'auto'), true)
     where x.driver_id = p_driver and x.review_parts ? 'profile';
    perform set_config('app.driver_restore', 'off', true);
    v_prof.profile_photo_path := v_ren.photo_path;
  end if;

  for d in
    select x.*, public.driver_auto_approval_code_kind_v1(r.code) as kind
    from public.driver_documents x join public.driver_document_requirements r on r.id = x.requirement_id
    where x.driver_id = p_driver and r.active
      and x.requirement_id in (select (s->>'requirement_id')::uuid from jsonb_array_elements(v_ren.snapshot) s)
    for update of x
  loop
    v_parts := coalesce(d.review_parts, '{}'::jsonb);
    foreach v_slot in array array['front', 'back', 'selfie', 'profile'] loop
      v_path := case v_slot
        when 'front' then nullif(trim(coalesce(d.front_object_path, '')), '')
        when 'back' then nullif(trim(coalesce(d.back_object_path, '')), '')
        when 'selfie' then nullif(trim(coalesce(d.selfie_object_path, '')), '')
        else case when d.kind = 'identity' then nullif(trim(coalesce(v_prof.profile_photo_path, '')), '') end end;
      if v_path is null then continue; end if;
      v_ver := coalesce((v_parts #>> array[v_slot, 'version'])::integer, 0) + 1;
      v_old := coalesce(v_parts #>> array[v_slot, 'status'], 'pending');
      v_parts := jsonb_set(v_parts, array[v_slot], jsonb_build_object(
        'status', 'approved', 'reason', null, 'path', v_path, 'version', v_ver,
        'reviewed_at', now(), 'reviewed_by', null, 'origin', 'auto'), true);
      if d.kind = 'identity' then
        insert into public.driver_manual_identity_review_history(
          document_id, actor_id, slot, from_status, to_status, from_version, to_version, reason, channel)
        values (d.id, null, v_slot, v_old, 'approved', v_ver - 1, v_ver, null, v_env);
      end if;
    end loop;
    update public.driver_documents
       set review_parts = v_parts, reviewed_at = now(), reviewed_by = null, updated_at = now()
     where id = d.id
     returning status into v_new_status;
    if d.kind in ('identity', 'license') and v_new_status is distinct from 'verified' then
      raise exception 'document_not_verified:%', d.kind;
    end if;
  end loop;

  update public.identity_verifications set
      status = 'verified', reviewed_by = null, reviewed_at = now(), updated_at = now(), completed_at = now()
   where id = (select i.id from public.identity_verifications i
                where i.user_id = p_driver and i.provider = 'express_manual' and i.subject_role = 'driver'
                order by i.created_at desc limit 1);
  update public.document_review_jobs set read_full_name = null where driver_id = p_driver and read_full_name is not null;

  update public.driver_renewals set status = 'approved', closed_at = now() where id = v_ren.id;
  perform public.driver_renewal_notify_v1(p_driver,
    case when v_ren.kind = 'photo' then 'Foto aprobada' else 'Documentos aprobados' end,
    case when v_ren.kind = 'photo' then 'Tu foto nueva fue aprobada.' else 'Tus documentos nuevos fueron aprobados.' end,
    'driver_profile_review');
  insert into public.admin_audit_log(admin_user_id, action, entity_type, entity_id, details)
  values (null, 'driver_renewal_approved', 'driver_profile', p_driver::text,
          jsonb_build_object('origin', 'auto', 'kind', v_ren.kind, 'decision_id', p_decision, 'environment', v_env));
end $$;
revoke all on function public.driver_renewal_apply_v1(uuid, uuid) from public, anon, authenticated;

-- No se pudo verificar: se queda lo vigente y se pide subirlo otra vez.
create or replace function public.driver_renewal_retry_v1(p_driver uuid)
returns void
language plpgsql security definer set search_path to 'public' as $$
declare v_ren public.driver_renewals%rowtype; s jsonb;
begin
  perform 1 from public.driver_profiles where id = p_driver for update;
  select * into v_ren from public.driver_renewals where driver_id = p_driver and status = 'open' for update;
  if v_ren.id is null then return; end if;
  perform set_config('app.driver_restore', 'on', true);
  for s in select * from jsonb_array_elements(v_ren.snapshot) loop
    if jsonb_typeof(s->'row') <> 'object' then
      delete from public.driver_documents
       where driver_id = p_driver and requirement_id = (s->>'requirement_id')::uuid;
      continue;
    end if;
    update public.driver_documents d set
        document_type = o.document_type, document_number = o.document_number,
        front_object_path = o.front_object_path, back_object_path = o.back_object_path,
        selfie_object_path = o.selfie_object_path, expires_at = o.expires_at, status = o.status,
        verification_method = o.verification_method, verification_score = o.verification_score,
        reviewed_by = o.reviewed_by, reviewed_at = o.reviewed_at, rejection_reason = o.rejection_reason,
        review_parts = o.review_parts, updated_at = o.updated_at
      from jsonb_populate_record(null::public.driver_documents, s->'row') o
     where d.id = o.id and d.driver_id = p_driver;
    if jsonb_typeof(s->'read') = 'object' then
      insert into public.driver_document_reads
      select * from jsonb_populate_record(null::public.driver_document_reads, s->'read')
      on conflict (document_id) do nothing;
    end if;
  end loop;
  perform set_config('app.driver_restore', 'off', true);
  update public.driver_renewals set status = 'retry', closed_at = now() where id = v_ren.id;
  perform public.driver_renewal_notify_v1(p_driver,
    case when v_ren.kind = 'photo' then 'Vuelve a subir tu foto' else 'Vuelve a subir tus documentos' end,
    case when v_ren.kind = 'photo'
      then 'No pudimos verificar tu foto nueva. Sigues con la anterior. Súbela de nuevo con buena luz, de frente y sin reflejos.'
      else 'No pudimos verificar tus documentos nuevos. Siguen los anteriores. Súbelos de nuevo con buena luz, completos y sin reflejos.' end,
    'driver_profile_review');
end $$;
revoke all on function public.driver_renewal_retry_v1(uuid) from public, anon, authenticated;

-- Sospechoso o sin decisión: pasa al flujo de siempre (pendiente y fuera de línea). No corta un servicio.
create or replace function public.driver_renewal_manual_v1(p_driver uuid)
returns void
language plpgsql security definer set search_path to 'public' as $$
declare v_ren public.driver_renewals%rowtype;
begin
  perform 1 from public.driver_profiles where id = p_driver for update;
  select * into v_ren from public.driver_renewals where driver_id = p_driver and status = 'open' for update;
  if v_ren.id is null or public.driver_has_active_service_v1(p_driver) then return; end if;
  update public.driver_renewals set status = 'manual', closed_at = now() where id = v_ren.id;
  update public.driver_profiles
     set profile_photo_path = coalesce(v_ren.photo_path, profile_photo_path),
         approval_status = 'pending', online_status = 'offline', updated_at = now()
   where id = p_driver and approval_status = 'approved';
  perform public.driver_renewal_notify_v1(p_driver, 'Tu cambio está en revisión',
    'Una persona va a revisar tu cambio. Te avisaremos cuando termine.', 'driver_profile_review');
end $$;
revoke all on function public.driver_renewal_manual_v1(uuid) from public, anon, authenticated;

create or replace function public.driver_renewal_expire_v1()
returns integer
language plpgsql security definer set search_path to 'public' as $$
declare r record; v_n integer := 0;
begin
  for r in select x.driver_id from public.driver_renewals x
            where x.status = 'open'
              and (x.created_at < now() - interval '15 minutes'
                or exists (select 1 from public.driver_auto_approval_decisions q
                           where q.driver_id = x.driver_id and q.decision = 'manual_review'
                             and q.updated_at >= x.created_at))
  loop
    begin
      perform public.driver_renewal_manual_v1(r.driver_id);
      v_n := v_n + 1;
    exception when others then
      raise warning 'driver_renewal_expire_v1 sqlstate %', sqlstate;
    end;
  end loop;
  return v_n;
end $$;
revoke all on function public.driver_renewal_expire_v1() from public, anon, authenticated;
grant execute on function public.driver_renewal_expire_v1() to service_role;

-- La cara se compara con la foto nueva aunque el pasajero siga viendo la vigente.
create or replace function public.driver_auto_approval_photos_v1(p_driver uuid)
returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare v_profile text; v_front text; v_ep text; v_ef text;
begin
  select nullif(trim(coalesce(
      (select r.photo_path from public.driver_renewals r
        where r.driver_id = p.id and r.status = 'open' and p.approval_status = 'approved'),
      p.profile_photo_path)), '')
    into v_profile from public.driver_profiles p where p.id = p_driver;
  select nullif(trim(d.front_object_path), '') into v_front
    from public.driver_documents d join public.driver_document_requirements r on r.id = d.requirement_id
    where d.driver_id = p_driver and public.driver_auto_approval_code_kind_v1(r.code) = 'identity'
    order by d.updated_at desc nulls last limit 1;
  select metadata->>'eTag' into v_ep from storage.objects where bucket_id = 'driver-onboarding' and name = v_profile;
  select metadata->>'eTag' into v_ef from storage.objects where bucket_id = 'driver-onboarding' and name = v_front;
  return jsonb_build_object('profile_path', v_profile, 'front_path', v_front,
    'profile_etag', v_ep, 'front_etag', v_ef,
    'sig', case when v_profile is null or v_front is null or v_ep is null or v_ef is null then null
                else md5(v_profile || '|' || v_ep || '|' || v_front || '|' || v_ef) end);
end $$;
revoke all on function public.driver_auto_approval_photos_v1(uuid) from public, anon, authenticated;
grant execute on function public.driver_auto_approval_photos_v1(uuid) to service_role;

-- La evaluación: no aprueba a quien necesita a una persona y acepta renovaciones de aprobados.
do $mig$
declare
  v_def text := pg_get_functiondef('public.driver_auto_approval_evaluate_v1(uuid,boolean)'::regprocedure);
  p record;
begin
  for p in select * from (values
    ('v_prior_docs integer := 0;', 'v_prior_docs integer := 0; v_renewal boolean := false;'),
    ('if not found or v_prof.approval_status is distinct from ''pending'' then',
     'v_renewal := v_prof.approval_status = ''approved'' and exists (select 1 from public.driver_renewals x
       where x.driver_id = p_driver and x.status = ''open'');
  if not found or (v_prof.approval_status is distinct from ''pending'' and not v_renewal) then'),
    ('if nullif(trim(coalesce(v_prof.country_code, '''')), '''') is null then',
     'if v_prof.manual_review_required then
    return jsonb_build_object(''ok'', true, ''status'', ''manual_only'', ''mode'', v_mode);
  end if;
  if nullif(trim(coalesce(v_prof.country_code, '''')), '''') is null then'),
    -- En una renovación el aviso lo pone driver_renewal_retry_v1.
    ('if v_decision = ''photo_retry'' then', 'if v_decision = ''photo_retry'' and not v_renewal then'),
    ('if v_decision = ''document_retry'' then', 'if v_decision = ''document_retry'' and not v_renewal then')
  ) as x(old_text, new_text) loop
    if position(p.old_text in v_def) = 0 then raise exception 'texto esperado no encontrado: %', p.old_text; end if;
    v_def := replace(v_def, p.old_text, p.new_text);
  end loop;
  execute v_def;
end
$mig$;

do $mig$
declare
  v_def text := pg_get_functiondef('public.driver_auto_approval_apply_v1(uuid,uuid)'::regprocedure);
  v_old constant text := 'perform set_config(''app.auto_approval'', ''on'', true);';
begin
  if position(v_old in v_def) = 0 then raise exception 'texto esperado no encontrado'; end if;
  execute replace(v_def, v_old,
    'if exists (select 1 from public.driver_renewals x join public.driver_profiles p on p.id = x.driver_id
             where x.driver_id = p_driver and x.status = ''open'' and p.approval_status = ''approved'') then
    perform public.driver_renewal_apply_v1(p_driver, p_decision);
    return;
  end if;
  ' || v_old);
end
$mig$;

alter function public.driver_auto_approval_evaluate_v1(uuid, boolean)
  rename to driver_auto_approval_evaluate_core_v1;
revoke all on function public.driver_auto_approval_evaluate_core_v1(uuid, boolean) from public, anon, authenticated;

create or replace function public.driver_auto_approval_evaluate_v1(p_driver uuid, p_face_unavailable boolean default false)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare v_out jsonb;
begin
  v_out := public.driver_auto_approval_evaluate_core_v1(p_driver, p_face_unavailable);
  if v_out->>'status' = 'decided' and exists (
       select 1 from public.driver_renewals x join public.driver_profiles p on p.id = x.driver_id
       where x.driver_id = p_driver and x.status = 'open' and p.approval_status = 'approved') then
    begin
      if v_out->>'decision' = 'approved' then
        perform public.driver_renewal_apply_v1(p_driver, (v_out->>'decision_id')::uuid);
      elsif v_out->>'decision' in ('photo_retry', 'document_retry') then
        perform public.driver_renewal_retry_v1(p_driver);
      else
        perform public.driver_renewal_manual_v1(p_driver);
      end if;
    exception when others then
      raise warning 'driver_renewal resolve sqlstate %', sqlstate; -- queda lo vigente; el cron la pasa a una persona
    end;
  end if;
  return v_out;
end $$;
revoke all on function public.driver_auto_approval_evaluate_v1(uuid, boolean) from public, anon, authenticated;
grant execute on function public.driver_auto_approval_evaluate_v1(uuid, boolean) to service_role;

-- ───────────── nombre: se aprueba solo si coincide con el carnet ─────────────
-- Las huellas del nombre pedido las calcula la función de borde document-review-run (el secreto no
-- está en la base). Solo el servidor puede llamar a estas dos funciones.
create or replace function public.driver_name_change_candidate_v1(p_request uuid, p_driver uuid)
returns text
language sql stable security definer set search_path to 'public' as $$
  select r.new_value from public.driver_profile_change_requests r
  join public.driver_profiles p on p.id = r.driver_id
  where r.id = p_request and r.driver_id = p_driver and r.kind = 'name' and r.status = 'pending'
    and p.approval_status = 'approved'
    and public.driver_auto_approval_mode_v1(p_driver) is not distinct from 'real'
$$;
revoke all on function public.driver_name_change_candidate_v1(uuid, uuid) from public, anon, authenticated;
grant execute on function public.driver_name_change_candidate_v1(uuid, uuid) to service_role;

create or replace function public.driver_name_change_auto_v1(p_request uuid, p_driver uuid, p_hashes text[])
returns boolean
language plpgsql security definer set search_path to 'public' as $$
declare
  s record; v_name text; v_card text[]; v_new text[]; v_common integer; v_env text;
begin
  perform 1 from public.driver_profile_change_requests where id = p_request and status = 'pending' for update;
  if not found then return false; end if;
  v_name := public.driver_name_change_candidate_v1(p_request, p_driver);
  -- Solo letras, y las palabras de una o dos letras solo partículas: nada que el carnet no pueda respaldar.
  if v_name is null or v_name !~ '^[[:alpha:][:space:].''’-]+$'
     or exists (select 1 from regexp_split_to_table(lower(v_name), '[[:space:].''’-]+') w
                where length(w) in (1, 2) and w not in ('de', 'la', 'el', 'y')) then
    return false;
  end if;
  select j.name_token_hashes into v_card
    from public.driver_documents d
    join public.driver_document_requirements q on q.id = d.requirement_id
    join public.document_review_jobs j on j.document_id = d.id and j.kind = 'identity_card'
      and j.signature = public.doc_review_signature_v1(d.front_object_path, d.document_number, d.expires_at)
   where d.driver_id = p_driver and d.status = 'verified'
     and (d.expires_at is null or d.expires_at > now())
     and public.driver_auto_approval_code_kind_v1(q.code) = 'identity'
     and j.status = 'done' and j.is_identity_document and j.matches_typed = 'coincide'
   order by d.updated_at desc, j.created_at desc limit 1;
  v_new := array(select distinct h from unnest(coalesce(p_hashes, '{}')) h);
  if coalesce(array_length(v_card, 1), 0) = 0 or coalesce(array_length(v_new, 1), 0) = 0 then return false; end if;
  select * into s from public.app_settings where id = true;
  select count(*) into v_common from unnest(v_new) x where x = any(v_card);
  if v_common < coalesce(s.auto_approval_name_min_common, 3)
     or v_common::numeric / least(array_length(v_new, 1), array_length(v_card, 1))
        < coalesce(s.auto_approval_name_min_ratio, 0.8)
     -- Además, ninguna palabra pedida puede faltar en el carnet.
     or v_common < array_length(v_new, 1) then
    return false;
  end if;

  select coalesce((select b.environment from public.account_runtime_bindings b where b.user_id = p_driver limit 1), 'production')
    into v_env;
  update public.users set full_name = v_name, updated_at = now() where id = p_driver;
  update public.driver_profile_change_requests set status = 'approved', reviewed_at = now() where id = p_request;
  perform public.driver_renewal_notify_v1(p_driver, 'Cambio aprobado', 'Aprobamos el cambio de tu nombre.',
    'driver_profile_review');
  insert into public.admin_audit_log(admin_user_id, action, entity_type, entity_id, details)
  values (null, 'driver_profile_change_approve', 'driver_profile_change_requests', p_request::text,
          jsonb_build_object('origin', 'auto', 'environment', v_env, 'driver_id', p_driver, 'kind', 'name'));
  return true;
end $$;
revoke all on function public.driver_name_change_auto_v1(uuid, uuid, text[]) from public, anon, authenticated;
grant execute on function public.driver_name_change_auto_v1(uuid, uuid, text[]) to service_role;

-- Candidatos (última definición: 20261207080000): además de Prueba, las renovaciones recientes.
create or replace function public.driver_auto_approval_candidates_v1(p_limit integer default 3)
returns uuid[]
language sql stable security definer set search_path to 'public' as $function$
  select (coalesce((select array_agg(r.driver_id order by r.created_at) from public.driver_renewals r
     where r.status = 'open' and public.driver_auto_approval_access_v1(r.driver_id) is null
       and not exists (select 1 from public.driver_auto_approval_decisions q
                       where q.driver_id = r.driver_id and q.updated_at >= r.created_at)), '{}')
   || coalesce(array_agg(x.id), '{}'))[1:greatest(1, least(coalesce(p_limit, 3), 10))] from (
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
  -- Antes que nada: una renovación sin decisión a los 15 minutos pasa a una persona, haya o no interruptores.
  perform public.driver_renewal_expire_v1();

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

  if not v_work
     and (st.last_called_at is null or st.last_called_at < now() - interval '1 minute') then
    select exists (
      select 1 from public.driver_renewals r
      where r.status = 'open'
        and not exists (select 1 from public.document_review_jobs q
                        where q.driver_id = r.driver_id and q.status in ('pending', 'running'))
        and not exists (select 1 from public.driver_auto_approval_decisions d
                        where d.driver_id = r.driver_id and d.updated_at >= r.created_at)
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
