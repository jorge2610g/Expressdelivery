-- Cuando vence la suscripción de un conductor que sigue «en línea», el servidor
-- lo pasa a «fuera de línea» y le envía un aviso (push + notificación dentro de la app).
-- Respeta la regla vigente: solo aplica donde la zona exige suscripción
-- (driver_subscription_allows_dispatch). Nunca toca a quien tiene un viaje o envío activo.
create or replace function public.expire_driver_subscriptions_offline_v1()
returns integer
language plpgsql security definer set search_path to 'public'
as $$
declare
  r record; v_count integer := 0; v_channel text;
begin
  for r in
    select d.id
    from public.driver_profiles d
    where d.online_status = 'online'
      and d.zone_id is not null
      and not public.driver_subscription_allows_dispatch(d.id)
      and not exists (
        select 1 from public.trips t
        where t.driver_id = d.id and t.status not in ('completed','cancelled'))
      and not exists (
        select 1 from public.delivery_requests q
        where q.courier_id = d.id and q.status not in ('delivered','cancelled'))
  loop
    update public.driver_profiles set online_status = 'offline', updated_at = now()
     where id = r.id and online_status = 'online';
    if found then
      v_count := v_count + 1;
      begin
        v_channel := coalesce(public.admin_user_runtime_environment(r.id), 'production');
        insert into public.notifications(user_id, title, body, type, metadata, channel)
        values (
          r.id,
          'Tu plan acaba de vencer',
          'Te desconectamos porque tu suscripción venció. Compra un plan para volver a conectarte y recibir viajes.',
          'driver_subscription_expired',
          jsonb_build_object('channel', v_channel),
          v_channel
        );
      exception when others then null;  -- el aviso nunca debe impedir la desconexión
      end;
    end if;
  end loop;
  return v_count;
end;
$$;
revoke all on function public.expire_driver_subscriptions_offline_v1() from public, anon, authenticated;

select cron.unschedule('expire-driver-subscriptions-offline')
  where exists (select 1 from cron.job where jobname = 'expire-driver-subscriptions-offline');
select cron.schedule(
  'expire-driver-subscriptions-offline',
  '* * * * *',
  $$select public.expire_driver_subscriptions_offline_v1()$$
);
