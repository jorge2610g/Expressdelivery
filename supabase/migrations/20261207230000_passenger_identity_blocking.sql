-- Verificación de documento del pasajero que SÍ bloquea pedir viaje (solo cuentas de Prueba y con el
-- interruptor `passenger_identity_verification_enabled` encendido; apagado no se bloquea nada).
--  * 3 intentos fallidos por ventana de 24 horas; al tercero se bloquea hasta 24 h después del último fallo.
--  * Revisión manual: queda bloqueado hasta que un administrador lo apruebe.
--  * Candado al crear el viaje (ride_requests), con el código estable `passenger_identity_required`.
-- No crea interruptores nuevos.

create table if not exists public.passenger_identity_failures (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.users(id) on delete cascade,
  reasons text[] not null default '{}',
  created_at timestamptz not null default now()
);
create index if not exists passenger_identity_failures_user_idx
  on public.passenger_identity_failures (user_id, created_at desc);
alter table public.passenger_identity_failures enable row level security;
revoke all on public.passenger_identity_failures from anon, authenticated;

-- Cada vez que el servidor devuelve «volver a pedir» se anota un fallo.
create or replace function public.passenger_identity_note_failure()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.status = 'retry' and old.status is distinct from 'retry' then
    insert into public.passenger_identity_failures (user_id, reasons) values (new.user_id, coalesce(new.reasons, '{}'));
  end if;
  return new;
end;
$$;
revoke all on function public.passenger_identity_note_failure() from public, anon, authenticated;
drop trigger if exists passenger_identity_note_failure_trg on public.passenger_identity;
create trigger passenger_identity_note_failure_trg
  after update of status on public.passenger_identity
  for each row execute function public.passenger_identity_note_failure();

-- Intentos y bloqueo de 24 h. Máximo 3 fallos en 24 horas.
create or replace function public.passenger_identity_lock_v1(p_user uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_max constant integer := 3;
  v_count integer;
  v_last timestamptz;
begin
  select count(*), max(f.created_at) into v_count, v_last
    from public.passenger_identity_failures f
   where f.user_id = p_user and f.created_at >= now() - interval '24 hours';
  return jsonb_build_object(
    'max_attempts', v_max,
    'attempts_left', greatest(v_max - v_count, 0),
    'locked_until', case when v_count >= v_max then v_last + interval '24 hours' else null end
  );
end;
$$;
revoke all on function public.passenger_identity_lock_v1(uuid) from public, anon, authenticated;
grant execute on function public.passenger_identity_lock_v1(uuid) to service_role;

-- Estado para la app. Sin datos del documento.
create or replace function public.passenger_identity_state_v1()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_today date := public.passenger_identity_today_v1();
  r public.passenger_identity%rowtype;
  v_found boolean;
  v_expired boolean;
  v_stuck boolean;
  v_needs_identity boolean;
  v_needs_selfie boolean;
  v_check_pending boolean;
  v_lock jsonb;
begin
  if v_uid is null then
    raise exception 'No autenticado';
  end if;
  if not public.passenger_identity_enabled_v1() then
    return jsonb_build_object('enabled', false, 'needs_identity', false, 'needs_selfie', false);
  end if;
  select * into r from public.passenger_identity where user_id = v_uid;
  v_found := found;
  v_expired := v_found and r.expiry_date is not null and r.expiry_date < v_today;
  -- Una revisión que quedó colgada más de 3 minutos permite volver a enviar.
  v_stuck := v_found and r.status = 'pending' and r.updated_at < now() - interval '3 minutes';
  v_needs_identity := (not v_found) or r.status in ('none', 'retry') or v_expired or v_stuck;
  v_needs_selfie := (not v_needs_identity)
    and r.status = 'approved'
    and r.reference_path is not null
    and r.last_selfie_on is distinct from v_today;
  select exists (
    select 1 from public.passenger_identity_checks c
     where c.user_id = v_uid and c.status = 'pending' and c.created_at >= now() - interval '3 minutes'
  ) into v_check_pending;
  v_lock := public.passenger_identity_lock_v1(v_uid);
  return jsonb_build_object(
    'enabled', true,
    'status', coalesce(r.status, 'none'),
    'needs_identity', v_needs_identity,
    'needs_selfie', v_needs_selfie,
    'verified', v_found and r.status = 'approved' and not v_expired,
    'check_pending', v_check_pending,
    'reasons', to_jsonb(coalesce(r.reasons, '{}')),
    'expired', coalesce(v_expired, false),
    'max_attempts', v_lock->'max_attempts',
    'attempts_left', v_lock->'attempts_left',
    'locked_until', v_lock->'locked_until'
  );
end;
$$;

-- Primera vez o reintento: carnet frente, reverso y selfie, con la aceptación.
create or replace function public.passenger_identity_submit_v1(
  p_front text,
  p_back text,
  p_selfie text,
  p_consent_version text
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
    reasons, attempts, last_check_kind
  ) values (
    v_uid, 'pending', now(), left(btrim(p_consent_version), 40), p_front, p_back, p_selfie,
    '{}', 1, 'identity'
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
    updated_at = now();

  insert into public.passenger_identity_checks (user_id, kind) values (v_uid, 'identity');
  return jsonb_build_object('ok', true);
end;
$$;

-- Candado al crear el viaje: con la verificación encendida (cuentas de Prueba) el pasajero debe tener su
-- documento aprobado. Quedan fuera: servicio, cron, panel admin y pedidos de restaurantes.
create or replace function public.guard_ride_passenger_identity()
returns trigger
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_status text;
  v_expiry date;
begin
  if auth.uid() is null or auth.uid() is distinct from new.passenger_id then return new; end if;
  if coalesce(new.merchant_courier, false) then return new; end if;
  if not public.passenger_identity_enabled_for_v1(new.passenger_id) then return new; end if;
  select i.status, i.expiry_date into v_status, v_expiry
    from public.passenger_identity i where i.user_id = new.passenger_id;
  if v_status = 'approved'
     and (v_expiry is null or v_expiry >= public.passenger_identity_today_v1()) then
    return new;
  end if;
  raise exception 'Verifica tu documento para pedir un viaje.'
    using errcode = 'P0001', hint = 'passenger_identity_required', detail = 'passenger_identity_required';
end;
$$;
revoke all on function public.guard_ride_passenger_identity() from public, anon, authenticated;
drop trigger if exists a2_passenger_identity_guard on public.ride_requests;
create trigger a2_passenger_identity_guard
  before insert on public.ride_requests
  for each row execute function public.guard_ride_passenger_identity();
