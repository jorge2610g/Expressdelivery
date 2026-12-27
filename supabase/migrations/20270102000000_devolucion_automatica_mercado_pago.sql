-- Devolución automática por Mercado Pago cuando el local cancela un pedido pagado (propietario, 27-12-2026).
--  * Sin repartidor: se devuelve el total solo. Con repartidor: el local elige, una sola vez.
--  * «Devuelto» solo con la confirmación de Mercado Pago; si falla, aviso al administrador.
--  * Interruptor por alcance marketplace_auto_refund_enabled: Prueba encendido, Producción apagado.
-- Envía y confirma la función marketplace-refund-worker (se despliega aparte).

-- ---------------------------------------------------------------- 1. Interruptor
do $do$
declare v_def text := pg_get_functiondef('public.feature_switch_scoped_keys_v1()'::regprocedure);
  v_antes text := $a$'driver_work_modes_enabled'$a$;
begin
  if position('marketplace_auto_refund_enabled' in v_def) > 0 then return; end if;
  if (length(v_def) - length(replace(v_def, v_antes, ''))) / length(v_antes) <> 1 then
    raise exception 'feature_switch_scoped_keys_v1 cambió';
  end if;
  execute replace(v_def, v_antes, v_antes || $b$,
    'marketplace_auto_refund_enabled'$b$);
end $do$;

insert into public.feature_switch_scopes(switch_key, environment, country_code, zone_id, enabled)
select 'marketplace_auto_refund_enabled', 'preview', null, null, true
 where not exists (select 1 from public.feature_switch_scopes s
                    where s.switch_key = 'marketplace_auto_refund_enabled' and s.environment = 'preview'
                      and s.country_code is null and s.zone_id is null);

-- ---------------------------------------------------------------- 2. Datos del envío
alter table public.marketplace_order_refunds
  add column if not exists auto boolean not null default false,
  add column if not exists next_attempt_at timestamptz,
  add column if not exists locked_until timestamptz,
  add column if not exists sent_at timestamptz,
  add column if not exists rejections integer not null default 0,
  -- Fallos seguidos sin respuesta. «attempts» cuenta también las consultas de una devolución en curso.
  add column if not exists retries integer not null default 0;

-- ---------------------------------------------------------------- 3. Envío a la función
create or replace function public.marketplace_refund_send_v1(p_order_id uuid)
returns void language plpgsql security definer set search_path to 'public', 'net' as $f$
declare v_secret text;
begin
  select webhook_secret into v_secret from public.push_server_config where id = true;
  if v_secret is null then return; end if;
  perform net.http_post(
    url := 'https://zgpijrznvaskgcmauwxx.supabase.co/functions/v1/marketplace-refund-worker',
    body := jsonb_build_object('order_id', p_order_id),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-express-push-secret', v_secret),
    timeout_milliseconds := 5000);
exception when others then
  -- Nunca impide cancelar: el repaso de cada minuto lo vuelve a intentar.
  raise warning 'marketplace_refund_send_v1: %', sqlerrm;
end $f$;
revoke all on function public.marketplace_refund_send_v1(uuid) from public, anon, authenticated;

create or replace function public.marketplace_refund_tick_v1()
returns void language plpgsql security definer set search_path to 'public' as $f$
declare r record;
begin
  for r in
    select f.order_id from public.marketplace_order_refunds f
    join public.marketplace_orders o on o.id = f.order_id
    where f.status = 'processing' and f.next_attempt_at <= now()
      and (f.locked_until is null or f.locked_until <= now())
      and o.status = 'cancelled' and o.payment_status = 'paid'
      and o.payment_method = 'mercado_pago' and o.provider_reference is not null
    order by f.next_attempt_at limit 20
  loop
    perform public.marketplace_refund_send_v1(r.order_id);
  end loop;
end $f$;
revoke all on function public.marketplace_refund_tick_v1() from public, anon, authenticated;

select cron.schedule('marketplace-refund-tick', '* * * * *', 'select public.marketplace_refund_tick_v1()');

-- ---------------------------------------------------------------- 4. Cancelar el local
drop function if exists public.marketplace_merchant_cancel_order_v1(uuid, text);

create or replace function public.marketplace_merchant_cancel_order_v1(
  p_order_id uuid, p_reason text, p_refund text default null)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_uid uuid := auth.uid();
  v_delivery uuid;
  v_courier uuid;
  v_reason text := left(trim(coalesce(p_reason, '')), 200);
  v_status text;
  v_has_courier boolean;
  v_code text;
  o public.marketplace_orders%rowtype;
  d public.delivery_requests%rowtype;
begin
  if v_uid is null then raise exception 'No autorizado'; end if;
  if v_reason = '' then raise exception 'Elige un motivo'; end if;
  if p_refund is not null and p_refund not in ('yes', 'no') then raise exception 'Respuesta de reembolso inválida'; end if;
  -- Primero la entrega y después el pedido, en el mismo orden que el repartidor al avanzar.
  select delivery_request_id into v_delivery from public.marketplace_orders where id = p_order_id;
  if v_delivery is not null then
    select * into d from public.delivery_requests where id = v_delivery for update;
  end if;
  select * into o from public.marketplace_orders where id = p_order_id for update;
  if o.id is null then raise exception 'Pedido no encontrado'; end if;
  if not public.is_admin() and not (
    public.marketplace_is_merchant_member(o.merchant_id)
    and exists (select 1 from public.account_runtime_bindings b
                where b.user_id = v_uid and b.environment = o.channel)) then
    raise exception 'No autorizado';
  end if;
  if o.status = 'cancelled' then
    return jsonb_build_object('ok', true, 'refund_status',
      (select f.status from public.marketplace_order_refunds f where f.order_id = o.id));
  end if;
  if o.status in ('picked_up','delivering','delivered')
     or coalesce(d.status, '') in ('picked_up','in_transit','delivered') then
    raise exception 'El repartidor ya retiró el pedido: no se puede cancelar';
  end if;
  if o.delivery_request_id is distinct from v_delivery then
    raise exception 'El pedido acaba de cambiar. Intenta de nuevo';
  end if;

  -- La devolución se anota ANTES de cambiar el estado: el aviso al cliente la lee.
  if o.payment_status = 'paid' and o.payment_method = 'mercado_pago' and o.collector = 'merchant'
     and public.feature_switch_enabled_v1('marketplace_auto_refund_enabled', o.customer_id, o.zone_id, o.channel) then
    v_has_courier := o.assigned_driver_id is not null or d.courier_id is not null;
    v_status := case when not v_has_courier or p_refund = 'yes' then 'processing'
                     when p_refund = 'no' then 'none' else 'pending' end;
    insert into public.marketplace_order_refunds(
      order_id, status, amount, decided_by, decided_at, auto, next_attempt_at)
    values (o.id, v_status, o.total_amount,
      case when v_status <> 'pending' then v_uid end, case when v_status <> 'pending' then now() end,
      v_status = 'processing', case when v_status = 'processing' then now() end)
    on conflict (order_id) do nothing;
    if not found then
      select f.status into v_status from public.marketplace_order_refunds f where f.order_id = o.id;
    else
      v_code := '#' || upper(left(o.id::text, 6));
      if v_status = 'none' then
        perform public.admin_push_send_v1('refund-none:' || o.id, o.channel, o.zone_id, null,
          'refund', o.id::text, 'El local canceló sin reembolsar', 'El cliente ya había pagado · ' || v_code);
      elsif v_status = 'pending' then
        perform public.admin_push_send_v1('refund:' || o.id, o.channel, o.zone_id, null,
          'refund', o.id::text, 'Reembolso por decidir', 'El local canceló un pedido pagado · ' || v_code);
      end if;
    end if;
  end if;

  update public.marketplace_orders
  set status = 'cancelled', cancel_reason = v_reason, cancelled_by = 'merchant',
      accepted_at = coalesce(accepted_at, now()), completed_at = now(), updated_at = now()
  where id = p_order_id;

  if d.id is not null and d.status in ('searching','accepted') then
    v_courier := d.courier_id;
    update public.delivery_requests set status = 'cancelled', updated_at = now() where id = d.id;
    insert into public.delivery_status_history(delivery_id, status, changed_by) values (d.id, 'cancelled', v_uid);
    if v_courier is not null then
      update public.driver_profiles set online_status = 'online', updated_at = now()
      where id = v_courier and approval_status = 'approved';
      insert into public.notifications(user_id, title, body, type)
      values (v_courier, 'Pedido cancelado', 'El local canceló el pedido. Motivo: ' || v_reason, 'delivery_cancelled');
    end if;
  end if;

  insert into public.marketplace_order_messages(order_id, sender_id, sender_role, message_type, body)
  values (p_order_id, v_uid, 'system', 'system', 'El local canceló el pedido. Motivo: ' || v_reason);

  if v_status = 'processing' then perform public.marketplace_refund_send_v1(p_order_id); end if;
  return jsonb_build_object('ok', true, 'refund', o.payment_status = 'paid', 'refund_status', v_status);
end $f$;
revoke all on function public.marketplace_merchant_cancel_order_v1(uuid, text, text) from public, anon;
grant execute on function public.marketplace_merchant_cancel_order_v1(uuid, text, text) to authenticated;

-- ---------------------------------------------------------------- 5. Aviso al cliente
-- Nulo = sin devolución anotada: queda el texto de siempre.
create or replace function public.marketplace_refund_cancel_text_v1(p_order_id uuid) returns text
language sql stable security definer set search_path to 'public' as $f$
  select case r.status when 'processing' then ' Te devolveremos lo que pagaste.'
    when 'none' then public.marketplace_refund_text_v1(p_order_id)
    when 'pending' then ' Express revisará la devolución.' end
  from public.marketplace_order_refunds r where r.order_id = p_order_id;
$f$;
revoke all on function public.marketplace_refund_cancel_text_v1(uuid) from public, anon;
grant execute on function public.marketplace_refund_cancel_text_v1(uuid) to authenticated, service_role;

do $do$
declare v_def text := pg_get_functiondef('public.marketplace_order_status_notification()'::regprocedure);
  v_antes text := $a$case when new.payment_status = 'paid' then ' Te devolverán lo que pagaste.' else '' end$a$;
begin
  if position('marketplace_refund_cancel_text_v1' in v_def) > 0 then return; end if;
  if (length(v_def) - length(replace(v_def, v_antes, ''))) / length(v_antes) <> 1 then
    raise exception 'marketplace_order_status_notification cambió';
  end if;
  execute replace(v_def, v_antes,
    $b$case when new.payment_status = 'paid' then coalesce(public.marketplace_refund_cancel_text_v1(new.id), ' Te devolverán lo que pagaste.') else '' end$b$);
end $do$;

-- ---------------------------------------------------------------- 6. Tomar y cerrar un envío
create or replace function public.service_order_refund_claim_v1(p_order_id uuid)
returns jsonb language plpgsql security definer set search_path to 'public' as $f$
declare o public.marketplace_orders%rowtype; f public.marketplace_order_refunds%rowtype;
begin
  -- Mismo orden de bloqueo que admin_order_refund_v1: pedido y después devolución.
  select * into o from public.marketplace_orders where id = p_order_id for update;
  if o.id is null then return null; end if;
  select * into f from public.marketplace_order_refunds where order_id = o.id for update;
  if f.order_id is null or f.status <> 'processing' or f.locked_until > now()
     or f.next_attempt_at is null or f.next_attempt_at > now()
     or o.status <> 'cancelled' or o.payment_status <> 'paid' or o.payment_method <> 'mercado_pago'
     or o.provider_reference is null then
    return null;
  end if;
  update public.marketplace_order_refunds set locked_until = now() + interval '60 seconds',
    attempts = attempts + 1, next_attempt_at = now() + interval '2 minutes', updated_at = now()
  where order_id = o.id returning * into f;
  return jsonb_build_object('merchant_id', o.merchant_id, 'payment_id', o.provider_reference,
    'amount', f.amount, 'currency', o.currency_code, 'can_send', f.auto, 'refund_id', f.provider_refund_id,
    'rejections', f.rejections, 'attempts', f.attempts);
end $f$;
revoke all on function public.service_order_refund_claim_v1(uuid) from public, anon, authenticated;
grant execute on function public.service_order_refund_claim_v1(uuid) to service_role;

create or replace function public.service_order_refund_result_v1(
  p_order_id uuid, p_result text, p_refund_id text default null, p_error text default null)
returns void language plpgsql security definer set search_path to 'public' as $f$
declare
  o public.marketplace_orders%rowtype; f public.marketplace_order_refunds%rowtype;
  v_error text := left(p_error, 300); v_slow boolean; v_failed boolean; v_code text;
begin
  if p_result is null or p_result not in ('confirmed', 'waiting', 'retry', 'rejected') then
    raise exception 'Resultado inválido';
  end if;
  select * into o from public.marketplace_orders where id = p_order_id for update;
  if o.id is null then return; end if;
  select * into f from public.marketplace_order_refunds where order_id = o.id for update;
  v_code := '#' || upper(left(o.id::text, 6));

  if p_result = 'confirmed' then
    if f.order_id is null then
      -- El local lo devolvió a mano desde Mercado Pago.
      if o.status <> 'cancelled' or o.payment_status <> 'paid' or o.payment_method <> 'mercado_pago' then return; end if;
      insert into public.marketplace_order_refunds(order_id, status, amount, provider_refund_id)
      values (o.id, 'refunded', o.total_amount, p_refund_id);
    elsif f.status = 'refunded' then
      return;
    else
      update public.marketplace_order_refunds set status = 'refunded',
        provider_refund_id = coalesce(p_refund_id, provider_refund_id), error = null, retries = 0,
        locked_until = null, next_attempt_at = null, updated_at = now() where order_id = o.id;
    end if;
    perform public.marketplace_order_refunded_v1(o.id);
    return;
  end if;

  if f.order_id is null or f.status <> 'processing' then
    update public.marketplace_order_refunds set locked_until = null where order_id = o.id;
    return;
  end if;

  if p_result = 'waiting' then
    v_slow := coalesce(f.sent_at, now()) <= now() - interval '24 hours';
    update public.marketplace_order_refunds set provider_refund_id = coalesce(p_refund_id, provider_refund_id),
      sent_at = coalesce(sent_at, now()), error = null, retries = 0, locked_until = null,
      next_attempt_at = now() + case when v_slow then interval '1 hour' else interval '15 minutes' end,
      updated_at = now() where order_id = o.id;
    if v_slow then
      perform public.admin_push_send_v1('refund-slow:' || o.id, o.channel, o.zone_id, null,
        'refund', o.id::text, 'La devolución tarda demasiado', 'Mercado Pago no la confirma hace un día · ' || v_code);
    end if;
    return;
  end if;

  v_failed := p_result = 'rejected' or f.retries + 1 >= 5;
  v_error := coalesce(v_error, case when p_result = 'retry' then 'Mercado Pago no respondió'
    else 'Mercado Pago no aceptó la devolución' end);
  update public.marketplace_order_refunds set
    status = case when v_failed then 'failed' else 'processing' end,
    error = v_error, locked_until = null,
    retries = case when p_result = 'rejected' then 0 else retries + 1 end,
    rejections = rejections + case when p_result = 'rejected' then 1 else 0 end,
    -- Una devolución rechazada no debe impedir el reintento del administrador.
    provider_refund_id = case when p_result = 'rejected' then null
      else coalesce(p_refund_id, provider_refund_id) end,
    next_attempt_at = case when v_failed then null else now() + case f.retries
      when 0 then interval '1 minute' when 1 then interval '2 minutes'
      when 2 then interval '5 minutes' else interval '10 minutes' end end,
    updated_at = now()
  where order_id = o.id returning * into f;
  if v_failed then
    perform public.admin_push_send_v1('refund-failed:' || o.id || ':' || f.attempts || ':' || f.rejections,
      o.channel, o.zone_id, null, 'refund', o.id::text, 'No se pudo devolver el dinero', v_error || ' · ' || v_code);
  end if;
end $f$;
revoke all on function public.service_order_refund_result_v1(uuid, text, text, text) from public, anon, authenticated;
grant execute on function public.service_order_refund_result_v1(uuid, text, text, text) to service_role;

-- La versión anterior de admin-order-refund sigue llamando aquí hasta que se despliegue la nueva.
create or replace function public.service_order_refund_finish_v1(p_order_id uuid, p_ok boolean, p_refund_id text, p_error text)
returns void language plpgsql security definer set search_path to 'public' as $f$
begin
  perform public.service_order_refund_result_v1(p_order_id,
    case when p_ok then 'confirmed' else 'rejected' end, p_refund_id, p_error);
end $f$;
revoke all on function public.service_order_refund_finish_v1(uuid,boolean,text,text) from public, anon, authenticated;
grant execute on function public.service_order_refund_finish_v1(uuid,boolean,text,text) to service_role;

-- ---------------------------------------------------------------- 7. Panel
create or replace function public.admin_order_refund_v1(p_channel text, p_order_id uuid, p_step text)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare v_channel text := public.admin_assert_environment(p_channel); o public.marketplace_orders%rowtype; f public.marketplace_order_refunds%rowtype; v_status text; v_text text;
begin
  if not public.is_admin() then raise exception 'Solo el administrador principal puede reembolsar'; end if;
  if p_step not in ('yes','no','done','claim') then raise exception 'Acción inválida'; end if;
  select * into o from public.marketplace_orders where id = p_order_id for update;
  if o.id is null or o.channel is distinct from v_channel then raise exception 'Pedido no encontrado'; end if;
  if o.status <> 'cancelled' then raise exception 'El pedido no está cancelado'; end if;
  if o.payment_status = 'refunded' then raise exception 'Este pago ya fue devuelto'; end if;
  if o.payment_status <> 'paid' or o.payment_method = 'cash' then raise exception 'Este pedido no tiene un pago que devolver'; end if;
  select * into f from public.marketplace_order_refunds where order_id = o.id for update;
  if f.status = 'refunded' then raise exception 'Este pago ya fue devuelto'; end if;
  if f.locked_until > now() then raise exception 'Se está enviando ahora. Espera un minuto'; end if;
  if p_step = 'no' and f.status = 'processing' and (f.provider_refund_id is not null or f.sent_at is not null) then
    raise exception 'La devolución ya se envió a Mercado Pago: espera la confirmación';
  end if;
  if p_step = 'claim' then
    if o.payment_method <> 'mercado_pago' or coalesce(f.status, '') not in ('processing','failed') then raise exception 'No hay un reembolso por enviar'; end if;
    if o.provider_reference is null then raise exception 'El pedido no tiene el número de pago de Mercado Pago'; end if;
    update public.marketplace_order_refunds set status = 'processing', error = null, attempts = attempts + 1, retries = 0,
      locked_until = now() + interval '60 seconds', next_attempt_at = now() + interval '2 minutes', updated_at = now()
    where order_id = o.id;
    return jsonb_build_object('merchant_id', o.merchant_id, 'payment_id', o.provider_reference, 'amount', f.amount,
      'currency', o.currency_code, 'refund_id', f.provider_refund_id, 'rejections', f.rejections, 'can_send', true);
  end if;
  if p_step = 'done' and coalesce(f.status, '') <> 'manual' then raise exception 'Este reembolso no es a mano'; end if;
  v_status := case p_step when 'no' then 'none' when 'done' then 'refunded' else case when o.payment_method = 'mercado_pago' then 'processing' else 'manual' end end;
  insert into public.marketplace_order_refunds(order_id, status, amount, decided_by, decided_at) values (o.id, v_status, o.total_amount, auth.uid(), now())
  on conflict (order_id) do update set status = excluded.status, decided_by = excluded.decided_by, decided_at = now(), error = null, updated_at = now(),
    auto = case when p_step = 'yes' then false else public.marketplace_order_refunds.auto end;
  if p_step = 'done' then perform public.marketplace_order_refunded_v1(o.id); end if;
  v_text := case p_step when 'no' then 'Eligió no reembolsar' when 'done' then 'Marcó el dinero como devuelto' else 'Pidió el reembolso' end;
  perform public.admin_log_action('service_refund', 'service', o.id::text, jsonb_build_object('text', v_text, 'step', p_step, 'amount', o.total_amount));
  return jsonb_build_object('ok', true, 'status', v_status);
end $$;
revoke all on function public.admin_order_refund_v1(text,uuid,text) from public, anon;
grant execute on function public.admin_order_refund_v1(text,uuid,text) to authenticated;

-- ---------------------------------------------------------------- 8. Lo que ven la app y el local
create or replace function public.marketplace_order_refund_view_v1(p_order_id uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
declare
  v_uid uuid := auth.uid(); v_shop boolean; v_auto boolean;
  o public.marketplace_orders%rowtype; f public.marketplace_order_refunds%rowtype;
begin
  if v_uid is null then raise exception 'No autorizado'; end if;
  select * into o from public.marketplace_orders where id = p_order_id;
  if o.id is null then raise exception 'Pedido no encontrado'; end if;
  v_shop := coalesce(public.is_admin(), false) or (
    public.marketplace_is_merchant_member(o.merchant_id)
    and exists (select 1 from public.account_runtime_bindings b
                where b.user_id = v_uid and b.environment = o.channel));
  if not v_shop and o.customer_id is distinct from v_uid then raise exception 'No autorizado'; end if;
  select * into f from public.marketplace_order_refunds where order_id = o.id;
  v_auto := coalesce(o.status not in ('cancelled','picked_up','delivering','delivered')
    and o.payment_status = 'paid' and o.payment_method = 'mercado_pago' and o.collector = 'merchant', false)
    and public.feature_switch_enabled_v1('marketplace_auto_refund_enabled', o.customer_id, o.zone_id, o.channel);
  return jsonb_build_object('auto', v_auto,
    'ask', v_auto and (o.assigned_driver_id is not null or exists (
      select 1 from public.delivery_requests d where d.id = o.delivery_request_id and d.courier_id is not null)),
    'status', f.status, 'error', case when v_shop then f.error end);
end $f$;
revoke all on function public.marketplace_order_refund_view_v1(uuid) from public, anon;
grant execute on function public.marketplace_order_refund_view_v1(uuid) to authenticated;
