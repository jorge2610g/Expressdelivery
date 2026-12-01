-- Aviso al conductor cuando recibe el regalo de bienvenida (automático o dado desde el panel).
-- Se inserta en notifications; el disparador existente envía la notificación push.
create or replace function public.notify_driver_welcome_gift(p_driver_id uuid, p_days integer, p_from_admin boolean default false)
returns void
language plpgsql security definer set search_path to 'public'
as $$
declare
  v_days_text text := case when p_days = 1 then '1 día' else p_days::text || ' días' end;
  v_channel text;
begin
  begin
    v_channel := coalesce(public.admin_user_runtime_environment(p_driver_id), 'production');
    insert into public.notifications(user_id, title, body, type, metadata, channel)
    values (
      p_driver_id,
      '🎁 Express te regaló ' || v_days_text,
      case when p_from_admin
        then 'Express te ha dado ' || v_days_text || ' de regalo para que puedas trabajar. ¡Conéctate y empieza a recibir viajes!'
        else 'Express te regaló ' || v_days_text || ' de suscripción para que puedas trabajar. ¡Conéctate y empieza a recibir viajes!'
      end,
      'driver_gift',
      jsonb_build_object('channel', v_channel, 'days', p_days, 'source', case when p_from_admin then 'admin' else 'welcome' end),
      v_channel
    );
  exception when others then null;  -- el aviso nunca debe impedir el regalo
  end;
end;
$$;
revoke all on function public.notify_driver_welcome_gift(uuid, integer, boolean) from public, anon, authenticated;

create or replace function public.grant_driver_welcome_trial()
returns trigger language plpgsql security definer set search_path to 'public'
as $$
declare
  v_days integer; v_zone_key text; v_plan public.driver_subscription_plans%rowtype; v_exp timestamptz;
begin
  if new.zone_id is null then return new; end if;
  if not (new.approval_status = 'approved' and old.approval_status is distinct from 'approved') then
    return new;
  end if;
  begin
    select s.trial_days, z.zone_key into v_days, v_zone_key
    from public.driver_subscription_zone_settings s
    join public.service_zones z on z.id = s.zone_id
    where s.zone_id = new.zone_id;
    if coalesce(v_days, 0) <= 0 then return new; end if;

    if not exists (select 1 from public.driver_subscriptions where driver_id = new.id)
       and not exists (select 1 from public.driver_subscription_history where driver_id = new.id) then
      select * into v_plan from public.driver_subscription_plans
      where zone_key = v_zone_key and active = true and partner_id is null
      order by days asc, id asc limit 1;
      if found then
        v_exp := now() + make_interval(days => v_days);
        insert into public.driver_subscriptions(driver_id, plan_id, status, started_at, expires_at, updated_at)
        values (new.id, v_plan.id, 'active', now(), v_exp, now());
        insert into public.driver_subscription_history(driver_id, plan_id, action, new_expires_at, notes)
        values (new.id, v_plan.id, 'admin_set', v_exp, 'Regalo de bienvenida: ' || v_days || ' días');
        perform public.notify_driver_welcome_gift(new.id, v_days, false);
      end if;
    end if;
  exception when others then null;
  end;
  return new;
end;
$$;

create or replace function public.admin_driver_welcome_gift_grant_v1(p_driver_id uuid, p_days integer default null, p_channel text default 'production')
returns timestamptz
language plpgsql security definer set search_path to 'public'
as $$
declare
  v_channel text := lower(trim(coalesce(p_channel, '')));
  v_zone uuid; v_zone_key text; v_status text; v_days integer; v_plan public.driver_subscription_plans%rowtype;
  v_cur public.driver_subscriptions%rowtype; v_exp timestamptz;
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  if not public.admin_environment_allowed(v_channel)
     or public.admin_user_runtime_environment(p_driver_id) <> v_channel then
    raise exception 'La cuenta de conductor no pertenece al entorno seleccionado';
  end if;
  select dp.zone_id, z.zone_key, dp.approval_status into v_zone, v_zone_key, v_status
  from public.driver_profiles dp left join public.service_zones z on z.id = dp.zone_id
  where dp.id = p_driver_id;
  if v_zone is null then raise exception 'El conductor no tiene zona asignada'; end if;
  if v_status is distinct from 'approved' then
    raise exception 'El regalo solo se da a conductores aprobados. Aprueba primero al conductor';
  end if;

  v_days := p_days;
  if v_days is null then
    select s.trial_days into v_days from public.driver_subscription_zone_settings s where s.zone_id = v_zone;
  end if;
  if coalesce(v_days, 0) <= 0 then raise exception 'Define cuántos días de regalo dar'; end if;

  select * into v_cur from public.driver_subscriptions where driver_id = p_driver_id;
  if found and v_cur.status = 'active' and v_cur.expires_at > now() then
    raise exception 'Este conductor ya tiene una suscripción vigente';
  end if;

  select * into v_plan from public.driver_subscription_plans
  where zone_key = v_zone_key and active = true and partner_id is null
  order by days asc, id asc limit 1;
  if not found then raise exception 'No hay un plan activo en la zona para asignar el regalo'; end if;

  v_exp := now() + make_interval(days => v_days);
  insert into public.driver_subscriptions(driver_id, plan_id, status, started_at, expires_at, updated_at)
  values (p_driver_id, v_plan.id, 'active', now(), v_exp, now())
  on conflict (driver_id) do update set plan_id = excluded.plan_id, status = 'active',
    started_at = now(), expires_at = v_exp, updated_at = now();
  insert into public.driver_subscription_history(driver_id, plan_id, action, previous_expires_at, new_expires_at, notes, created_by)
  values (p_driver_id, v_plan.id, 'admin_set', v_cur.expires_at, v_exp, 'Regalo de bienvenida: ' || v_days || ' días', auth.uid());
  perform public.notify_driver_welcome_gift(p_driver_id, v_days, true);
  return v_exp;
end;
$$;
