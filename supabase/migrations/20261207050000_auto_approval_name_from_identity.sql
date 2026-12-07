-- Aprobación automática real: al aprobar, el nombre de la cuenta pasa a ser el del carné (ya comparado con la licencia).
-- El lector guarda el nombre del carné solo de forma transitoria en el trabajo de lectura; se borra al aprobar.
alter table public.document_review_jobs add column if not exists read_full_name text;

create or replace function public.document_review_set_read_name_v1(p_job uuid, p_name text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare v_n integer; v_name text := nullif(trim(coalesce(p_name, '')), '');
begin
  if v_name is null or length(v_name) not between 5 and 120 or v_name !~ '^[[:alpha:]][[:alpha:] ''’-]*$' then
    return false;
  end if;
  update public.document_review_jobs set read_full_name = v_name
   where id = p_job and status = 'running' and kind = 'identity_card';
  get diagnostics v_n = row_count;
  return v_n > 0;
end $$;
revoke all on function public.document_review_set_read_name_v1(uuid, text) from public, anon, authenticated;
grant execute on function public.document_review_set_read_name_v1(uuid, text) to service_role;

create or replace function public.driver_auto_approval_apply_v1(p_driver uuid, p_decision uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_prof public.driver_profiles%rowtype; d record; v_parts jsonb; v_slot text; v_path text; v_entry jsonb;
  v_ver integer; v_old text; v_new_status text; v_name text; v_prev_name text;
begin
  perform set_config('app.auto_approval', 'on', true);
  select * into v_prof from public.driver_profiles where id = p_driver for update;
  if v_prof.approval_status is distinct from 'pending' then raise exception 'not_pending'; end if;

  for d in
    select x.*, public.driver_auto_approval_code_kind_v1(r.code) as kind
    from public.driver_documents x join public.driver_document_requirements r on r.id = x.requirement_id
    where x.driver_id = p_driver and r.active
      and (r.country_code is null or upper(r.country_code) = upper(v_prof.country_code))
      and (r.zone_id is null or r.zone_id = v_prof.zone_id)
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
      v_entry := v_parts->v_slot;
      v_ver := coalesce((v_entry->>'version')::integer, 0) + 1;
      v_old := coalesce(v_entry->>'status', 'pending');
      v_parts := jsonb_set(v_parts, array[v_slot], jsonb_build_object(
        'status', 'approved', 'reason', null, 'path', v_path, 'version', v_ver,
        'reviewed_at', now(), 'reviewed_by', null, 'origin', 'auto'), true);
      if d.kind = 'identity' then
        insert into public.driver_manual_identity_review_history(
          document_id, actor_id, slot, from_status, to_status, from_version, to_version, reason, channel)
        values (d.id, null, v_slot, v_old, 'approved', v_ver - 1, v_ver, null, 'preview');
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

  update public.driver_profiles set approval_status = 'approved', updated_at = now() where id = p_driver;

  -- El nombre de la cuenta pasa a ser el del carné (la decisión ya comprobó que carné y licencia son la misma persona).
  select j.read_full_name into v_name from public.document_review_jobs j
   where j.driver_id = p_driver and j.kind = 'identity_card' and j.status = 'done' and j.read_full_name is not null
   order by j.finished_at desc limit 1;
  if v_name is not null then
    select u.full_name into v_prev_name from public.users u where u.id = p_driver;
    if v_prev_name is distinct from v_name then
      update public.users set full_name = v_name where id = p_driver;
      insert into public.admin_audit_log(admin_user_id, action, entity_type, entity_id, details)
      values (null, 'set_driver_name_from_identity', 'user', p_driver::text,
              jsonb_build_object('origin', 'auto', 'source', 'auto_approval', 'decision_id', p_decision,
                                 'previous_name', v_prev_name, 'new_name', v_name, 'environment', 'preview'));
    end if;
  end if;
  update public.document_review_jobs set read_full_name = null where driver_id = p_driver and read_full_name is not null;

  insert into public.notifications(user_id, title, body, type, channel)
  values (p_driver, 'Estado de conductor', 'Tu cuenta de conductor fue aprobada. Ya puedes ponerte en línea.',
          'driver_approval', 'preview');

  insert into public.admin_audit_log(admin_user_id, action, entity_type, entity_id, details)
  values (null, 'set_driver_approval', 'driver_profile', p_driver::text,
          jsonb_build_object('status', 'approved', 'origin', 'auto', 'source', 'auto_approval',
                             'decision_id', p_decision, 'environment', 'preview'));
  perform set_config('app.auto_approval', 'off', true);
end $$;
