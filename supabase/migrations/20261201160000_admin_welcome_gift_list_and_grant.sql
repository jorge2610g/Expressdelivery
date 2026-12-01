-- Panel: quién recibió el regalo de bienvenida y asignarlo a quien no lo tenga.
create or replace function public.admin_driver_welcome_gifts_v1(p_zone_key text)
returns table(driver_id uuid, gift_days integer, granted_at timestamptz)
language plpgsql stable security definer set search_path to 'public'
as $$
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  return query
  select distinct on (h.driver_id) h.driver_id,
    round(extract(epoch from (h.new_expires_at - h.created_at)) / 86400.0)::integer,
    h.created_at
  from public.driver_subscription_history h
  join public.driver_profiles dp on dp.id = h.driver_id
  join public.service_zones z on z.id = dp.zone_id
  where h.notes like 'Regalo de bienvenida%'
    and (coalesce(trim(p_zone_key), '') = '' or z.zone_key = lower(trim(p_zone_key)))
  order by h.driver_id, h.created_at desc;
end;
$$;

create or replace function public.admin_driver_welcome_gift_grant_v1(p_driver_id uuid, p_days integer default null, p_channel text default 'production')
returns timestamptz
language plpgsql security definer set search_path to 'public'
as $$
declare
  v_channel text := lower(trim(coalesce(p_channel, '')));
  v_zone uuid; v_zone_key text; v_days integer; v_plan public.driver_subscription_plans%rowtype;
  v_cur public.driver_subscriptions%rowtype; v_exp timestamptz;
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  if not public.admin_environment_allowed(v_channel)
     or public.admin_user_runtime_environment(p_driver_id) <> v_channel then
    raise exception 'La cuenta de conductor no pertenece al entorno seleccionado';
  end if;
  select dp.zone_id, z.zone_key into v_zone, v_zone_key
  from public.driver_profiles dp left join public.service_zones z on z.id = dp.zone_id
  where dp.id = p_driver_id;
  if v_zone is null then raise exception 'El conductor no tiene zona asignada'; end if;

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
  return v_exp;
end;
$$;
revoke all on function public.admin_driver_welcome_gifts_v1(text), public.admin_driver_welcome_gift_grant_v1(uuid,integer,text) from public, anon;
grant execute on function public.admin_driver_welcome_gifts_v1(text), public.admin_driver_welcome_gift_grant_v1(uuid,integer,text) to authenticated;
