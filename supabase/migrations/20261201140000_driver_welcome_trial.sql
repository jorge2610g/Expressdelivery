-- Regalo de bienvenida: los conductores nuevos reciben N días de suscripción gratis
-- al ser aprobados. N se edita por zona desde el panel (0 = sin regalo).
alter table public.driver_subscription_zone_settings
  add column if not exists trial_days integer not null default 0
  check (trial_days between 0 and 365);

-- Un plan desactivado para compra por el conductor sigue valiendo si lo asigna el administrador.
create or replace function public.driver_subscription_allows_dispatch(p_driver_id uuid)
returns boolean language plpgsql stable security definer set search_path to 'public'
as $$
declare
  v_zone_id uuid; v_group uuid; v_enforce boolean := false;
begin
  if p_driver_id is null then return false; end if;
  select dp.zone_id into v_zone_id from public.driver_profiles dp where dp.id = p_driver_id;
  if v_zone_id is null then return true; end if;
  v_group := public.subscription_group_for_driver(p_driver_id, v_zone_id);
  select f.enforce_access into v_enforce from public.subscription_group_flags(v_zone_id, v_group) f;
  if not coalesce(v_enforce, false) then return true; end if;
  return exists(
    select 1 from public.driver_zone_subscriptions s
    join public.driver_subscription_plans p on p.id = s.plan_id
    join public.service_zones z on z.id = s.zone_id
    where s.driver_id = p_driver_id and s.zone_id = v_zone_id
      and s.status = 'active' and s.expires_at > now()
      and p.zone_key = z.zone_key
  );
end;
$$;

create or replace function public.admin_driver_trial_days_get_v1(p_zone_key text)
returns integer language plpgsql stable security definer set search_path to 'public'
as $$
declare v integer;
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  select s.trial_days into v from public.driver_subscription_zone_settings s
  join public.service_zones z on z.id = s.zone_id
  where z.zone_key = lower(trim(p_zone_key));
  return coalesce(v, 0);
end;
$$;

create or replace function public.admin_driver_trial_days_set_v1(p_zone_key text, p_days integer)
returns integer language plpgsql security definer set search_path to 'public'
as $$
declare v_zone uuid; v_days integer := coalesce(p_days, 0);
begin
  perform public.admin_assert_environment('production');
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  if v_days < 0 or v_days > 365 then raise exception 'Los días deben estar entre 0 y 365'; end if;
  select id into v_zone from public.service_zones
  where zone_key = lower(trim(p_zone_key)) and active = true limit 1;
  if v_zone is null then raise exception 'Zona no encontrada'; end if;
  insert into public.driver_subscription_zone_settings(zone_id, trial_days, updated_at, updated_by)
  values (v_zone, v_days, now(), auth.uid())
  on conflict (zone_id) do update set trial_days = excluded.trial_days,
    updated_at = now(), updated_by = auth.uid();
  return v_days;
end;
$$;
revoke all on function public.admin_driver_trial_days_get_v1(text), public.admin_driver_trial_days_set_v1(text,integer) from public, anon;
grant execute on function public.admin_driver_trial_days_get_v1(text), public.admin_driver_trial_days_set_v1(text,integer) to authenticated;

create or replace function public.grant_driver_welcome_trial()
returns trigger language plpgsql security definer set search_path to 'public'
as $$
declare
  v_days integer; v_zone_key text; v_plan public.driver_subscription_plans%rowtype; v_exp timestamptz;
begin
  if new.approval_status = 'approved' and old.approval_status is distinct from 'approved'
     and new.zone_id is not null then
    begin
      select s.trial_days, z.zone_key into v_days, v_zone_key
      from public.driver_subscription_zone_settings s
      join public.service_zones z on z.id = s.zone_id
      where s.zone_id = new.zone_id;
      if coalesce(v_days, 0) > 0
         and not exists (select 1 from public.driver_subscriptions where driver_id = new.id)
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
  end if;
  return new;
end;
$$;
drop trigger if exists grant_driver_welcome_trial on public.driver_profiles;
create trigger grant_driver_welcome_trial after update of approval_status on public.driver_profiles
  for each row execute function public.grant_driver_welcome_trial();

-- Valor inicial: 1 semana en las zonas existentes.
update public.driver_subscription_zone_settings set trial_days = 7 where trial_days = 0;
