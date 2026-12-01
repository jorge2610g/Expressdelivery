-- Panel: quitar la suscripción vigente de un conductor.
create or replace function public.admin_driver_subscription_remove_v1(p_driver_id uuid, p_channel text default 'production', p_notes text default null)
returns timestamptz
language plpgsql security definer set search_path to 'public'
as $$
declare
  v_channel text := lower(trim(coalesce(p_channel, '')));
  v_cur public.driver_subscriptions%rowtype;
  v_now timestamptz := now();
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  if not public.admin_environment_allowed(v_channel)
     or public.admin_user_runtime_environment(p_driver_id) <> v_channel then
    raise exception 'La cuenta de conductor no pertenece al entorno seleccionado';
  end if;
  select * into v_cur from public.driver_subscriptions where driver_id = p_driver_id;
  if not found or v_cur.expires_at is null or v_cur.expires_at <= v_now then
    raise exception 'Este conductor no tiene una suscripción vigente para quitar';
  end if;

  update public.driver_subscriptions set expires_at = v_now, updated_at = v_now
  where driver_id = p_driver_id;

  insert into public.driver_subscription_history(driver_id, plan_id, action, previous_expires_at, new_expires_at, notes, created_by)
  values (p_driver_id, v_cur.plan_id, 'admin_remove', v_cur.expires_at, v_now,
          coalesce(nullif(trim(p_notes), ''), 'Suscripción quitada desde el panel'), auth.uid());

  update public.driver_profiles dp set online_status = 'offline', updated_at = v_now
  where dp.id = p_driver_id and dp.online_status = 'online'
    and not public.driver_subscription_allows_dispatch(dp.id);

  return v_now;
end;
$$;
revoke all on function public.admin_driver_subscription_remove_v1(uuid, text, text) from public, anon;
grant execute on function public.admin_driver_subscription_remove_v1(uuid, text, text) to authenticated;
