-- Avisos de la app Android del panel (com.expressdelivery.admin), con la app cerrada.
-- Mismo camino que los avisos del local (función merchant-push): no usa la tabla notifications ni
-- express-push-dispatch, y un fallo aquí nunca frena un viaje, un pedido ni un pago.

create table if not exists public.admin_push_tokens (
  token text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  session_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists admin_push_tokens_user on public.admin_push_tokens(user_id);

-- Lo ya avisado por el repaso de cada minuto, para no repetirlo.
create table if not exists public.admin_push_sent (
  key text primary key,
  created_at timestamptz not null default now()
);
alter table public.admin_push_tokens enable row level security;
alter table public.admin_push_sent enable row level security;
revoke all on public.admin_push_tokens, public.admin_push_sent from public, anon, authenticated;
grant select, insert, update, delete on public.admin_push_tokens, public.admin_push_sent to service_role;

create or replace function public.admin_push_register_v1(p_token text)
returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if coalesce((public.admin_access_context() ->> 'allowed')::boolean, false) is not true then
    raise exception 'No autorizado';
  end if;
  if length(trim(coalesce(p_token, ''))) not between 20 and 4096 then
    raise exception 'Token inválido';
  end if;
  insert into public.admin_push_tokens(token, user_id, session_id)
  values (trim(p_token), auth.uid(), nullif(auth.jwt() ->> 'session_id', '')::uuid)
  on conflict (token) do update
    set user_id = excluded.user_id, session_id = excluded.session_id, updated_at = now();
end $$;

create or replace function public.admin_push_unregister_v1(p_token text)
returns void language sql security definer set search_path to 'public' as $$
  delete from public.admin_push_tokens where token = trim(p_token) and user_id = auth.uid();
$$;

-- Quién lo recibe: administradores con acceso a ese entorno y, en Producción, el operador de esa zona
-- que tenga el permiso. p_perm nulo = solo administradores. Siempre con la sesión abierta.
create or replace function public.admin_push_send_v1(
  p_key text, p_channel text, p_zone_id uuid, p_perm text, p_kind text, p_ref text, p_title text, p_body text)
returns void language plpgsql security definer set search_path to 'public', 'net' as $$
declare v_tokens jsonb; v_secret text; v_country text; v_zone text;
begin
  select jsonb_agg(t.token) into v_tokens
  from public.admin_push_tokens t
  join public.admin_users a on a.user_id = t.user_id and a.active
  join public.users u on u.id = t.user_id and u.account_status = 'active'
  join auth.sessions s on s.id = t.session_id and s.user_id = t.user_id
  where (a.access_role = 'super_admin'
         and case when p_channel = 'preview' then a.allow_preview else a.allow_production end)
     or (a.access_role = 'operator' and p_channel = 'production' and a.allow_production
         and a.zone_id = p_zone_id and p_perm = any(a.allowed_permissions));
  if v_tokens is null then return; end if;
  select webhook_secret into v_secret from public.push_server_config where id = true;
  if v_secret is null then return; end if;
  if p_key is not null then
    insert into public.admin_push_sent(key) values (p_key) on conflict do nothing;
    if not found then return; end if;
  end if;
  select upper(z.country_code), coalesce(nullif(trim(z.city), ''), z.name) into v_country, v_zone
  from public.service_zones z where z.id = p_zone_id;
  perform net.http_post(
    url := 'https://zgpijrznvaskgcmauwxx.supabase.co/functions/v1/merchant-push',
    body := jsonb_build_object('app', 'admin', 'tokens', v_tokens, 'data', jsonb_build_object(
      'kind', p_kind, 'ref', p_ref, 'channel', p_channel, 'zone_id', p_zone_id, 'country', v_country,
      'title', case when p_channel = 'preview' then 'PRUEBA · ' else '' end || p_title,
      'body', concat_ws(' · ', nullif(p_body, ''), v_zone))),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-express-push-secret', v_secret),
    timeout_milliseconds := 5000);
exception when others then
  raise warning 'admin_push_send_v1: %', sqlerrm;
end $$;

create or replace function public.admin_push_money_v1(p_amount numeric, p_currency text)
returns text language sql immutable set search_path to 'public' as $$
  select p_currency || ' ' || case when p_currency = 'CLP'
    then replace(to_char(p_amount, 'FM999,999,990'), ',', '.') else to_char(p_amount, 'FM999999990.00') end;
$$;

-- Zona de una persona: la del conductor o la última donde usó la app.
create or replace function public.admin_push_user_zone_v1(p_user uuid)
returns uuid language sql stable security definer set search_path to 'public' as $$
  select coalesce(d.zone_id, u.last_zone_id) from public.users u
  left join public.driver_profiles d on d.id = u.id where u.id = p_user;
$$;

-- El motivo con que se cancela un envío o pedido solo iba en el aviso al cliente; ahora queda guardado.
alter table public.delivery_status_history add column if not exists reason text;

create or replace function public.delivery_status_history_reason_v1()
returns trigger language plpgsql set search_path to 'public' as $$
begin
  new.reason := coalesce(new.reason, nullif(trim(current_setting('app.cancel_reason', true)), ''));
  return new;
end $$;
drop trigger if exists delivery_status_history_reason on public.delivery_status_history;
create trigger delivery_status_history_reason before insert on public.delivery_status_history
  for each row when (new.status = 'cancelled') execute function public.delivery_status_history_reason_v1();

-- Igual que estaba; solo deja el motivo a mano para el historial.
create or replace function public.cancel_delivery_v2(p_delivery_id uuid, p_reason text default null::text, p_channel text default 'production'::text)
returns void language plpgsql security definer set search_path to 'public' as $$
declare v_channel text:=public.normalize_runtime_channel(p_channel);
begin
  if not exists(
    select 1 from public.delivery_requests
    where id=p_delivery_id and channel=v_channel
  ) then raise exception 'Delivery fuera del entorno seleccionado'; end if;
  perform set_config('app.runtime_channel',v_channel,true);
  perform set_config('app.cancel_reason',coalesce(p_reason,''),true);
  perform public.cancel_delivery(p_delivery_id,p_reason);
  perform set_config('app.cancel_reason','',true);
end;
$$;

-- Lo que se avisa al instante: SOS, soporte, billetera, cambios que pide un conductor y servicios que suelta.
create or replace function public.admin_push_event_v1()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare v_name text; v_channel text; v_zone uuid; v_what text; v_merchant text; v_reason text;
begin
  if not exists (select 1 from public.admin_push_tokens) then return null; end if;

  if tg_table_name = 'emergency_events' then
    select coalesce(t.channel, d.channel, public.admin_user_runtime_environment(new.user_id)),
           coalesce(r.zone_id, public.service_zone_id_for_point(d.pickup_latitude::numeric, d.pickup_longitude::numeric),
                    public.admin_push_user_zone_v1(new.user_id)), u.full_name
      into v_channel, v_zone, v_name
    from public.users u
    left join public.trips t on t.id = new.trip_id
    left join public.ride_requests r on r.id = t.ride_request_id
    left join public.delivery_requests d on d.id = new.delivery_id
    where u.id = new.user_id;
    if tg_op = 'UPDATE' then
      perform public.admin_push_send_v1(null, v_channel, v_zone, 'safety_sos.view', 'close_sos', new.id::text, '', '');
    else
      perform public.admin_push_send_v1(null, v_channel, v_zone, 'safety_sos.view', 'sos', new.id::text,
        'Alerta SOS', coalesce(nullif(trim(v_name), ''), 'Usuario') || ' pidió ayuda'
          || case when new.trip_id is not null then ' en un viaje' else ' en una entrega' end);
    end if;

  elsif tg_table_name = 'support_messages' then
    select full_name into v_name from public.users where id = new.user_id;
    perform public.admin_push_send_v1(null, case when public.comm_user_in_channel(new.user_id, 'preview') then 'preview' else 'production' end,
      public.admin_push_user_zone_v1(new.user_id), null, 'support', new.user_id::text,
      'Soporte · ' || coalesce(nullif(trim(v_name), ''), 'Usuario'), left(coalesce(new.body, ''), 160));

  elsif tg_table_name = 'wallet_topup_requests' then
    select full_name into v_name from public.users where id = new.user_id;
    perform public.admin_push_send_v1(null, public.admin_user_runtime_environment(new.user_id),
      public.admin_push_user_zone_v1(new.user_id), 'payments.adjust_wallet', 'topup', new.id::text, 'Recarga por aprobar',
      coalesce(nullif(trim(v_name), ''), 'Usuario') || ' · ' || public.admin_push_money_v1(new.amount, new.currency));

  elsif tg_table_name = 'wallet_withdrawal_requests' then
    select full_name into v_name from public.users where id = new.user_id;
    perform public.admin_push_send_v1(null, new.channel, public.admin_push_user_zone_v1(new.user_id),
      'payments.adjust_wallet', 'withdrawal', new.id::text, 'Retiro por pagar',
      coalesce(nullif(trim(v_name), ''), 'Usuario') || ' · ' || public.admin_push_money_v1(new.amount, new.currency));

  elsif tg_table_name = 'driver_profile_change_requests' then
    select full_name into v_name from public.users where id = new.driver_id;
    perform public.admin_push_send_v1(null, public.admin_user_runtime_environment(new.driver_id),
      public.admin_push_user_zone_v1(new.driver_id), 'drivers.edit', 'change', new.id::text,
      case new.kind when 'photo' then 'Un conductor quiere cambiar su foto'
                    when 'name' then 'Un conductor quiere cambiar su nombre'
                    else 'Un conductor quiere cambiar su teléfono' end,
      coalesce(nullif(trim(v_name), ''), 'Conductor'));

  elsif tg_table_name = 'delivery_status_history' then
    -- El repartidor soltó un pedido o envío que ya había aceptado.
    select u.full_name, d.channel, coalesce(o.zone_id,
             public.service_zone_id_for_point(d.pickup_latitude::numeric, d.pickup_longitude::numeric)),
           case when d.marketplace_order_id is null then 'un envío' else 'el pedido #' || upper(left(d.marketplace_order_id::text, 6)) end,
           m.name
      into v_name, v_channel, v_zone, v_what, v_merchant
    from public.delivery_requests d join public.users u on u.id = d.courier_id
    left join public.marketplace_orders o on o.id = d.marketplace_order_id
    left join public.marketplace_merchants m on m.id = o.merchant_id
    where d.id = new.delivery_id and d.courier_id = new.changed_by;
    if v_name is null and v_channel is null then return null; end if;
    perform public.admin_push_send_v1(null, v_channel, v_zone, 'delivery.view', 'dropped', new.delivery_id::text,
      coalesce(nullif(trim(v_name), ''), 'El repartidor') || ' soltó ' || v_what,
      concat_ws(' · ', 'Motivo: ' || coalesce(new.reason, 'sin motivo'), v_merchant));

  elsif tg_table_name = 'trip_status_history' then
    select u.full_name, t.channel, r.zone_id, case when r.service_mode = 'parcel' then 'un envío' else 'un viaje' end,
           t.cancellation_reason
      into v_name, v_channel, v_zone, v_what, v_reason
    from public.trips t join public.users u on u.id = t.driver_id
    join public.ride_requests r on r.id = t.ride_request_id
    where t.id = new.trip_id and t.driver_id = new.changed_by;
    if v_channel is null then return null; end if;
    perform public.admin_push_send_v1(null, v_channel, v_zone, 'trips.view', 'trip_dropped', new.trip_id::text,
      coalesce(nullif(trim(v_name), ''), 'El conductor') || ' canceló ' || v_what,
      'Motivo: ' || coalesce(nullif(trim(v_reason), ''), 'sin motivo'));
  end if;
  return null;
exception when others then
  raise warning 'admin_push_event_v1 %: %', tg_table_name, sqlerrm;
  return null;
end $$;

drop trigger if exists zz_admin_push on public.emergency_events;
create trigger zz_admin_push after insert on public.emergency_events
  for each row execute function public.admin_push_event_v1();
drop trigger if exists zz_admin_push_close on public.emergency_events;
create trigger zz_admin_push_close after update of status on public.emergency_events for each row
  when (old.status not in ('resolved', 'closed') and new.status in ('resolved', 'closed'))
  execute function public.admin_push_event_v1();
drop trigger if exists zz_admin_push on public.support_messages;
create trigger zz_admin_push after insert on public.support_messages for each row
  when (new.sender_role = 'user') execute function public.admin_push_event_v1();
drop trigger if exists zz_admin_push on public.wallet_topup_requests;
create trigger zz_admin_push after insert on public.wallet_topup_requests for each row
  when (new.status = 'pending') execute function public.admin_push_event_v1();
drop trigger if exists zz_admin_push on public.wallet_withdrawal_requests;
create trigger zz_admin_push after insert on public.wallet_withdrawal_requests for each row
  when (new.status = 'pending') execute function public.admin_push_event_v1();
drop trigger if exists zz_admin_push on public.driver_profile_change_requests;
create trigger zz_admin_push after insert on public.driver_profile_change_requests for each row
  when (new.status = 'pending') execute function public.admin_push_event_v1();

drop trigger if exists zz_admin_push on public.delivery_status_history;
create trigger zz_admin_push after insert on public.delivery_status_history for each row
  when (new.status = 'cancelled') execute function public.admin_push_event_v1();
drop trigger if exists zz_admin_push on public.trip_status_history;
create trigger zz_admin_push after insert on public.trip_status_history for each row
  when (new.status = 'cancelled') execute function public.admin_push_event_v1();

-- Lo que se avisa por tiempo de espera. Se revisa cada minuto y cada caso se avisa una sola vez.
create or replace function public.admin_push_tick_v1()
returns void language plpgsql security definer set search_path to 'public' as $$
declare r record;
begin
  if not exists (select 1 from public.admin_push_tokens) then return; end if;
  delete from public.admin_push_sent where created_at < now() - interval '30 days';

  -- Pedidos y envíos sin repartidor después de 5 minutos. Con ofertas por elegir, decide el cliente.
  for r in
    select d.id, d.channel, d.pickup_address, o.id as order_id, m.name as merchant,
           coalesce(o.zone_id, public.service_zone_id_for_point(d.pickup_latitude::numeric, d.pickup_longitude::numeric)) as zone_id
    from public.delivery_requests d
    left join public.marketplace_orders o on o.id = d.marketplace_order_id
    left join public.marketplace_merchants m on m.id = o.merchant_id
    where d.status = 'searching' and d.courier_id is null
      and d.created_at between now() - interval '3 hours' and now() - interval '5 minutes'
      and not exists (select 1 from public.admin_push_sent s where s.key = 'courier:' || d.id)
      and not exists (select 1 from public.delivery_driver_offers f
        where f.delivery_id = d.id and f.status = 'pending' and (f.expires_at is null or f.expires_at > now()))
  loop
    perform public.admin_push_send_v1('courier:' || r.id, r.channel, r.zone_id, 'delivery.view', 'courier', r.id::text,
      case when r.order_id is null then 'Envío' else 'Pedido' end || ' sin repartidor',
      '#' || upper(left(coalesce(r.order_id, r.id)::text, 6)) || ' · ' || coalesce(r.merchant, r.pickup_address, ''));
  end loop;

  -- Local que no acepta el pedido en 5 minutos.
  for r in
    select o.id, o.channel, o.zone_id, m.name as merchant
    from public.marketplace_orders o join public.marketplace_merchants m on m.id = o.merchant_id
    where o.accepted_at is null and o.status not in ('delivered', 'cancelled')
      and o.created_at > now() - interval '3 hours' and o.updated_at <= now() - interval '5 minutes'
      and public.merchant_order_needs_accept_v1(o)
      and not exists (select 1 from public.admin_push_sent s where s.key = 'merchant:' || o.id)
  loop
    perform public.admin_push_send_v1('merchant:' || r.id, r.channel, r.zone_id, 'delivery_orders.view', 'merchant', r.id::text,
      'El local no responde', r.merchant || ' no acepta el pedido #' || upper(left(r.id::text, 6)));
  end loop;

  -- Conductor nuevo: se espera 5 minutos por si la aprobación automática lo resuelve sola.
  for r in
    select d.id, d.zone_id, u.full_name, d.onboarding_completed_at as at
    from public.driver_profiles d join public.users u on u.id = d.id
    where d.approval_status = 'pending'
      and d.onboarding_completed_at between now() - interval '1 day' and now() - interval '5 minutes'
  loop
    perform public.admin_push_send_v1('driver:' || r.id || ':' || extract(epoch from r.at)::bigint,
      public.admin_user_runtime_environment(r.id), r.zone_id, 'drivers.approve', 'driver', r.id::text,
      'Conductor nuevo por revisar', coalesce(nullif(trim(r.full_name), ''), 'Conductor'));
  end loop;

  -- Documentos de un conductor ya registrado que siguen pendientes o con un caso por revisar. Un aviso por archivo subido.
  for r in
    select d.driver_id, p.zone_id, u.full_name,
           string_agg(distinct coalesce(q.label, 'Documento'), ', ') as labels,
           md5(string_agg(concat_ws('|', d.id, d.front_object_path, d.back_object_path, d.selfie_object_path), '|' order by d.id)) as sig
    from public.driver_documents d
    join public.driver_profiles p on p.id = d.driver_id and p.approval_status <> 'pending'
    join public.users u on u.id = d.driver_id
    left join public.driver_document_requirements q on q.id = d.requirement_id
    left join lateral (select min(c.created_at) as at from public.document_review_cases c
      where c.document_id = d.id and c.status = 'pending') c on true
    where (d.status = 'pending' or c.at is not null)
      and coalesce(c.at, d.updated_at) between now() - interval '1 day' and now() - interval '5 minutes'
      and coalesce(d.front_object_path, d.back_object_path, d.selfie_object_path) is not null
    group by 1, 2, 3
  loop
    perform public.admin_push_send_v1('document:' || r.driver_id || ':' || r.sig,
      public.admin_user_runtime_environment(r.driver_id), r.zone_id, 'drivers.review_documents', 'document', r.driver_id::text,
      'Documento por revisar', coalesce(nullif(trim(r.full_name), ''), 'Conductor') || ' · ' || r.labels);
  end loop;
exception when others then
  raise warning 'admin_push_tick_v1: %', sqlerrm;
end $$;

revoke all on function public.admin_push_register_v1(text), public.admin_push_unregister_v1(text),
  public.admin_push_send_v1(text, text, uuid, text, text, text, text, text),
  public.admin_push_money_v1(numeric, text), public.admin_push_user_zone_v1(uuid),
  public.admin_push_event_v1(), public.admin_push_tick_v1(),
  public.delivery_status_history_reason_v1() from public, anon, authenticated;
grant execute on function public.admin_push_register_v1(text), public.admin_push_unregister_v1(text) to authenticated;

select cron.schedule('admin-push-tick', '* * * * *', 'select public.admin_push_tick_v1()');
