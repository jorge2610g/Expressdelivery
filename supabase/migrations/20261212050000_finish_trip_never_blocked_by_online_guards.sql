-- Un viaje en curso siempre se puede finalizar. Al terminar, advance_trip pasa
-- al conductor de busy a online; si no cumple algo para seguir conectado
-- (suscripción, cobertura, deuda, documentos, modo), queda offline en lugar de
-- lanzar excepción y revertir la finalización. offline->online sigue bloqueado.

create or replace function public.enforce_driver_subscription_online()
returns trigger
language plpgsql
set search_path to 'public'
as $function$
begin
  if new.online_status='online' and coalesce(old.online_status,'') is distinct from 'online'
    and not public.driver_subscription_allows_dispatch(new.id)
  then
    if old.online_status = 'busy' then
      new.online_status := 'offline';
      return new;
    end if;
    raise exception 'Tu suscripción no está activa';
  end if;
  return new;
end;
$function$;

create or replace function public.enforce_driver_active_coverage_on_online()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_detected uuid;
begin
  if new.online_status='online'
     and old.online_status is distinct from new.online_status then
    if new.approval_status<>'approved' then
      if old.online_status = 'busy' then
        new.online_status := 'offline';
        return new;
      end if;
      raise exception 'El perfil de conductor no está aprobado';
    end if;
    if new.latitude is null or new.longitude is null then
      if old.online_status = 'busy' then
        new.online_status := 'offline';
        return new;
      end if;
      raise exception 'Activa el GPS antes de conectarte';
    end if;
    if exists (select 1 from public.driver_zone_lock_exemptions e where e.user_id = new.id) then
      return new;
    end if;
    v_detected:=public.service_zone_id_for_point(new.latitude::numeric, new.longitude::numeric);
    if v_detected is null then
      if old.online_status = 'busy' then
        new.online_status := 'offline';
        return new;
      end if;
      raise exception 'Express todavía no está disponible en esta zona';
    end if;
    if public.admin_user_runtime_environment(new.id)='preview'
       and public.driver_zone_policy_enabled() then
      new.zone_id:=v_detected;
    elsif new.zone_id is null or new.zone_id is distinct from v_detected then
      if old.online_status = 'busy' then
        new.online_status := 'offline';
        return new;
      end if;
      raise exception 'Tu ubicación actual no coincide con tu zona de conductor';
    end if;
  end if;
  return new;
end;
$function$;

create or replace function public.guard_driver_online_adjustment_debt()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_total numeric;
  v_limit numeric;
  v_currency text;
begin
  if new.online_status='online' and old.online_status is distinct from new.online_status then
    select s.debt_total,s.debt_limit,s.currency_code
      into v_total,v_limit,v_currency
      from public.wallet_debt_limit_status_v1(
        new.id,new.zone_id,public.admin_user_runtime_environment(new.id),'driver'
      ) s;
    if v_total>v_limit then
      if old.online_status = 'busy' then
        new.online_status := 'offline';
        return new;
      end if;
      raise exception 'Tu deuda de billetera es % % y supera el tope permitido de % %. Paga desde Pagos y billetera para conectarte.',
        coalesce(v_currency,''), v_total, coalesce(v_currency,''), v_limit;
    end if;
  end if;
  return new;
end;
$function$;

create or replace function public.driver_expiration_online_guard()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if new.online_status='online'
     and public.driver_has_expired_required_document(new.id) then
    if old.online_status is distinct from 'online'
       and old.online_status is distinct from 'busy' then
      raise exception 'Tienes un documento vencido. Renueva y espera aprobación antes de conectarte.';
    end if;
    -- Keep active trips completable, but remove driver from new offers.
    new.online_status:='offline';
  end if;
  return new;
end;
$function$;

create or replace function public.guard_driver_online_requires_driver_mode()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if new.online_status in ('online','busy') then
    if not exists (
      select 1 from public.users u
      where u.id=new.id and u.account_status='active' and u.active_mode='driver'
    ) then
      if tg_op = 'UPDATE' and old.online_status = 'busy' and new.online_status = 'online' then
        new.online_status := 'offline';
        return new;
      end if;
      raise exception 'Debes estar en modo Conductor para conectarte';
    end if;
  end if;
  if new.online_status='online' then
    if exists (select 1 from public.trips t where t.driver_id=new.id and t.status not in ('completed','cancelled'))
    or exists (select 1 from public.delivery_requests d where d.courier_id=new.id and d.status not in ('delivered','cancelled')) then
      raise exception 'No puedes ponerte en línea mientras tienes un servicio activo';
    end if;
  end if;
  return new;
end;
$function$;
