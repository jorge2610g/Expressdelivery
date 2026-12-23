-- Local (restaurantes y súper), pedido del propietario del 23-12-2026:
-- 1. El sistema ya no pregunta al local si pagó al repartidor ni bloquea el retiro: lo confirma el
--    repartidor y su «sí» salda la cuenta entre los dos.
-- 2. Asignación automática o manual por local. Automática: lo pagado o aceptado pasa solo a Preparando
--    y a los 15 minutos se busca repartidor. Manual (así empiezan todos): lo hace el local.
-- 3. El pedido suena en el local hasta que lo aceptan (accepted_at).
-- 4. El local cancela con motivo; el cliente lo ve y el repartidor asignado queda libre.
-- 5. Datos de contacto del cliente y chat del pedido entre el local y el cliente.

alter table public.marketplace_merchants
  add column if not exists auto_assign boolean not null default false;
alter table public.marketplace_orders
  add column if not exists accepted_at timestamptz,
  add column if not exists cancel_reason text,
  add column if not exists cancelled_by text;

-- Los pedidos que el local ya había atendido no deben empezar a sonar.
update public.marketplace_orders set accepted_at = now()
where accepted_at is null
  and status not in ('pending','awaiting_payment','awaiting_merchant','awaiting_transfer','payment_review');

-- Cambia un trozo exacto de una función viva; si ese trozo no está una sola vez, la migración falla entera.
create or replace function pg_temp.parche(p_fn regprocedure, p_antes text, p_ahora text)
returns void language plpgsql as $f$
declare v_def text := pg_get_functiondef(p_fn);
begin
  if (length(v_def) - length(replace(v_def, p_antes, ''))) / length(p_antes) <> 1 then
    raise exception 'Parche no aplicable en %: %', p_fn, left(p_antes, 60);
  end if;
  execute replace(v_def, p_antes, p_ahora);
end $f$;

-- ---------------------------------------------------------------- 1. Pago al repartidor
create or replace function public.marketplace_pickup_release_guard()
returns trigger language plpgsql security definer set search_path = public as $f$
begin
  -- Antes exigía que el local liberara el pedido. Ya no hay bloqueo.
  return new;
end $f$;
revoke all on function public.marketplace_pickup_release_guard() from public, anon, authenticated;

-- Las apps instaladas que esperan la liberación la ven siempre hecha.
select pg_temp.parche('public.marketplace_order_release_state_v1(uuid)',
  $a$'released', o.released_at is not null,$a$, $b$'released', true,$b$);

select pg_temp.parche('public.marketplace_driver_settlement_check(uuid,text,boolean)',
$a$  if o.express_commission_percent is null then
    raise exception 'Este pedido no usa la cuenta con el local';
  end if;
$a$, '');
select pg_temp.parche('public.marketplace_driver_settlement_check(uuid,text,boolean)',
$a$  if p_ok = false and not v_was_no then$a$,
$b$  -- El «sí» del repartidor salda la cuenta entre él y el local.
  if p_ok and p_kind in ('paid_merchant', 'merchant_paid_me') then
    update public.marketplace_order_financials f
    set merchant_owes_driver = case when p_kind = 'merchant_paid_me' then 0 else f.merchant_owes_driver end,
        driver_owes_merchant = case when p_kind = 'paid_merchant' then 0 else f.driver_owes_merchant end,
        updated_at = now()
    where f.order_id = p_order_id;
    update public.marketplace_order_financials f
    set settlement_status = case
      when f.merchant_owes_express = 0 and f.merchant_owes_driver = 0 and f.driver_owes_merchant = 0
       and f.driver_owes_express = 0 and f.express_owes_merchant = 0 and f.express_owes_driver = 0
      then 'settled' else 'partial' end
    where f.order_id = p_order_id;
  end if;

  if p_ok = false and not v_was_no then$b$);

-- ---------------------------------------------------------------- 2. Asignación automática
create or replace function public.marketplace_order_auto_prepare_v1()
returns trigger language plpgsql security definer set search_path = public as $f$
begin
  -- «confirmed» = pagado en línea o aceptado por el local; «pending» y pagado = QR confirmado.
  if (new.status = 'confirmed' or (new.status = 'pending' and new.payment_status = 'paid'))
     and exists (select 1 from public.marketplace_merchants m where m.id = new.merchant_id and m.auto_assign) then
    new.status := 'preparing';
  end if;
  return new;
end $f$;
revoke all on function public.marketplace_order_auto_prepare_v1() from public, anon, authenticated;
-- El nombre la ordena antes de marketplace_orders_mark_preparing_at, que pone la hora.
drop trigger if exists a4_marketplace_order_auto_prepare on public.marketplace_orders;
create trigger a4_marketplace_order_auto_prepare
before insert or update of status on public.marketplace_orders
for each row execute function public.marketplace_order_auto_prepare_v1();

create or replace function public.marketplace_merchant_set_auto_assign_v1(
  p_merchant_id uuid, p_on boolean, p_channel text)
returns jsonb language plpgsql security definer set search_path = public as $f$
begin
  if p_on is null then raise exception 'Valor inválido'; end if;
  perform public.marketplace_portal_role(p_merchant_id, p_channel);
  update public.marketplace_merchants set auto_assign = p_on, updated_at = now() where id = p_merchant_id;
  if p_on then
    -- Lo pagado que esperaba pasa a Preparando (lo hace el disparador).
    update public.marketplace_orders set status = status, updated_at = now()
    where merchant_id = p_merchant_id and channel = p_channel
      and (status = 'confirmed' or (status = 'pending' and payment_status = 'paid'));
  end if;
  return jsonb_build_object('auto_assign', p_on);
end $f$;
revoke all on function public.marketplace_merchant_set_auto_assign_v1(uuid, boolean, text) from public, anon;
grant execute on function public.marketplace_merchant_set_auto_assign_v1(uuid, boolean, text) to authenticated;

select pg_temp.parche('public.marketplace_auto_dispatch_prepared()',
$a$      and o.preparing_at <= now() - interval '15 minutes'$a$,
$b$      and o.preparing_at <= now() - interval '15 minutes'
      and exists (select 1 from public.marketplace_merchants am where am.id = o.merchant_id and am.auto_assign)$b$);

select pg_temp.parche('public.marketplace_merchant_manage_state(uuid,text)',
  $a$'open_override',m.open_override,$a$, $b$'open_override',m.open_override,'auto_assign',m.auto_assign,$b$);

-- ---------------------------------------------------------------- 3. Aceptar
create or replace function public.marketplace_merchant_accept_order_v1(p_order_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_uid uuid := auth.uid();
  o public.marketplace_orders%rowtype;
begin
  if v_uid is null then raise exception 'No autorizado'; end if;
  select * into o from public.marketplace_orders where id = p_order_id for update;
  if not found then raise exception 'Pedido no encontrado'; end if;
  if not public.is_admin() and not (
    public.marketplace_is_merchant_member(o.merchant_id)
    and exists (select 1 from public.account_runtime_bindings b
                where b.user_id = v_uid and b.environment = o.channel)) then
    raise exception 'No autorizado';
  end if;
  if o.status in ('awaiting_payment','awaiting_merchant','awaiting_transfer','payment_review','cancelled')
     or (o.status = 'pending' and o.payment_method <> 'cash' and o.payment_status <> 'paid') then
    raise exception 'Este pedido todavía no se puede aceptar';
  end if;
  update public.marketplace_orders
  set accepted_at = coalesce(accepted_at, now()), updated_at = now() where id = p_order_id;
  if o.status = 'pending' then
    update public.marketplace_orders set status = 'confirmed' where id = p_order_id;
  end if;
  return (select jsonb_build_object('ok', true, 'status', x.status, 'accepted_at', x.accepted_at)
          from public.marketplace_orders x where x.id = p_order_id);
end $f$;
revoke all on function public.marketplace_merchant_accept_order_v1(uuid) from public, anon;
grant execute on function public.marketplace_merchant_accept_order_v1(uuid) to authenticated;

-- Avanzar el pedido desde su pantalla también cuenta como aceptado.
select pg_temp.parche('public.marketplace_order_set_status(uuid,text)',
$a$  if p_status='preparing'
     and v_order.status not in$a$,
$b$  if p_status='cancelled' then
    perform public.marketplace_merchant_cancel_order_v1(p_order_id,'El local no puede atender el pedido');
    return public.marketplace_order_detail(p_order_id);
  end if;

  update public.marketplace_orders set accepted_at=coalesce(accepted_at,now()) where id=v_order.id;

  if p_status='preparing'
     and v_order.status not in$b$);

-- ---------------------------------------------------------------- 4. Cancelar con motivo
create or replace function public.marketplace_merchant_cancel_order_v1(p_order_id uuid, p_reason text)
returns jsonb language plpgsql security definer set search_path = public as $f$
declare
  v_uid uuid := auth.uid();
  v_delivery uuid;
  v_courier uuid;
  v_reason text := left(trim(coalesce(p_reason, '')), 200);
  o public.marketplace_orders%rowtype;
  d public.delivery_requests%rowtype;
begin
  if v_uid is null then raise exception 'No autorizado'; end if;
  if v_reason = '' then raise exception 'Elige un motivo'; end if;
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
  if o.status = 'cancelled' then return jsonb_build_object('ok', true); end if;
  if o.status in ('picked_up','delivering','delivered')
     or coalesce(d.status, '') in ('picked_up','in_transit','delivered') then
    raise exception 'El repartidor ya retiró el pedido: no se puede cancelar';
  end if;
  if o.delivery_request_id is distinct from v_delivery then
    raise exception 'El pedido acaba de cambiar. Intenta de nuevo';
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
  return jsonb_build_object('ok', true, 'refund', o.payment_status = 'paid');
end $f$;
revoke all on function public.marketplace_merchant_cancel_order_v1(uuid, text) from public, anon;
grant execute on function public.marketplace_merchant_cancel_order_v1(uuid, text) to authenticated;

select pg_temp.parche('public.marketplace_order_status_notification()',
$a$    when 'cancelled' then 'El pedido fue cancelado.'$a$,
$b$    when 'cancelled' then case when new.cancelled_by = 'merchant'
      then 'El local canceló tu pedido. Motivo: ' || coalesce(new.cancel_reason, 'sin motivo') || '.'
        || case when new.payment_status = 'paid' then ' Te devolverán lo que pagaste.' else '' end
      else 'El pedido fue cancelado.' end$b$);

-- ---------------------------------------------------------------- 5. Cliente y chat
select pg_temp.parche('public.marketplace_order_detail(uuid)',
$a$  return jsonb_build_object(
    'order',v_order_json,$a$,
$b$  return jsonb_build_object(
    'order',v_order_json,
    -- Contacto del cliente: solo para el local del pedido y administración.
    'customer',(select jsonb_build_object('name',u.full_name,'phone',u.phone,
        'email',case when au.email like '%@example.invalid' then null else au.email end)
      from public.users u left join auth.users au on au.id=u.id
      where u.id=v_order.customer_id and (public.is_admin()
        or public.marketplace_is_merchant_member(v_order.merchant_id))),$b$);

select pg_temp.parche('public.marketplace_merchant_orders(uuid,integer)',
$a$        o.assigned_driver_id,o.is_priority,$a$,
$b$        o.assigned_driver_id,o.is_priority,o.accepted_at,
        (select count(*) from public.marketplace_order_messages c
          where c.order_id=o.id and c.sender_role='customer' and c.message_type='text') chat_count,
        coalesce((select c.sender_role='customer' from public.marketplace_order_messages c
          where c.order_id=o.id and c.message_type='text'
          order by c.created_at desc limit 1),false) chat_waiting,$b$);

-- Lo que escribe el local le llega al cliente como aviso de su pedido.
select pg_temp.parche('public.marketplace_send_order_message(uuid,text,text,text)',
$a$  returning * into v_message;
$a$,
$b$  returning * into v_message;

  if v_role='merchant' and v_message.message_type='text' and v_message.body is not null then
    insert into public.notifications(user_id,title,body,type,metadata)
    select v_order.customer_id,'Mensaje de '||m.name,left(v_message.body,160),'marketplace_order',
      jsonb_build_object('marketplace_order_id',p_order_id,'chat',true)
    from public.marketplace_merchants m where m.id=v_order.merchant_id;
  end if;
$b$);
