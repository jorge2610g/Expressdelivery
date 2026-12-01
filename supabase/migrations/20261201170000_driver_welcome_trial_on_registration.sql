-- El regalo de bienvenida se da al REGISTRARSE como conductor (alta del perfil),
-- no solo al aprobarlo. Al aprobarlo, los días se cuentan desde la aprobación para
-- que no se gasten mientras se revisan los documentos. Un conductor sin regalo ni
-- historial que se apruebe después (registrado antes) también lo recibe.
create or replace function public.grant_driver_welcome_trial()
returns trigger language plpgsql security definer set search_path to 'public'
as $$
declare
  v_days integer; v_zone_key text; v_plan public.driver_subscription_plans%rowtype; v_exp timestamptz;
  v_last_notes text;
begin
  if new.zone_id is null then return new; end if;
  if tg_op = 'UPDATE' and not (new.approval_status = 'approved' and old.approval_status is distinct from 'approved') then
    return new;
  end if;
  begin
    select s.trial_days, z.zone_key into v_days, v_zone_key
    from public.driver_subscription_zone_settings s
    join public.service_zones z on z.id = s.zone_id
    where s.zone_id = new.zone_id;
    if coalesce(v_days, 0) <= 0 then return new; end if;

    if tg_op = 'UPDATE' then
      select h.notes into v_last_notes from public.driver_subscription_history h
      where h.driver_id = new.id order by h.created_at desc, h.id desc limit 1;
      if v_last_notes like 'Regalo de bienvenida%' then
        v_exp := now() + make_interval(days => v_days);
        update public.driver_subscriptions set started_at = now(), expires_at = v_exp, updated_at = now()
        where driver_id = new.id and status = 'active';
        return new;
      end if;
    end if;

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
drop trigger if exists grant_driver_welcome_trial on public.driver_profiles;
create trigger grant_driver_welcome_trial after insert or update of approval_status on public.driver_profiles
  for each row execute function public.grant_driver_welcome_trial();
