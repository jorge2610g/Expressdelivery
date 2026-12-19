-- Market (pedido del propietario, 2026-12-19):
-- 1) Arreglo: entregar un pedido pagado por transferencia fallaba porque
--    advance_delivery registra el pago con method='transfer' y la tabla
--    payment_transactions no aceptaba ese método.
-- 2) Un pedido en «Preparando» pasa solo a «Buscando repartidor» a los
--    15 minutos (el local puede marcarlo listo antes). Solo aplica a pedidos
--    que entren a Preparando desde ahora (no se tocan pedidos viejos).

-- 1) Método 'transfer' en payment_transactions.
alter table public.payment_transactions
  drop constraint if exists payment_transactions_method_check;
alter table public.payment_transactions
  add constraint payment_transactions_method_check
  check (method = any (array[
    'cash','driver_qr','pagorut','mercado_pago','santander','mach','tenpo',
    'card','wallet','transfer'
  ]));

-- 2) Hora en que el pedido entró a Preparando.
alter table public.marketplace_orders
  add column if not exists preparing_at timestamptz;

create or replace function public.marketplace_orders_mark_preparing_at()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.status = 'preparing'
     and (tg_op = 'INSERT' or old.status is distinct from 'preparing') then
    new.preparing_at := now();
  end if;
  return new;
end;
$$;

drop trigger if exists marketplace_orders_mark_preparing_at on public.marketplace_orders;
create trigger marketplace_orders_mark_preparing_at
  before insert or update of status on public.marketplace_orders
  for each row execute function public.marketplace_orders_mark_preparing_at();

-- Despacho automático: misma creación de delivery_request que
-- marketplace_order_set_status(...,'ready').
create or replace function public.marketplace_auto_dispatch_prepared()
returns integer
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order public.marketplace_orders%rowtype;
  v_merchant public.marketplace_merchants%rowtype;
  v_delivery_id uuid;
  v_payment_method text;
  v_count integer := 0;
begin
  for v_order in
    select * from public.marketplace_orders o
    where o.status = 'preparing'
      and o.preparing_at is not null
      and o.preparing_at <= now() - interval '15 minutes'
    order by o.preparing_at
    limit 50
    for update skip locked
  loop
    select * into v_merchant from public.marketplace_merchants
    where id = v_order.merchant_id;
    -- Sin ubicación del local no se puede despachar; queda para el local.
    if v_merchant.latitude is null or v_merchant.longitude is null then
      continue;
    end if;

    -- Un pedido con problema no debe frenar a los demás.
    begin
    if v_order.delivery_request_id is null then
      v_payment_method := case
        when v_order.payment_method = 'transfer' then 'transfer'
        when v_order.payment_method = 'mercado_pago' then 'mercado_pago'
        when v_order.payment_method = 'wallet' then 'wallet'
        else 'cash'
      end;

      insert into public.delivery_requests(
        customer_id, package_type,
        pickup_address, pickup_latitude, pickup_longitude,
        dropoff_address, dropoff_latitude, dropoff_longitude,
        details, proposed_fare, customer_charge_amount,
        currency, payment_method, status,
        route_distance_km, marketplace_order_id, channel
      )
      values(
        v_order.customer_id,
        'purchase',
        coalesce(v_merchant.address, v_merchant.name),
        v_merchant.latitude,
        v_merchant.longitude,
        v_order.dropoff_address,
        v_order.dropoff_latitude,
        v_order.dropoff_longitude,
        'Pedido Express Delivery #' || left(v_order.id::text, 8)
          || case
             when v_order.payment_method = 'cash'
             then ' · COBRAR AL CLIENTE '
               || v_order.currency_code || ' '
               || v_order.total_amount::text
             else ' · PEDIDO PREPAGADO: no cobrar al cliente'
             end,
        greatest(v_order.driver_payout + v_order.tip_amount, 0.01),
        v_order.total_amount,
        v_order.currency_code,
        v_payment_method,
        'searching',
        v_order.distance_km,
        v_order.id,
        v_order.channel
      )
      returning id into v_delivery_id;

      update public.marketplace_orders
      set delivery_request_id = v_delivery_id,
          status = 'searching_driver',
          updated_at = now()
      where id = v_order.id;
    else
      update public.marketplace_orders
      set status = 'searching_driver', updated_at = now()
      where id = v_order.id;
    end if;

    v_count := v_count + 1;
    exception when others then
      raise warning 'auto despacho pedido %: %', v_order.id, sqlerrm;
    end;
  end loop;
  return v_count;
end;
$$;

revoke all on function public.marketplace_auto_dispatch_prepared() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from cron.job where jobname = 'market-auto-dispatch-prepared') then
    perform cron.unschedule('market-auto-dispatch-prepared');
  end if;
  perform cron.schedule(
    'market-auto-dispatch-prepared',
    '* * * * *',
    'select public.marketplace_auto_dispatch_prepared()'
  );
end $$;
