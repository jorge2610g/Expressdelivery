-- El panel lista todos los planes de la zona (también los desactivados para
-- compra del conductor), pero admin_set_driver_subscription exigía active=true y
-- respondía «Plan no encontrado». El administrador puede asignar cualquier plan
-- de la zona del conductor; «active» solo controla la compra por el conductor.
create or replace function public.admin_set_driver_subscription(p_driver_id uuid, p_plan_id bigint, p_expires_at timestamptz default null, p_notes text default null)
returns driver_subscriptions
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_plan public.driver_subscription_plans%rowtype;
  v_current public.driver_subscriptions%rowtype;
  v_result public.driver_subscriptions%rowtype;
  v_driver_zone_key text;
  v_now timestamptz:=now();
  v_exp timestamptz;
begin
  perform public.admin_assert_environment('production');
  -- E1-20261010 production guard
  perform public.is_admin();
  if not public.is_admin() then raise exception 'No autorizado'; end if;

  select * into v_plan
  from public.driver_subscription_plans
  where id=p_plan_id;
  if not found then raise exception 'Plan no encontrado'; end if;

  select z.zone_key into v_driver_zone_key
  from public.driver_profiles dp
  left join public.service_zones z on z.id=dp.zone_id
  where dp.id=p_driver_id;

  if v_driver_zone_key is not null and v_plan.zone_key<>v_driver_zone_key then
    raise exception 'El plan no pertenece a la zona actual del conductor';
  end if;

  select * into v_current
  from public.driver_subscriptions where driver_id=p_driver_id;

  v_exp:=coalesce(p_expires_at,v_now+make_interval(days=>v_plan.days));

  insert into public.driver_subscriptions(
    driver_id,plan_id,status,started_at,expires_at,updated_at
  )
  values(p_driver_id,v_plan.id,'active',v_now,v_exp,v_now)
  on conflict(driver_id) do update set
    plan_id=excluded.plan_id,
    status='active',
    started_at=v_now,
    expires_at=v_exp,
    updated_at=v_now
  returning * into v_result;

  insert into public.driver_subscription_history(
    driver_id,plan_id,action,previous_expires_at,new_expires_at,notes,created_by
  )
  values(
    p_driver_id,v_plan.id,'admin_set',v_current.expires_at,v_exp,p_notes,auth.uid()
  );

  return v_result;
end;
$$;
