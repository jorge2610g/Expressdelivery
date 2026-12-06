-- Piloto Luxand: el recorte automatico de la cara del carnet usa un detector LOCAL (sin llamadas
-- extra a Luxand). Se devuelve la reserva atomica del tope mensual a lo que realmente se gasta:
-- selfie vs carnet = 2 llamadas (vida + similitud); carnet guardado vs perfil = 1 llamada.
-- (La migracion 20261206210000 ya agrego las columnas document_face_found y document_auto_cropped.)
create or replace function public.face_pilot_reserve_v1(p_user uuid)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare
  s record; v_err text; v_month_start timestamptz; v_used integer; v_day integer;
  v_last timestamptz; v_id uuid;
begin
  v_err := public.face_pilot_access_v1(p_user);
  if v_err is not null then return jsonb_build_object('ok', false, 'error', v_err); end if;

  perform pg_advisory_xact_lock(hashtext('face_pilot_reserve'));
  select * into s from public.app_settings where id = true;

  v_month_start := date_trunc('month', now());
  select coalesce(sum(case when status = 'pending' then calls_reserved else calls_spent end), 0)
    into v_used from public.face_pilot_results where created_at >= v_month_start;
  if v_used + 2 > coalesce(s.luxand_pilot_monthly_call_cap, 90) then
    return jsonb_build_object('ok', false, 'error', 'monthly_cap', 'used', v_used);
  end if;

  select count(*), max(created_at) into v_day, v_last
    from public.face_pilot_results
    where user_id = p_user and created_at >= now() - interval '24 hours';
  if v_day >= coalesce(s.luxand_pilot_max_per_user_day, 5) then
    return jsonb_build_object('ok', false, 'error', 'daily_limit');
  end if;
  if v_last is not null
     and now() - v_last < make_interval(secs => coalesce(s.luxand_pilot_min_gap_seconds, 10)) then
    return jsonb_build_object('ok', false, 'error', 'too_soon');
  end if;

  insert into public.face_pilot_results(user_id, thresholds_version, calls_reserved)
  values (p_user, s.luxand_pilot_thresholds_version, 2)
  returning id into v_id;
  return jsonb_build_object('ok', true, 'id', v_id,
    'liveness_min', s.luxand_pilot_liveness_min,
    'similarity_pass', s.luxand_pilot_similarity_pass,
    'similarity_review', s.luxand_pilot_similarity_review,
    'thresholds_version', s.luxand_pilot_thresholds_version);
end $$;
revoke all on function public.face_pilot_reserve_v1(uuid) from public, anon, authenticated;
grant execute on function public.face_pilot_reserve_v1(uuid) to service_role;

create or replace function public.face_pilot_reserve_stored_v1(p_driver uuid, p_requested_by uuid)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare
  s record; v_err text; v_used integer; v_day integer; v_last timestamptz; v_id uuid;
  v_profile text; v_doc_id uuid; v_front text; v_etag_a text; v_etag_b text;
begin
  v_err := public.face_pilot_access_v1(p_driver);
  if v_err is not null then return jsonb_build_object('ok', false, 'error', v_err); end if;

  select profile_photo_path into v_profile from public.driver_profiles where id = p_driver;
  select id, front_object_path into v_doc_id, v_front
    from public.driver_documents
    where driver_id = p_driver and document_type = 'identity_card' and front_object_path is not null
    order by updated_at desc nulls last limit 1;
  if v_profile is null or v_front is null then
    return jsonb_build_object('ok', false, 'error', 'missing_photos');
  end if;
  select metadata->>'eTag' into v_etag_a from storage.objects
    where bucket_id = 'driver-onboarding' and name = v_front;
  select metadata->>'eTag' into v_etag_b from storage.objects
    where bucket_id = 'driver-onboarding' and name = v_profile;
  if v_etag_a is null or v_etag_b is null then
    return jsonb_build_object('ok', false, 'error', 'missing_photos');
  end if;
  if v_etag_a = v_etag_b then
    return jsonb_build_object('ok', false, 'error', 'same_image');
  end if;

  perform pg_advisory_xact_lock(hashtext('face_pilot_reserve'));
  select * into s from public.app_settings where id = true;

  select coalesce(sum(case when status = 'pending' then calls_reserved else calls_spent end), 0)
    into v_used from public.face_pilot_results where created_at >= date_trunc('month', now());
  if v_used + 1 > coalesce(s.luxand_pilot_monthly_call_cap, 90) then
    return jsonb_build_object('ok', false, 'error', 'monthly_cap', 'used', v_used);
  end if;

  select count(*), max(created_at) into v_day, v_last
    from public.face_pilot_results
    where user_id = p_driver and created_at >= now() - interval '24 hours';
  if v_day >= coalesce(s.luxand_pilot_max_per_user_day, 5) then
    return jsonb_build_object('ok', false, 'error', 'daily_limit');
  end if;
  if v_last is not null
     and now() - v_last < make_interval(secs => coalesce(s.luxand_pilot_min_gap_seconds, 10)) then
    return jsonb_build_object('ok', false, 'error', 'too_soon');
  end if;

  insert into public.face_pilot_results(user_id, thresholds_version, calls_reserved, test_kind, requested_by)
  values (p_driver, s.luxand_pilot_thresholds_version, 1, 'stored_document_vs_profile', p_requested_by)
  returning id into v_id;
  return jsonb_build_object('ok', true, 'id', v_id,
    'profile_path', v_profile, 'front_path', v_front, 'document_id', v_doc_id,
    'similarity_pass', s.luxand_pilot_similarity_pass,
    'similarity_review', s.luxand_pilot_similarity_review,
    'thresholds_version', s.luxand_pilot_thresholds_version);
end $$;
revoke all on function public.face_pilot_reserve_stored_v1(uuid, uuid) from public, anon, authenticated;
grant execute on function public.face_pilot_reserve_stored_v1(uuid, uuid) to service_role;

