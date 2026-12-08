-- El número y el vencimiento del carnet ya no se piden al pasajero: la verificación vuelve a ser carnet
-- (frente y reverso) + selfie. Los datos escritos pasan a ser opcionales; si llegan se siguen comparando.
create or replace function public.passenger_identity_submit_v1(
  p_front text,
  p_back text,
  p_selfie text,
  p_consent_version text,
  p_document_number text default null,
  p_expiry_date date default null
)
returns jsonb
language plpgsql
security definer
set search_path = public, storage
as $$
declare
  v_uid uuid := auth.uid();
  v_path text;
  v_lock jsonb;
  v_status text;
  v_number text := nullif(btrim(coalesce(p_document_number, '')), '');
begin
  if v_uid is null then
    raise exception 'No autenticado';
  end if;
  if not public.passenger_identity_enabled_v1() then
    return jsonb_build_object('ok', false, 'error', 'disabled');
  end if;
  v_lock := public.passenger_identity_lock_v1(v_uid);
  if v_lock->>'locked_until' is not null then
    return jsonb_build_object('ok', false, 'error', 'locked', 'locked_until', v_lock->'locked_until');
  end if;
  select status into v_status from public.passenger_identity where user_id = v_uid;
  if v_status = 'manual_review' then
    return jsonb_build_object('ok', false, 'error', 'in_review');
  end if;
  if nullif(btrim(coalesce(p_consent_version, '')), '') is null then
    raise exception 'Falta la aceptación';
  end if;
  foreach v_path in array array[p_front, p_back, p_selfie] loop
    if v_path is null or btrim(v_path) = '' or split_part(v_path, '/', 1) <> v_uid::text or v_path like '%..%' then
      raise exception 'Ruta de foto inválida';
    end if;
    if not exists (
      select 1 from storage.objects o where o.bucket_id = 'passenger-verification' and o.name = v_path
    ) then
      raise exception 'La foto no se encontró';
    end if;
  end loop;
  if (
    select count(*) from public.passenger_identity_checks c
    where c.user_id = v_uid and c.kind = 'identity' and c.created_at >= now() - interval '24 hours'
  ) >= 6 then
    return jsonb_build_object('ok', false, 'error', 'daily_limit');
  end if;

  insert into public.passenger_identity as t (
    user_id, status, consent_at, consent_version, front_path, back_path, selfie_path,
    reasons, attempts, last_check_kind, typed_document_number, typed_expiry_date
  ) values (
    v_uid, 'pending', now(), left(btrim(p_consent_version), 40), p_front, p_back, p_selfie,
    '{}', 1, 'identity', left(v_number, 30), p_expiry_date
  )
  on conflict (user_id) do update set
    status = 'pending',
    consent_at = now(),
    consent_version = excluded.consent_version,
    front_path = excluded.front_path,
    back_path = excluded.back_path,
    selfie_path = excluded.selfie_path,
    reasons = '{}',
    attempts = t.attempts + 1,
    last_check_kind = 'identity',
    typed_document_number = excluded.typed_document_number,
    typed_expiry_date = excluded.typed_expiry_date,
    updated_at = now();

  insert into public.passenger_identity_checks (user_id, kind) values (v_uid, 'identity');
  return jsonb_build_object('ok', true);
end;
$$;
