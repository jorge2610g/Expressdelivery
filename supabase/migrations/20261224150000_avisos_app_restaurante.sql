-- Avisos de la app Android de restaurantes (com.expressdelivery.restaurante), con la app cerrada.
-- Camino propio: no usa la tabla notifications ni express-push-dispatch, que siguen igual para
-- viajes, envíos y pasajeros. Un fallo aquí nunca frena un pedido.

create table if not exists public.merchant_push_tokens (
  token text primary key,
  user_id uuid not null references auth.users(id) on delete cascade,
  session_id uuid,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists merchant_push_tokens_user on public.merchant_push_tokens(user_id);
alter table public.merchant_push_tokens enable row level security;
revoke all on public.merchant_push_tokens from public, anon, authenticated;
grant select, insert, update, delete on public.merchant_push_tokens to service_role;

create or replace function public.merchant_push_register_v1(p_token text)
returns void language plpgsql security definer set search_path to 'public' as $$
begin
  if auth.uid() is null or not exists (
    select 1 from public.marketplace_merchant_users u where u.user_id = auth.uid() and u.active) then
    raise exception 'No autorizado';
  end if;
  if length(trim(coalesce(p_token, ''))) not between 20 and 4096 then
    raise exception 'Token inválido';
  end if;
  insert into public.merchant_push_tokens(token, user_id, session_id)
  values (trim(p_token), auth.uid(), nullif(auth.jwt() ->> 'session_id', '')::uuid)
  on conflict (token) do update
    set user_id = excluded.user_id, session_id = excluded.session_id, updated_at = now();
end $$;

create or replace function public.merchant_push_unregister_v1(p_token text)
returns void language sql security definer set search_path to 'public' as $$
  delete from public.merchant_push_tokens where token = trim(p_token) and user_id = auth.uid();
$$;

-- La misma regla del portal (restaurantOrderNeedsAccept): qué pedido suena hasta aceptarlo.
create or replace function public.merchant_order_needs_accept_v1(o public.marketplace_orders)
returns boolean language sql stable set search_path to 'public' as $$
  select o.accepted_at is null and o.created_at > now() - interval '3 hours' and case
    when o.status = 'awaiting_merchant' then true
    when o.status = 'pending' then o.payment_method = 'cash' or o.payment_status = 'paid'
    when o.status in ('confirmed','preparing','ready','searching_driver','driver_assigned')
      then o.payment_method <> 'transfer'
    else false end;
$$;

-- Solo a cuentas activas de ese local, del mismo entorno del pedido y con la sesión abierta.
create or replace function public.merchant_push_send_v1(
  p_order_id uuid, p_merchant_id uuid, p_channel text, p_kind text, p_title text, p_body text)
returns void language plpgsql security definer set search_path to 'public', 'net' as $$
declare v_tokens jsonb; v_secret text;
begin
  select jsonb_agg(t.token) into v_tokens
  from public.merchant_push_tokens t
  join public.marketplace_merchant_users u on u.user_id = t.user_id and u.active and u.merchant_id = p_merchant_id
  join public.account_runtime_bindings b on b.user_id = t.user_id and b.environment = p_channel
  join auth.sessions s on s.id = t.session_id and s.user_id = t.user_id;
  if v_tokens is null then return; end if;
  select webhook_secret into v_secret from public.push_server_config where id = true;
  if v_secret is null then return; end if;
  perform net.http_post(
    url := 'https://zgpijrznvaskgcmauwxx.supabase.co/functions/v1/merchant-push',
    body := jsonb_build_object('tokens', v_tokens, 'data', jsonb_build_object(
      'kind', p_kind, 'order_id', p_order_id, 'title', p_title, 'body', p_body)),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-express-push-secret', v_secret),
    timeout_milliseconds := 5000);
exception when others then
  raise warning 'merchant_push_send_v1: %', sqlerrm;
end $$;

create or replace function public.merchant_push_from_order_v1()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare
  v_code text := '#' || upper(left(new.id::text, 6));
  v_now boolean; v_before boolean := false;
  v_info text;
begin
  v_now := public.merchant_order_needs_accept_v1(new);
  if tg_op = 'UPDATE' then v_before := public.merchant_order_needs_accept_v1(old); end if;
  v_info := v_code || ' · ' || new.currency_code || ' ' || case when new.currency_code = 'CLP'
    then replace(to_char(new.total_amount, 'FM999,999,990'), ',', '.')
    else to_char(new.total_amount, 'FM999999990.00') end;
  if v_now and not v_before then
    perform public.merchant_push_send_v1(new.id, new.merchant_id, new.channel, 'new', '¡Pedido nuevo!',
      v_info || '. Ábrelo para aceptarlo.');
  elsif v_before and not v_now then
    perform public.merchant_push_send_v1(new.id, new.merchant_id, new.channel, 'close', '', '');
  end if;
  if tg_op = 'UPDATE' then
    if new.payment_status = 'under_review' and old.payment_status is distinct from 'under_review' then
      perform public.merchant_push_send_v1(new.id, new.merchant_id, new.channel, 'receipt',
        'Comprobante recibido', v_info || '. Revisa la transferencia.');
    end if;
    if new.status = 'cancelled' and old.status <> 'cancelled'
       and new.cancelled_by is distinct from 'merchant' and (v_before or old.accepted_at is not null) then
      perform public.merchant_push_send_v1(new.id, new.merchant_id, new.channel, 'cancelled',
        'Pedido cancelado', v_code || ' fue cancelado.');
    end if;
  end if;
  return null;
exception when others then
  raise warning 'merchant_push_from_order_v1: %', sqlerrm;
  return null;
end $$;

create or replace function public.merchant_push_from_message_v1()
returns trigger language plpgsql security definer set search_path to 'public' as $$
declare o public.marketplace_orders%rowtype;
begin
  select * into o from public.marketplace_orders where id = new.order_id;
  if found then
    perform public.merchant_push_send_v1(o.id, o.merchant_id, o.channel, 'chat',
      'Mensaje del cliente · #' || upper(left(o.id::text, 6)), left(coalesce(new.body, ''), 160));
  end if;
  return null;
exception when others then
  raise warning 'merchant_push_from_message_v1: %', sqlerrm;
  return null;
end $$;

drop trigger if exists zz_merchant_push on public.marketplace_orders;
create trigger zz_merchant_push after insert or update of status, payment_status, accepted_at
  on public.marketplace_orders for each row execute function public.merchant_push_from_order_v1();
drop trigger if exists zz_merchant_push on public.marketplace_order_messages;
create trigger zz_merchant_push after insert on public.marketplace_order_messages for each row
  when (new.sender_role = 'customer' and new.message_type = 'text')
  execute function public.merchant_push_from_message_v1();

revoke all on function public.merchant_push_register_v1(text), public.merchant_push_unregister_v1(text),
  public.merchant_order_needs_accept_v1(public.marketplace_orders),
  public.merchant_push_send_v1(uuid, uuid, text, text, text, text),
  public.merchant_push_from_order_v1(), public.merchant_push_from_message_v1() from public, anon, authenticated;
grant execute on function public.merchant_push_register_v1(text), public.merchant_push_unregister_v1(text) to authenticated;
