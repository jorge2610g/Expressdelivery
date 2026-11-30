-- Excepción de la regla «conéctate solo dentro de tu zona».
-- Solo las cuentas listadas aquí pueden conectarse fuera de la cobertura de su zona.
-- Todas las demás conservan el bloqueo. La tabla se gestiona solo desde la base
-- (RLS activa y sin políticas: la app y los usuarios no pueden leerla ni editarla).
create table if not exists public.driver_zone_lock_exemptions (
  user_id uuid primary key references auth.users(id) on delete cascade,
  note text,
  created_at timestamptz not null default now()
);
alter table public.driver_zone_lock_exemptions enable row level security;
revoke all on public.driver_zone_lock_exemptions from anon, authenticated;

create or replace function public.enforce_driver_active_coverage_on_online()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_detected uuid;
begin
  if new.online_status='online'
     and old.online_status is distinct from new.online_status then
    if new.approval_status<>'approved' then
      raise exception 'El perfil de conductor no está aprobado';
    end if;
    if new.latitude is null or new.longitude is null then
      raise exception 'Activa el GPS antes de conectarte';
    end if;
    -- Cuenta exenta: no se comprueba la zona.
    if exists (select 1 from public.driver_zone_lock_exemptions e where e.user_id = new.id) then
      return new;
    end if;

    v_detected:=public.service_zone_id_for_point(new.latitude::numeric, new.longitude::numeric);

    if v_detected is null then
      raise exception 'Express todavía no está disponible en esta zona';
    end if;

    if public.admin_user_runtime_environment(new.id)='preview'
       and public.driver_zone_policy_enabled() then
      new.zone_id:=v_detected;
    elsif new.zone_id is null or new.zone_id is distinct from v_detected then
      raise exception 'Tu ubicación actual no coincide con tu zona de conductor';
    end if;
  end if;
  return new;
end;
$$;

create or replace function public.force_driver_offline_outside_active_coverage()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_detected uuid;
begin
  if new.online_status='online'
     and (old.latitude is distinct from new.latitude or old.longitude is distinct from new.longitude) then
    if new.latitude is null or new.longitude is null then
      new.online_status:='offline';
      return new;
    end if;
    -- Cuenta exenta: no se desconecta al salir de su zona.
    if exists (select 1 from public.driver_zone_lock_exemptions e where e.user_id = new.id) then
      return new;
    end if;

    v_detected:=public.service_zone_id_for_point(new.latitude::numeric, new.longitude::numeric);

    if v_detected is not null
       and public.admin_user_runtime_environment(new.id)='preview'
       and public.driver_zone_policy_enabled() then
      new.zone_id:=v_detected;
    elsif v_detected is null
          or new.zone_id is null
          or v_detected is distinct from new.zone_id then
      new.online_status:='offline';
    end if;
  end if;
  return new;
end;
$$;

insert into public.driver_zone_lock_exemptions(user_id, note)
select u.id, 'Cuenta de soporte del propietario: puede conectarse fuera de su zona'
from auth.users u where u.id = '8e6c652c-3fb3-4a24-9809-a2cc500bbe5a' and u.email = 'expressdelivery.soporte@gmail.com'
on conflict (user_id) do nothing;
