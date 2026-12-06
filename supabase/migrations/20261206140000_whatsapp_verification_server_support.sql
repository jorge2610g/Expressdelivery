-- Verificación por WhatsApp: soporte del servidor (parte A, segura).
-- No exige nada por sí sola: deja listos los límites de costo, el cambio de
-- número verificado, el RPC de estado de la cuenta y el candado del teléfono.
-- La exigencia al pedir viaje y al ponerse en línea está en la migración
-- 20261206141000 (parte B). Respeta SIEMPRE app_settings.whatsapp_verification_enabled.
-- No crea interruptores nuevos: las columnas de abajo son parámetros.

-- Parámetros de costo (editables en app_settings, sin interruptor).
alter table public.app_settings
  add column if not exists whatsapp_verify_max_per_phone_day int not null default 3
    check (whatsapp_verify_max_per_phone_day between 1 and 100000),
  add column if not exists whatsapp_verify_max_per_user_day int not null default 10
    check (whatsapp_verify_max_per_user_day between 1 and 100000),
  add column if not exists whatsapp_verify_max_global_day int not null default 500
    check (whatsapp_verify_max_global_day between 1 and 1000000),
  add column if not exists whatsapp_verify_max_confirm_fail_hour int not null default 15
    check (whatsapp_verify_max_confirm_fail_hour between 1 and 100000);

-- Contadores de envíos y fallos. Solo los toca la función de borde (service role).
create table if not exists public.whatsapp_verification_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid references public.users(id) on delete set null,
  kind text not null check (kind in ('send', 'confirm_fail', 'global_cap')),
  phone text,
  created_at timestamptz not null default now()
);
create index if not exists whatsapp_verification_events_phone_idx
  on public.whatsapp_verification_events(phone, created_at desc) where kind = 'send';
create index if not exists whatsapp_verification_events_user_idx
  on public.whatsapp_verification_events(user_id, kind, created_at desc);
create index if not exists whatsapp_verification_events_kind_idx
  on public.whatsapp_verification_events(kind, created_at desc);
alter table public.whatsapp_verification_events enable row level security;
revoke all on public.whatsapp_verification_events from public, anon, authenticated;

-- Código para verificar el teléfono guardado ('verify') o un número nuevo ('change').
alter table public.whatsapp_verification_codes
  add column if not exists purpose text not null default 'verify'
    check (purpose in ('verify', 'change'));

-- Pregunta interna: ¿qué le falta a esta cuenta? null = nada.
--   'no_phone'   no tiene teléfono guardado
--   'unverified' su teléfono actual no está verificado
-- Respeta el interruptor existente (apagado = nada se exige), exime a las cuentas
-- simuladas y no exige nada una vez alcanzado el tope global diario de envíos
-- (nadie podría verificar y no se debe dejar a nadie afuera).
create or replace function public.whatsapp_requirement_v1(p_user uuid)
returns text
language plpgsql stable security definer set search_path to '' as $$
declare
  s record; u record; v_cap int; v_sent int;
begin
  if p_user is null then return null; end if;
  select whatsapp_verification_enabled, whatsapp_verify_max_global_day
    into s from public.app_settings where id = true;
  if not coalesce(s.whatsapp_verification_enabled, false) then return null; end if;
  select phone, whatsapp_verified_at, whatsapp_verified_phone
    into u from public.users where id = p_user;
  if not found then return null; end if;
  if exists (select 1 from auth.users a
             where a.id = p_user and a.email like 'sim-%@example.invalid') then
    return null;
  end if;
  v_cap := coalesce(s.whatsapp_verify_max_global_day, 500);
  select count(*) into v_sent from public.whatsapp_verification_events e
   where e.kind = 'send' and e.created_at >= now() - interval '24 hours';
  if v_sent >= v_cap then return null; end if;
  if coalesce(trim(u.phone), '') = '' then return 'no_phone'; end if;
  if u.whatsapp_verified_at is not null
     and u.whatsapp_verified_phone is not distinct from u.phone then
    return null;
  end if;
  return 'unverified';
end $$;
revoke all on function public.whatsapp_requirement_v1(uuid) from public, anon, authenticated;

-- Estado de la cuenta con su teléfono ACTUAL (cliente). No cambia el contrato de
-- whatsapp_verification_status_v1 (el aviso global conserva su regla).
create or replace function public.whatsapp_verification_account_v1()
returns jsonb
language plpgsql stable security definer set search_path to '' as $$
declare
  s record; u record;
begin
  if auth.uid() is null then raise exception 'No autorizado'; end if;
  select whatsapp_verification_enabled into s from public.app_settings where id = true;
  select phone, whatsapp_verified_at, whatsapp_verified_phone
    into u from public.users where id = auth.uid();
  return jsonb_build_object(
    'enabled', coalesce(s.whatsapp_verification_enabled, false),
    'phone', nullif(trim(coalesce(u.phone, '')), ''),
    'verified', u.whatsapp_verified_at is not null
                and coalesce(trim(u.phone), '') <> ''
                and u.whatsapp_verified_phone is not distinct from u.phone,
    'requirement', public.whatsapp_requirement_v1(auth.uid())
  );
end $$;
revoke all on function public.whatsapp_verification_account_v1() from public, anon;
grant execute on function public.whatsapp_verification_account_v1() to authenticated;

-- Candado del teléfono: un cliente autenticado no cambia users.phone por su cuenta
-- cuando ya hay uno. El primer teléfono (vacío) sí se puede guardar. Quedan fuera
-- el service role (función de borde), las funciones del servidor (registro,
-- panel admin, revisión de cambios del conductor) y el SQL interno.
create or replace function public.users_lock_phone_change()
returns trigger
language plpgsql set search_path to 'public' as $$
begin
  if new.phone is distinct from old.phone
     and current_user = 'authenticated'
     and coalesce(trim(old.phone), '') <> '' then
    raise exception 'Para cambiar tu número verifícalo primero por WhatsApp.'
      using errcode = '42501', hint = 'whatsapp_phone_change_requires_verification',
            detail = 'whatsapp_phone_change_requires_verification';
  end if;
  return new;
end $$;
drop trigger if exists users_a_lock_phone_change on public.users;
create trigger users_a_lock_phone_change
  before update on public.users
  for each row execute function public.users_lock_phone_change();

-- Un cliente nunca se marca a sí mismo como verificado al crear su fila.
create or replace function public.users_clear_client_whatsapp_verified()
returns trigger
language plpgsql set search_path to 'public' as $$
begin
  if current_user = 'authenticated' then
    new.whatsapp_verified_at := null;
    new.whatsapp_verified_phone := null;
  end if;
  return new;
end $$;
drop trigger if exists users_a_clear_client_whatsapp_verified on public.users;
create trigger users_a_clear_client_whatsapp_verified
  before insert on public.users
  for each row execute function public.users_clear_client_whatsapp_verified();
