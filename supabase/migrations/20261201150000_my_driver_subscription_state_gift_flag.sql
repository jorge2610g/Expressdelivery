-- Marca el regalo de bienvenida en el estado de suscripción del conductor.
alter function public.my_driver_subscription_state() rename to my_driver_subscription_state_base;
revoke all on function public.my_driver_subscription_state_base() from public, anon, authenticated;

create or replace function public.my_driver_subscription_state()
returns jsonb language plpgsql stable security definer set search_path to 'public'
as $$
declare
  v_state jsonb;
  v_uid uuid := auth.uid();
  v_gift boolean := false;
  v_days integer;
begin
  v_state := public.my_driver_subscription_state_base();
  select true, round(extract(epoch from (h.new_expires_at - h.created_at)) / 86400.0)::integer
  into v_gift, v_days
  from public.driver_subscription_history h
  where h.driver_id = v_uid
  order by h.created_at desc, h.id desc
  limit 1;
  if not exists (
    select 1 from public.driver_subscription_history h
    where h.driver_id = v_uid and h.notes like 'Regalo de bienvenida%'
      and h.id = (select max(x.id) from public.driver_subscription_history x where x.driver_id = v_uid)
  ) then
    v_gift := false; v_days := null;
  end if;
  return v_state || jsonb_build_object('is_welcome_gift', coalesce(v_gift, false), 'gift_days', v_days);
end;
$$;
revoke all on function public.my_driver_subscription_state() from public, anon;
grant execute on function public.my_driver_subscription_state() to authenticated;
