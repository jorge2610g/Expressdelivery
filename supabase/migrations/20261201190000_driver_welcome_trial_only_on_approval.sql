-- El regalo de bienvenida se da solo cuando el conductor es APROBADO, no al registrarse.
-- Deja sin efecto el alta automática de 20261201170000 y bloquea el regalo manual a pendientes.
drop trigger if exists grant_driver_welcome_trial on public.driver_profiles;
create trigger grant_driver_welcome_trial after update of approval_status on public.driver_profiles
  for each row execute function public.grant_driver_welcome_trial();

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
      end if;
    end if;
  exception when others then null;
  end;
  return new;
end;
$$;
-- (admin_driver_welcome_gift_grant_v1 ahora exige approval_status = 'approved'; ver historial de migraciones aplicadas.)
