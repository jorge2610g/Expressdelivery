-- Servicio «Probar mi teléfono» para conductores.
-- El conductor pide una notificación de prueba a su propio teléfono para
-- comprobar que le llega, que suena y que las notificaciones están encendidas.
-- Todo con interruptor del panel (apagado por defecto) e historial de cada prueba.
alter table public.app_settings
  add column if not exists driver_phone_test_enabled boolean not null default false;

create table if not exists public.driver_phone_tests (
  id uuid primary key default gen_random_uuid(),
  driver_id uuid not null references public.users(id) on delete cascade,
  channel text not null default 'production',
  origin text not null default 'driver_button',
  notification_id uuid,
  state text not null default 'sent' check (state in ('sent','heard','not_heard')),
  created_at timestamptz not null default now(),
  responded_at timestamptz
);
create index if not exists driver_phone_tests_driver_idx on public.driver_phone_tests(driver_id, created_at desc);
create index if not exists driver_phone_tests_created_idx on public.driver_phone_tests(created_at desc);
alter table public.driver_phone_tests enable row level security;
revoke all on public.driver_phone_tests from public, anon, authenticated;

create or replace function public.admin_driver_phone_test_set_v1(p_enabled boolean)
returns boolean
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if not public.is_admin() then
    raise exception 'No autorizado';
  end if;
  update public.app_settings
     set driver_phone_test_enabled = coalesce(p_enabled, false)
   where id = true;
  return coalesce(p_enabled, false);
end;
$$;
revoke all on function public.admin_driver_phone_test_set_v1(boolean) from public, anon;
grant execute on function public.admin_driver_phone_test_set_v1(boolean) to authenticated;

-- El conductor pide la prueba. Máximo 1 cada 30 segundos y 10 al día.
create or replace function public.driver_phone_test_start_v1()
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_channel text;
  v_test uuid;
  v_notif uuid;
begin
  if v_uid is null then raise exception 'Inicia sesión para probar tu teléfono'; end if;
  if not coalesce((select driver_phone_test_enabled from public.app_settings where id = true), false) then
    raise exception 'La prueba de teléfono no está disponible por ahora';
  end if;
  if not exists (select 1 from public.driver_profiles d where d.id = v_uid) then
    raise exception 'Solo los conductores pueden probar su teléfono';
  end if;
  if exists (select 1 from public.driver_phone_tests t
              where t.driver_id = v_uid and t.created_at > now() - interval '30 seconds') then
    raise exception 'Espera 30 segundos antes de repetir la prueba';
  end if;
  if (select count(*) from public.driver_phone_tests t
       where t.driver_id = v_uid and t.created_at > now() - interval '24 hours') >= 10 then
    raise exception 'Llegaste al máximo de 10 pruebas por día';
  end if;
  select coalesce((select rb.environment from public.account_runtime_bindings rb where rb.user_id = v_uid limit 1), 'production')
    into v_channel;
  insert into public.driver_phone_tests(driver_id, channel, origin)
  values (v_uid, v_channel, 'driver_button') returning id into v_test;
  insert into public.notifications(user_id, title, body, type, channel, metadata)
  values (v_uid, 'Prueba de Express',
          'Si ves este aviso y suena tu teléfono, todo está bien. Abre la app y confirma.',
          'service_message',
          v_channel,
          jsonb_build_object('phone_test_id', v_test, 'phone_test', true, 'channel', v_channel))
  returning id into v_notif;
  update public.driver_phone_tests set notification_id = v_notif where id = v_test;
  return jsonb_build_object('test_id', v_test, 'notification_id', v_notif);
end;
$$;
revoke all on function public.driver_phone_test_start_v1() from public, anon;
grant execute on function public.driver_phone_test_start_v1() to authenticated;

-- El conductor dice si le llegó y sonó.
create or replace function public.driver_phone_test_answer_v1(p_test_id uuid, p_heard boolean)
returns void
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  update public.driver_phone_tests
     set state = case when p_heard then 'heard' else 'not_heard' end,
         responded_at = now()
   where id = p_test_id and driver_id = auth.uid();
  if not found then raise exception 'Prueba no encontrada'; end if;
end;
$$;
revoke all on function public.driver_phone_test_answer_v1(uuid, boolean) from public, anon;
grant execute on function public.driver_phone_test_answer_v1(uuid, boolean) to authenticated;

-- Historial para el panel: quién pidió la prueba, cómo se originó y qué respondió.
create or replace function public.admin_driver_phone_tests_v1(p_channel text, p_limit integer default 100)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_context jsonb;
begin
  if auth.uid() is null or not public.is_admin()
     or p_channel not in ('preview','production')
     or not public.admin_environment_allowed(p_channel) then
    raise exception 'No autorizado';
  end if;
  v_context := public.admin_access_context();
  if coalesce(v_context->>'role','') not in ('super_admin','zone_monitor') then
    raise exception 'Requiere rol administrativo central';
  end if;
  return jsonb_build_object(
    'enabled', coalesce((select driver_phone_test_enabled from public.app_settings where id = true), false),
    'summary', jsonb_build_object(
      'total', (select count(*) from public.driver_phone_tests where channel = p_channel),
      'heard', (select count(*) from public.driver_phone_tests where channel = p_channel and state = 'heard'),
      'not_heard', (select count(*) from public.driver_phone_tests where channel = p_channel and state = 'not_heard'),
      'no_answer', (select count(*) from public.driver_phone_tests where channel = p_channel and state = 'sent')),
    'rows', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.created_at desc)
      from (
        select t.id, t.created_at, t.state, t.origin, t.responded_at,
               coalesce(nullif(trim(u.full_name),''), 'Conductor') as name, u.phone,
               exists (select 1 from public.native_push_tokens n where n.user_id = t.driver_id) as has_push_token,
               (select e.event from public.notification_delivery_events e
                 where e.notification_id = t.notification_id order by e.created_at desc limit 1) as delivery
        from public.driver_phone_tests t
        join public.users u on u.id = t.driver_id
        where t.channel = p_channel
        order by t.created_at desc
        limit greatest(1, least(coalesce(p_limit,100), 300))
      ) x), '[]'::jsonb));
end;
$$;
revoke all on function public.admin_driver_phone_tests_v1(text, integer) from public, anon;
grant execute on function public.admin_driver_phone_tests_v1(text, integer) to authenticated;
