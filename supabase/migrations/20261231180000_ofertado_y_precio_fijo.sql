-- «Ofertado y precio fijo»: el conductor elige qué viajes recibe.
--   Ofertado: paga su plan, como siempre, sin beneficios.
--   Precio fijo: sin plan; recarga antes y paga una comisión por viaje terminado, con beneficios.
-- Interruptor «driver_work_modes_enabled»: encendido en Prueba y APAGADO en Producción.
-- Apagado, cada función responde lo mismo que antes. Envíos y pedidos de locales no cambian.
-- Reglas y trampas del cobro: docs/ENCARGO_OFERTADO_Y_PRECIO_FIJO.md

-- 1. Tablas (cerradas: solo se llega por las funciones de abajo) ------------------------------

create table if not exists public.driver_work_settings (
  channel text not null check (channel in ('preview','production')),
  zone_id uuid not null references public.service_zones(id) on delete cascade,
  commission_percent numeric(5,2) not null check (commission_percent between 0 and 30),
  min_balance numeric(12,2) not null check (min_balance >= 0),
  low_balance numeric(12,2) not null,
  parcels_commission boolean not null default false,
  version integer not null default 1,
  updated_by uuid,
  updated_at timestamptz not null default now(),
  primary key (channel, zone_id),
  check (low_balance >= min_balance)
);

create table if not exists public.driver_work_modes (
  driver_id uuid primary key references public.driver_profiles(id) on delete cascade,
  offered boolean not null,
  fixed boolean not null,
  updated_at timestamptz not null default now(),
  check (offered or fixed)
);

-- Una fila por solicitud: la comisión que vio el conductor. Mientras está «reserved» ese dinero
-- no cuenta como saldo libre; así dos viajes a la vez no dejan la billetera en negativo.
create table if not exists public.driver_trip_commissions (
  ride_request_id uuid primary key references public.ride_requests(id) on delete cascade,
  trip_id uuid references public.trips(id) on delete cascade,
  driver_id uuid not null references public.driver_profiles(id) on delete cascade,
  channel text not null check (channel in ('preview','production')),
  zone_id uuid not null references public.service_zones(id),
  country_code text not null,
  currency text not null,
  ride_value numeric(12,2) not null,
  percent numeric(5,2) not null,
  amount numeric(12,2) not null check (amount >= 0),
  status text not null default 'reserved'
    check (status in ('reserved','charged','free','cancelled','error')),
  wallet_transaction_id uuid,
  error_detail text,
  created_at timestamptz not null default now(),
  closed_at timestamptz
);
create index if not exists driver_trip_commissions_trip_idx
  on public.driver_trip_commissions(trip_id);
create index if not exists driver_trip_commissions_held_idx
  on public.driver_trip_commissions(driver_id) where status = 'reserved';
create index if not exists driver_trip_commissions_driver_idx
  on public.driver_trip_commissions(driver_id, closed_at desc);
create index if not exists driver_trip_commissions_zone_idx
  on public.driver_trip_commissions(zone_id);

-- Segundo seguro contra el cobro doble, además del estado de la fila.
create unique index if not exists wallet_transactions_trip_commission_once
  on public.wallet_transactions(reference)
  where type = 'commission' and reference like 'commission:trip:%';

alter table public.driver_work_settings enable row level security;
alter table public.driver_work_modes enable row level security;
alter table public.driver_trip_commissions enable row level security;
revoke all on public.driver_work_settings, public.driver_work_modes, public.driver_trip_commissions
  from public, anon, authenticated;

-- 2. Interruptor --------------------------------------------------------------------------------

-- Cambia solo el fragmento indicado de una función y se detiene si no aparece las veces esperadas.
create or replace function pg_temp.patch_fn(p_fn text, p_old text, p_new text, p_times integer default 1)
returns void language plpgsql as $patch$
declare v_def text := pg_get_functiondef(('public.' || p_fn)::regprocedure);
begin
  if length(v_def) - length(replace(v_def, p_old, '')) <> length(p_old) * p_times then
    raise exception 'No se encontró % vez/veces el fragmento esperado en %', p_times, p_fn;
  end if;
  execute replace(v_def, p_old, p_new);
end $patch$;

select pg_temp.patch_fn('feature_switch_scoped_keys_v1()',
  $a$'stream_calls_enabled'$a$, $b$'stream_calls_enabled',
    'driver_work_modes_enabled'$b$);

insert into public.feature_switch_scopes(switch_key, environment, country_code, zone_id, enabled)
select 'driver_work_modes_enabled', x.env, null, null, x.on_
  from (values ('preview', true), ('production', false)) x(env, on_)
 where not exists (select 1 from public.feature_switch_scopes s
                    where s.switch_key = 'driver_work_modes_enabled' and s.environment = x.env
                      and s.country_code is null and s.zone_id is null);

create or replace function public.driver_work_modes_on_v1(p_zone_id uuid, p_channel text)
returns boolean language sql stable security definer set search_path to 'public' as $function$
  select public.feature_switch_enabled_v1('driver_work_modes_enabled', null, p_zone_id, p_channel)
$function$;

-- 3. Ajustes, saldo y comisión ------------------------------------------------------------------

create or replace function public.driver_work_settings_v1(p_zone_id uuid, p_channel text)
returns table(percent numeric, min_balance numeric, low_balance numeric, parcels boolean,
              version integer, currency text, country_code text)
language sql stable security definer set search_path to 'public' as $function$
  select coalesce(s.commission_percent, 10),
         coalesce(s.min_balance, case when upper(z.currency_code) = 'CLP' then 700 else 5 end),
         coalesce(s.low_balance, case when upper(z.currency_code) = 'CLP' then 1400 else 10 end),
         coalesce(s.parcels_commission, false), coalesce(s.version, 0),
         upper(z.currency_code), z.country_code
    from public.service_zones z
    left join public.driver_work_settings s on s.zone_id = z.id and s.channel = p_channel
   where z.id = p_zone_id
$function$;

create or replace function public.driver_commission_held_v1(p_driver uuid, p_country text, p_channel text)
returns numeric language sql stable security definer set search_path to 'public' as $function$
  select coalesce(sum(c.amount), 0) from public.driver_trip_commissions c
   where c.driver_id = p_driver and c.status = 'reserved'
     and c.country_code = p_country and c.channel = p_channel
$function$;

-- Lo comprometido en comisiones tampoco se puede retirar ni gastar en otro viaje.
select pg_temp.patch_fn('mixed_wallet_held_total_v1(uuid,text,text)',
  $a$select coalesce(sum(h.amount), 0)$a$,
  $b$select coalesce(sum(h.amount), 0) + public.driver_commission_held_v1(p_user, p_country, p_channel)$b$);
select pg_temp.patch_fn('pay_driver_subscription_with_country_wallet(bigint)',
  $a$if coalesce(v_wallet.balance, 0) < v_plan.amount then$a$,
  $b$if coalesce(v_wallet.balance, 0) - public.driver_commission_held_v1(v_uid, v_zone.country_code, v_channel) < v_plan.amount then$b$);

-- Saldo libre: sin lo comprometido en viajes, comisiones ni un retiro pendiente.
create or replace function public.driver_work_balance_v1(p_driver uuid, p_country text, p_channel text)
returns numeric language sql stable security definer set search_path to 'public' as $function$
  select public.wallet_free_balance_v1(p_driver, p_country, p_channel)
       - coalesce((select sum(q.amount) from public.wallet_withdrawal_requests q
                    where q.user_id = p_driver and q.country_code = p_country
                      and q.channel = p_channel and q.status = 'pending'), 0)
$function$;

-- Precio fijo que paga comisión. Los envíos solo con el ajuste encendido (apagado de fábrica)
-- y nunca los que pide un local.
create or replace function public.driver_ride_is_fixed_v1(r public.ride_requests)
returns boolean language sql stable security definer set search_path to 'public' as $function$
  select coalesce(r.pricing_mode, 'offer') = 'fixed'
     and (coalesce(r.service_mode, 'taxi') <> 'parcel'
          or (not coalesce(r.merchant_courier, false)
              and coalesce((select s.parcels from public.driver_work_settings_v1(r.zone_id, r.channel) s), false)))
$function$;

-- Valor completo = lo que paga el pasajero + lo que pone Express por el cupón.
create or replace function public.driver_ride_money_v1(r public.ride_requests, p_fare numeric default null)
returns table(ride_value numeric, passenger_pays numeric, coupon numeric, percent numeric,
              commission numeric, min_balance numeric, currency text, country_code text)
language plpgsql stable security definer set search_path to 'public' as $function$
#variable_conflict use_column
declare
  s record; v_fare numeric := round(greatest(coalesce(p_fare, r.proposed_fare, 0), 0), 2);
  v_value numeric; v_coupon numeric := 0; v_type text; v_amount numeric; v_max numeric;
begin
  select * into s from public.driver_work_settings_v1(r.zone_id, r.channel);
  v_value := v_fare;
  if r.benefit_original_fare is not null then
    v_coupon := greatest(coalesce(r.benefit_discount_amount, 0), 0);
    v_value := v_fare + v_coupon;
  elsif r.payment_method in ('cash','driver_qr') and coalesce(r.service_mode, 'taxi') <> 'parcel' then
    -- Cupón del 100 %: la solicitud guarda el precio completo y el descuento sale del cupón.
    select coalesce(p.config->>'discount_type', c.discount_type),
           coalesce(nullif(p.config->>'value','')::numeric, c.value),
           case when p.id is not null then nullif(p.config->>'max_discount','')::numeric else c.max_discount end
      into v_type, v_amount, v_max
      from public.benefit_coupon_reservations b
      left join public.benefit_programs p on p.id = b.program_id
      left join public.benefit_user_coupons c on c.id = b.user_coupon_id
     where b.ride_request_id = r.id and b.state = 'reserved';
    if found then
      v_coupon := case when v_type = 'percent' then round(v_fare * coalesce(v_amount, 0) / 100, 2)
                       else coalesce(v_amount, 0) end;
      v_coupon := greatest(least(v_coupon, coalesce(v_max, v_coupon), v_fare), 0);
    end if;
  end if;
  return query select v_value, v_value - v_coupon, v_coupon, s.percent,
    round(v_value * s.percent / 100, case when s.currency = 'CLP' then 0 else 2 end),
    s.min_balance, s.currency, s.country_code;
end;
$function$;

-- 4. La única decisión: quién recibe cada viaje y quién puede estar en línea --------------------

-- Devuelve por qué el conductor no puede tomar la solicitud, o null si puede.
create or replace function public.driver_ride_block_v1(p_driver uuid, r public.ride_requests)
returns text language plpgsql stable security definer set search_path to 'public' as $function$
declare v_offered boolean; v_fixed boolean; q record;
begin
  if p_driver is null then return 'No autorizado'; end if;
  -- Apagado, o envío como hoy: solo cuenta el plan.
  if not public.driver_work_modes_on_v1(r.zone_id, r.channel)
     or (r.service_mode = 'parcel' and not public.driver_ride_is_fixed_v1(r)) then
    return case when public.driver_subscription_allows_dispatch(p_driver) then null
                else 'Tu suscripción no está activa' end;
  end if;
  -- Ya lo aceptó (en espera, programado o con la comisión reservada): no se le quita.
  if r.queued_driver_id = p_driver or r.reserved_driver_id = p_driver
     or exists (select 1 from public.driver_trip_commissions c
                 where c.ride_request_id = r.id and c.driver_id = p_driver and c.status = 'reserved') then
    return null;
  end if;
  select m.offered, m.fixed into v_offered, v_fixed from public.driver_work_modes m where m.driver_id = p_driver;
  if public.driver_ride_is_fixed_v1(r) then
    if not coalesce(v_fixed, false) then return 'No tienes encendidos los viajes de precio fijo'; end if;
    select * into q from public.driver_ride_money_v1(r);
    if public.driver_work_balance_v1(p_driver, q.country_code, r.channel) < greatest(q.min_balance, q.commission) then
      return 'Recarga tu saldo para recibir viajes de precio fijo';
    end if;
    return null;
  end if;
  if not coalesce(v_offered, true) then return 'No tienes encendidos los viajes ofertados'; end if;
  return case when public.driver_subscription_allows_dispatch(p_driver) then null
              else 'Tu suscripción no está activa' end;
end;
$function$;

create or replace function public.driver_can_take_ride_v1(p_driver uuid, r public.ride_requests)
returns boolean language sql stable security definer set search_path to 'public' as $function$
  select public.driver_ride_block_v1(p_driver, r) is null
$function$;

-- null = puede estar en línea; si no, la causa: 'plan', 'saldo' o 'ambos'.
create or replace function public.driver_work_block_v1(p_driver uuid)
returns text language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_zone uuid; v_channel text; v_plan boolean; v_offered boolean; v_fixed boolean; s record;
begin
  v_plan := public.driver_subscription_allows_dispatch(p_driver);
  select dp.zone_id into v_zone from public.driver_profiles dp where dp.id = p_driver;
  v_channel := public.admin_user_runtime_environment(p_driver);
  if v_zone is null or not public.driver_work_modes_on_v1(v_zone, v_channel) then
    return case when v_plan then null else 'plan' end;
  end if;
  select m.offered, m.fixed into v_offered, v_fixed from public.driver_work_modes m where m.driver_id = p_driver;
  v_offered := coalesce(v_offered, true); v_fixed := coalesce(v_fixed, false);
  if v_plan and (v_offered or public.driver_work_permission_allowed(p_driver, 'parcel', v_channel)
                 or public.driver_work_permission_allowed(p_driver, 'market', v_channel)) then
    return null;
  end if;
  if v_fixed then
    select * into s from public.driver_work_settings_v1(v_zone, v_channel);
    if public.driver_work_balance_v1(p_driver, s.country_code, v_channel) >= s.min_balance then return null; end if;
  end if;
  return case when v_offered and v_fixed then 'ambos' when v_fixed then 'saldo' else 'plan' end;
end;
$function$;

create or replace function public.driver_can_work_v1(p_driver uuid)
returns boolean language sql stable security definer set search_path to 'public' as $function$
  select public.driver_work_block_v1(p_driver) is null
$function$;

-- Los pedidos de locales exigen el plan igual que hoy: antes lo garantizaba estar en línea.
create or replace function public.driver_can_take_delivery_v1(p_driver uuid, p_channel text)
returns boolean language sql stable security definer set search_path to 'public' as $function$
  select not public.driver_work_modes_on_v1(
           (select dp.zone_id from public.driver_profiles dp where dp.id = p_driver), p_channel)
      or public.driver_subscription_allows_dispatch(p_driver)
$function$;

-- Viajes que cuentan para retos y referidos del conductor.
create or replace function public.driver_ride_counts_v1(r public.ride_requests)
returns boolean language sql stable security definer set search_path to 'public' as $function$
  select coalesce(r.pricing_mode, 'offer') = 'fixed'
      or not public.driver_work_modes_on_v1(r.zone_id, r.channel)
$function$;

create or replace function public.driver_fixed_on_v1(p_driver uuid)
returns boolean language sql stable security definer set search_path to 'public' as $function$
  select coalesce((select m.fixed from public.driver_work_modes m where m.driver_id = p_driver), false)
$function$;

-- 5. Sitios que solo miraban el plan ------------------------------------------------------------

select pg_temp.patch_fn('ride_dispatch_candidates(public.ride_requests,numeric,numeric)',
  $a$public.driver_subscription_allows_dispatch(dp.id)$a$, $b$public.driver_can_take_ride_v1(dp.id, p_request)$b$);
select pg_temp.patch_fn('queued_dispatch_candidates_v1(public.ride_requests)',
  $a$public.driver_subscription_allows_dispatch(dp.id)$a$, $b$public.driver_can_take_ride_v1(dp.id, p_ride)$b$);
select pg_temp.patch_fn('available_ride_requests_for_driver()',
  $a$not public.driver_subscription_allows_dispatch(v_uid)$a$, $b$not public.driver_can_work_v1(v_uid)$b$);
select pg_temp.patch_fn('available_ride_requests_for_driver()',
  $a$and public.driver_vehicle_supports_ride(v_uid,r.id)$a$,
  $b$and public.driver_vehicle_supports_ride(v_uid,r.id)
      and public.driver_can_take_ride_v1(v_uid,r)$b$);
select pg_temp.patch_fn('admin_drivers_board_v1(text,uuid,text,text,integer,integer)',
  $a$case when not public.driver_subscription_allows_dispatch(f.user_id) then 'plan' end,$a$,
  $b$case public.driver_work_block_v1(f.user_id) when 'saldo' then 'saldo' when 'plan' then 'plan' when 'ambos' then 'plan' end,$b$);
select pg_temp.patch_fn('notify_ride_offer()',
  $a$if not public.driver_subscription_allows_dispatch(new.driver_id) then$a$,
  $b$if (case when public.driver_work_modes_on_v1(v_ride_zone, new.channel)
        then new.status in ('pending','selected')
          and (tg_op = 'INSERT' or old.status is distinct from new.status)
          and not public.driver_can_take_ride_v1(new.driver_id,
            (select q from public.ride_requests q where q.id = new.ride_request_id))
        else not public.driver_subscription_allows_dispatch(new.driver_id) end) then$b$);

select pg_temp.patch_fn('delivery_fixed_dispatch_candidates_v1(public.delivery_requests,numeric)',
  $a$and public.same_operational_scope(p_delivery.customer_id, dp.id)$a$,
  $b$and public.driver_can_take_delivery_v1(dp.id, p_delivery.channel)
    and public.same_operational_scope(p_delivery.customer_id, dp.id)$b$);
select pg_temp.patch_fn('available_deliveries_for_driver_v2(text)',
  $a$and public.same_operational_scope(d.customer_id,v_uid)$a$,
  $b$and public.driver_can_take_delivery_v1(v_uid,v_channel)
    and public.same_operational_scope(d.customer_id,v_uid)$b$);
select pg_temp.patch_fn('guard_driver_delivery_claim_permissions()',
  $a$or not public.driver_delivery_zone_enabled(new.courier_id,v_channel) then$a$,
  $b$or not public.driver_delivery_zone_enabled(new.courier_id,v_channel)
     or not public.driver_can_take_delivery_v1(new.courier_id,v_channel) then$b$);

create or replace function public.enforce_driver_subscription_offer()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
declare v_block text;
begin
  select public.driver_ride_block_v1(new.driver_id, r) into v_block
    from public.ride_requests r where r.id = new.ride_request_id;
  if not found then
    v_block := case when public.driver_subscription_allows_dispatch(new.driver_id) then null
                    else 'Tu suscripción no está activa' end;
  end if;
  if v_block is not null then raise exception '%', v_block; end if;
  return new;
end;
$function$;

create or replace function public.enforce_driver_subscription_online()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
declare v_block text;
begin
  if new.online_status='online' and coalesce(old.online_status,'') is distinct from 'online' then
    v_block := public.driver_work_block_v1(new.id);
    if v_block is not null then
      if old.online_status = 'busy' then
        new.online_status := 'offline';
        return new;
      end if;
      raise exception '%', case v_block
        when 'saldo' then 'Recarga tu saldo para recibir viajes de precio fijo'
        when 'ambos' then 'Elige un plan o recarga tu saldo para conectarte'
        else 'Tu suscripción no está activa' end;
    end if;
  end if;
  return new;
end;
$function$;

select pg_temp.patch_fn('expire_driver_subscriptions_offline_v1()',
  $a$not public.driver_subscription_allows_dispatch(d.id)$a$, $b$not public.driver_can_work_v1(d.id)$b$);
select pg_temp.patch_fn('expire_driver_subscriptions_offline_v1()',
  $a$    select d.id
$a$, $b$    select d.id, public.driver_work_block_v1(d.id) as cause
$b$);
select pg_temp.patch_fn('expire_driver_subscriptions_offline_v1()',
  $a$          'Tu plan acaba de vencer',
          'Te desconectamos porque tu suscripción venció. Compra un plan para volver a conectarte y recibir viajes.',
          'driver_subscription_expired',
          jsonb_build_object('channel', v_channel),$a$,
  $b$          case r.cause when 'saldo' then 'Precio fijo en pausa' when 'ambos' then 'Sin plan y sin saldo'
            else 'Tu plan acaba de vencer' end,
          case r.cause
            when 'saldo' then 'Te desconectamos porque tu saldo no alcanza. Recarga para volver a recibir viajes.'
            when 'ambos' then 'Te desconectamos. Compra un plan para los ofertados o recarga tu saldo para los de precio fijo.'
            else 'Te desconectamos porque tu suscripción venció. Compra un plan para volver a conectarte y recibir viajes.' end,
          case r.cause when 'saldo' then 'driver_balance_paused' else 'driver_subscription_expired' end,
          jsonb_build_object('channel', v_channel, 'cause', r.cause),$b$);

-- 6. Reservar la comisión al asignar -------------------------------------------------------------

create or replace function public.driver_commission_reserve_v1(
  r public.ride_requests, p_driver uuid, p_trip uuid, p_fare numeric, p_strict boolean)
returns void language plpgsql security definer set search_path to 'public' as $function$
declare c public.driver_trip_commissions%rowtype; q record;
begin
  if r.id is null or p_driver is null then return; end if;
  select * into c from public.driver_trip_commissions x where x.ride_request_id = r.id for update;
  if found then
    if c.status in ('charged','free','error') then return; end if;
    if c.status = 'reserved' and c.driver_id = p_driver then
      update public.driver_trip_commissions x set trip_id = coalesce(p_trip, x.trip_id)
       where x.ride_request_id = r.id;
      return;
    end if;
    update public.driver_trip_commissions x set status = 'cancelled', closed_at = now()
     where x.ride_request_id = r.id and x.status = 'reserved';
  end if;
  -- Solo paga comisión quien eligió precio fijo.
  if r.zone_id is null or not public.driver_work_modes_on_v1(r.zone_id, r.channel)
     or not public.driver_ride_is_fixed_v1(r) or not public.driver_fixed_on_v1(p_driver) then
    return;
  end if;
  select * into q from public.driver_ride_money_v1(r, p_fare);
  perform 1 from public.wallet_country_accounts w
    where w.user_id = p_driver and w.country_code = q.country_code and w.channel = r.channel for update;
  if public.driver_work_balance_v1(p_driver, q.country_code, r.channel) < greatest(q.min_balance, q.commission) then
    if not p_strict then return; end if;
    raise exception '%', case when auth.uid() = p_driver
      then 'Recarga tu saldo para recibir viajes de precio fijo'
      else 'El conductor no tiene saldo para la comisión de este viaje' end;
  end if;
  insert into public.driver_trip_commissions as x(
    ride_request_id, trip_id, driver_id, channel, zone_id, country_code, currency, ride_value, percent, amount)
  values (r.id, p_trip, p_driver, r.channel, r.zone_id, q.country_code, q.currency, q.ride_value, q.percent, q.commission)
  on conflict (ride_request_id) do update set
    trip_id = excluded.trip_id, driver_id = excluded.driver_id, channel = excluded.channel,
    zone_id = excluded.zone_id, country_code = excluded.country_code, currency = excluded.currency,
    ride_value = excluded.ride_value, percent = excluded.percent, amount = excluded.amount,
    status = 'reserved', created_at = now(), closed_at = null, error_detail = null, wallet_transaction_id = null
   where x.status = 'cancelled';
end;
$function$;

-- Viaje en espera o programado: se acuerda al aceptarlo, no cuando empieza.
create or replace function public.driver_commission_on_request_v1()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
declare
  v_new uuid := coalesce(new.queued_driver_id, new.reserved_driver_id);
  v_old uuid := coalesce(old.queued_driver_id, old.reserved_driver_id);
begin
  if new.status in ('cancelled','expired')
     or (v_new is null and v_old is not null and new.status in ('searching','offers_received')) then
    update public.driver_trip_commissions x set status = 'cancelled', closed_at = now()
     where x.ride_request_id = new.id and x.status = 'reserved' and x.trip_id is null;
  elsif v_new is not null and v_new is distinct from v_old then
    perform public.driver_commission_reserve_v1(new, v_new, null, null, true);
  end if;
  return null;
end;
$function$;
drop trigger if exists driver_commission_on_request on public.ride_requests;
create trigger driver_commission_on_request
  after update of status, queued_driver_id, reserved_driver_id on public.ride_requests
  for each row execute function public.driver_commission_on_request_v1();

create or replace function public.driver_commission_on_trip_v1()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
declare r public.ride_requests%rowtype;
begin
  if new.status = 'cancelled' then
    update public.driver_trip_commissions x set status = 'cancelled', closed_at = now()
     where x.trip_id = new.id and x.status = 'reserved';
    return null;
  end if;
  if tg_op = 'INSERT' or old.status = 'cancelled'
     or (new.driver_id is distinct from old.driver_id and old.status <> 'completed') then
    select * into r from public.ride_requests q where q.id = new.ride_request_id;
    -- Lo que ya estaba aceptado no falla aquí: cortaría el viaje que acaba de terminar.
    perform public.driver_commission_reserve_v1(r, new.driver_id, new.id, new.final_fare,
      auth.uid() is not null and new.driver_id is distinct from r.queued_driver_id
        and new.driver_id is distinct from r.reserved_driver_id);
  end if;
  return null;
end;
$function$;
drop trigger if exists zzzz_driver_commission on public.trips;
create trigger zzzz_driver_commission
  after insert or update of driver_id, status on public.trips
  for each row execute function public.driver_commission_on_trip_v1();

-- 7. Cobrar una sola vez ------------------------------------------------------------------------

-- Los viajes sin comisión ganados en retos se gastan solo donde había comisión que cobrar.
select pg_temp.patch_fn('consume_benefit_driver_trip_credit()',
  $a$if v_zone_id is null or v_service_mode='parcel' then return new; end if;$a$,
  $b$if v_zone_id is null or v_service_mode='parcel' then return new; end if;
  if public.driver_work_modes_on_v1(v_zone_id,new.channel) and not exists(
    select 1 from public.driver_trip_commissions x where x.trip_id=new.trip_id
      and x.driver_id=v_trip.driver_id and x.status='reserved' and x.amount>0) then return new; end if;$b$);
select pg_temp.patch_fn('consume_benefit_driver_trip_credit()',
  $a$where id=v_credit.id;$a$,
  $b$where id=v_credit.id;
    update public.driver_trip_commissions set status='free',closed_at=now()
      where trip_id=new.trip_id and status='reserved';$b$);

-- Va después de «settle_trip_benefits_for_payment» (orden alfabético): esa función acredita el
-- cupón y deja la comisión en 0; aquí se cobra y se escribe la definitiva. El adicional ya se
-- acreditó al completar el viaje.
create or replace function public.settle_trip_commission_for_payment()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
declare c public.driver_trip_commissions%rowtype; v_ledger uuid;
begin
  if new.status <> 'paid' or new.trip_id is null then return null; end if;
  if tg_op = 'UPDATE' and old.status = 'paid' then return null; end if;
  if not exists (select 1 from public.trips t where t.id = new.trip_id and t.status = 'completed') then return null; end if;
  begin
    select * into c from public.driver_trip_commissions x
     where x.trip_id = new.trip_id and x.status = 'reserved' and x.driver_id = new.payee_id for update;
    if not found then return null; end if;
    if c.amount > 0 then
      insert into public.wallet_transactions(user_id, amount, type, status, reference, trip_id, country_code, channel)
      values (c.driver_id, -c.amount, 'commission', 'completed', 'commission:trip:' || c.trip_id::text,
              c.trip_id, c.country_code, c.channel)
      returning id into v_ledger;
      if c.channel = 'production' then
        perform public.mirror_legacy_wallet_delta(c.driver_id, c.currency, -c.amount);
      end if;
    end if;
    update public.payment_transactions p
       set commission_percent = c.percent, commission_amount = c.amount,
           driver_net_amount = coalesce(p.amount, 0) - c.amount
     where p.id = new.id;
    update public.driver_trip_commissions x
       set status = 'charged', closed_at = now(), wallet_transaction_id = v_ledger
     where x.ride_request_id = c.ride_request_id;
  exception when others then
    -- El bloque se deshizo: no quedó dinero a medias y el viaje termina igual.
    update public.driver_trip_commissions x set status = 'error', error_detail = sqlerrm, closed_at = now()
     where x.trip_id = new.trip_id and x.status = 'reserved';
    raise warning 'Comisión del viaje %: %', new.trip_id, sqlerrm;
  end;
  return null;
end;
$function$;
drop trigger if exists settle_trip_commission_for_payment on public.payment_transactions;
create trigger settle_trip_commission_for_payment
  after insert or update of status on public.payment_transactions
  for each row execute function public.settle_trip_commission_for_payment();

-- 8. Beneficios del conductor: solo en precio fijo ----------------------------------------------

select pg_temp.patch_fn('driver_zone_extra_quote_v1(uuid,uuid,boolean)',
  $a$  if not public.feature_switch_enabled_v1('driver_zone_extras_enabled', p_driver, q.zone_id, q.channel) then$a$,
  $b$  if q.service_mode <> 'parcel' and public.driver_work_modes_on_v1(q.zone_id, q.channel)
     and (coalesce(q.pricing_mode, 'offer') <> 'fixed' or not public.driver_fixed_on_v1(p_driver)) then
    return;
  end if;
  if not public.feature_switch_enabled_v1('driver_zone_extras_enabled', p_driver, q.zone_id, q.channel) then$b$);
select pg_temp.patch_fn('my_driver_zone_extras_v1(text)',
  $a$  -- Sin barrios no hay nada que mostrar.
  if not found or not exists$a$,
  $b$  -- Sin barrios no hay nada que mostrar.
  if not found or (not s.pays_parcels and public.driver_work_modes_on_v1(v_zone, v_channel)
                   and not public.driver_fixed_on_v1(v_uid)) or not exists$b$);
select pg_temp.patch_fn('my_driver_zone_extras_v1(text)',
  $a$    'driver_done', v_done,$a$,
  $b$    'driver_done', v_done,
    'fixed_only', public.driver_work_modes_on_v1(v_zone, v_channel),$b$);

select pg_temp.patch_fn('settle_trip_benefits_for_payment()',
  $a$and (r.zone_id=v_request.zone_id or v_config->>'zone_scope'='all') and r.service_mode<>'parcel'$a$,
  $b$and (r.zone_id=v_request.zone_id or v_config->>'zone_scope'='all') and r.service_mode<>'parcel' and public.driver_ride_counts_v1(r)$b$);
select pg_temp.patch_fn('settle_trip_benefits_for_payment()',
  $a$       and v_enrolled_at is not null$a$,
  $b$       and v_enrolled_at is not null and public.driver_ride_counts_v1(v_request)$b$);
select pg_temp.patch_fn('settle_trip_benefits_for_payment()',
  $a$v_free_trips:=coalesce(nullif(v_config->>'driver_no_commission_trips','')::integer,0);$a$,
  $b$v_free_trips:=case when public.driver_ride_counts_v1(v_request) then coalesce(nullif(v_config->>'driver_no_commission_trips','')::integer,0) else 0 end;$b$);
select pg_temp.patch_fn('my_benefits_overview(text,text)',
  $a$and r.service_mode<>'parcel'$a$, $b$and r.service_mode<>'parcel' and public.driver_ride_counts_v1(r)$b$);
select pg_temp.patch_fn('my_benefits_overview(text,text)',
  $a$and exists (select 1 from public.driver_profiles dp where dp.id = v_uid)))$a$,
  $b$and exists (select 1 from public.driver_profiles dp where dp.id = v_uid)
                 and (not public.driver_work_modes_on_v1(v_zone, p_channel) or public.driver_fixed_on_v1(v_uid))))$b$);
select pg_temp.patch_fn('driver_join_benefit_challenge(uuid,text)',
  $a$  select * into v_program from public.benefit_programs p where p.id=p_program_id$a$,
  $b$  if public.driver_work_modes_on_v1(v_zone,p_channel) and not public.driver_fixed_on_v1(v_uid) then
    raise exception 'Los retos son para viajes de precio fijo. Enciéndelo en «Qué viajes recibo».'; end if;
  select * into v_program from public.benefit_programs p where p.id=p_program_id$b$);
select pg_temp.patch_fn('admin_driver_challenge_progress_v1(uuid,text)',
  $a$and r.service_mode <> 'parcel'$a$, $b$and r.service_mode <> 'parcel' and public.driver_ride_counts_v1(r)$b$, 2);
select pg_temp.patch_fn('admin_driver_challenge_history_v1(uuid,text)',
  $a$and r.service_mode <> 'parcel'$a$, $b$and r.service_mode <> 'parcel' and public.driver_ride_counts_v1(r)$b$);

-- Referidos de conductores: cuentan los fijos, y el porcentaje «de la comisión» sale de la
-- comisión cobrada de verdad (la fila del disparador todavía dice 0).
select pg_temp.patch_fn('settle_driver_benefit_referrals()',
  $a$ if not found or v_request.channel<>new.channel then return new; end if;$a$,
  $b$ if not found or v_request.channel<>new.channel then return new; end if;
 if v_request.service_mode<>'parcel' and not public.driver_ride_counts_v1(v_request) then return new; end if;$b$);
select pg_temp.patch_fn('settle_driver_benefit_referrals()',
  $a$greatest(coalesce(new.commission_amount,0),0)$a$,
  $b$greatest(coalesce((select x.amount from public.driver_trip_commissions x where x.trip_id=new.trip_id and x.status='charged'),new.commission_amount,0),0)$b$, 2);

-- 9. Lo que usa la app del conductor ------------------------------------------------------------

create or replace function public.my_driver_work_modes_v1(p_channel text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_uid uuid := auth.uid(); v_channel text := public.driver_zone_extra_channel_v1(p_channel);
  v_zone uuid; v_offered boolean; v_fixed boolean; v_balance numeric; s record;
  v_required boolean; v_until timestamptz;
begin
  select dp.zone_id into v_zone from public.driver_profiles dp where dp.id = v_uid;
  if v_zone is null or not public.driver_work_modes_on_v1(v_zone, v_channel) then
    return jsonb_build_object('enabled', false);
  end if;
  select m.offered, m.fixed into v_offered, v_fixed from public.driver_work_modes m where m.driver_id = v_uid;
  v_offered := coalesce(v_offered, true); v_fixed := coalesce(v_fixed, false);
  select * into s from public.driver_work_settings_v1(v_zone, v_channel);
  v_balance := public.driver_work_balance_v1(v_uid, s.country_code, v_channel);
  select f.enforce_access into v_required
    from public.subscription_group_flags(v_zone, public.subscription_group_for_driver(v_uid, v_zone)) f;
  select max(x.expires_at) into v_until from public.driver_zone_subscriptions x
   where x.driver_id = v_uid and x.zone_id = v_zone and x.status = 'active' and x.expires_at > now();
  return jsonb_build_object(
    'enabled', true, 'offered', v_offered, 'fixed', v_fixed,
    'percent', s.percent, 'min_balance', s.min_balance, 'low_balance', s.low_balance,
    'currency', s.currency, 'balance', v_balance,
    'fixed_state', case when not v_fixed then 'off' when v_balance < s.min_balance then 'paused'
                        when v_balance < s.low_balance then 'low' else 'ok' end,
    'plan_required', coalesce(v_required, false),
    'plan_ok', public.driver_subscription_allows_dispatch(v_uid),
    'plan_until', v_until,
    'block', public.driver_work_block_v1(v_uid));
end;
$function$;

create or replace function public.set_my_driver_work_modes_v1(p_offered boolean, p_fixed boolean, p_channel text)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare v_uid uuid := auth.uid(); v_channel text := public.driver_zone_extra_channel_v1(p_channel); v_zone uuid;
begin
  if p_offered is null or p_fixed is null or not (p_offered or p_fixed) then
    raise exception 'Elige al menos uno';
  end if;
  select dp.zone_id into v_zone from public.driver_profiles dp where dp.id = v_uid;
  if not found then raise exception 'Solo para conductores'; end if;
  if v_zone is null or not public.driver_work_modes_on_v1(v_zone, v_channel) then
    raise exception 'Esta opción no está disponible en tu ciudad';
  end if;
  insert into public.driver_work_modes(driver_id, offered, fixed) values (v_uid, p_offered, p_fixed)
  on conflict (driver_id) do update set offered = excluded.offered, fixed = excluded.fixed, updated_at = now();
  return public.my_driver_work_modes_v1(v_channel);
end;
$function$;

-- Montos de cada solicitud. La app no calcula la comisión por su cuenta.
create or replace function public.my_driver_ride_money_v1(p_channel text, p_ids uuid[])
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare v_uid uuid := auth.uid(); v_channel text := public.driver_zone_extra_channel_v1(p_channel);
begin
  if coalesce(cardinality(p_ids),0) > 50 then raise exception 'Máximo 50 solicitudes'; end if;
  if not public.driver_fixed_on_v1(v_uid) then return '{}'::jsonb; end if;
  return coalesce((
    select jsonb_object_agg(r.id::text, jsonb_build_object(
      'value', m.ride_value, 'passenger_pays', m.passenger_pays, 'coupon', m.coupon,
      'percent', coalesce(c.percent, m.percent), 'commission', coalesce(c.amount, m.commission),
      'extra', coalesce(x.amount, 0), 'extra_name', x.zone_name,
      'net', m.ride_value + coalesce(x.amount, 0) - coalesce(c.amount, m.commission)))
      from public.ride_requests r
     cross join lateral public.driver_ride_money_v1(r) m
      left join public.driver_trip_commissions c
        on c.ride_request_id = r.id and c.driver_id = v_uid and c.status = 'reserved'
      left join lateral public.driver_zone_extra_quote_v1(r.id, v_uid, true) x on true
     where r.id = any(p_ids) and r.channel = v_channel
       and public.driver_work_modes_on_v1(r.zone_id, r.channel) and public.driver_ride_is_fixed_v1(r)
       -- Solo lo que se le ofrece a este conductor.
       and (r.dispatch_style = 'bidding' and r.status in ('searching','offers_received')
            or exists (select 1 from public.ride_dispatch_attempts a
                        where a.ride_request_id = r.id and a.driver_id = v_uid)
            or c.ride_request_id is not null)
  ), '{}'::jsonb);
end;
$function$;

-- 10. Panel -------------------------------------------------------------------------------------

create or replace function public.admin_driver_work_guard_v1()
returns void language plpgsql stable security definer set search_path to 'public' as $function$
begin
  if auth.uid() is null or not public.is_admin()
     or coalesce(public.admin_access_context()->>'role','') <> 'super_admin' then
    raise exception 'Solo el administrador central puede ver o cambiar esto';
  end if;
end;
$function$;

create or replace function public.driver_work_people_v1(p_zone_id uuid, p_channel text)
returns table(driver_id uuid, name text, avatar_url text, offered boolean, fixed boolean, balance numeric, paused boolean)
language sql stable security definer set search_path to 'public' as $function$
  select d.id, coalesce(nullif(trim(u.full_name),''),'Conductor'), u.avatar_url,
         coalesce(m.offered, true), coalesce(m.fixed, false), b.balance,
         coalesce(m.fixed, false) and b.balance < s.min_balance
    from public.driver_profiles d
    join public.users u on u.id = d.id
    left join public.account_runtime_bindings rb on rb.user_id = d.id
    left join public.driver_work_modes m on m.driver_id = d.id
   cross join lateral public.driver_work_settings_v1(p_zone_id, p_channel) s
   cross join lateral (select public.driver_work_balance_v1(d.id, s.country_code, p_channel) as balance) b
   where d.zone_id = p_zone_id and d.approval_status = 'approved' and u.account_status = 'active'
     and public.admin_people_channel_v1(d.id, rb.environment) = p_channel
$function$;

create or replace function public.admin_driver_work_get_v1(p_zone_id uuid, p_channel text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare v_channel text; s record;
begin
  perform public.admin_driver_work_guard_v1();
  v_channel := public.admin_assert_environment(p_channel);
  p_zone_id := public.admin_scope_zone(p_zone_id);
  select * into s from public.driver_work_settings_v1(p_zone_id, v_channel);
  if not found then raise exception 'Zona no encontrada'; end if;
  return jsonb_build_object(
    'enabled', public.driver_work_modes_on_v1(p_zone_id, v_channel),
    'currency', s.currency, 'version', s.version,
    'settings', jsonb_build_object('percent', s.percent, 'min_balance', s.min_balance,
      'low_balance', s.low_balance, 'parcels_commission', s.parcels),
    'counts', (select jsonb_build_object(
        'offered', count(*) filter (where p.offered and not p.fixed),
        'fixed', count(*) filter (where p.fixed and not p.offered),
        'both', count(*) filter (where p.fixed and p.offered),
        'paused', count(*) filter (where p.paused))
      from public.driver_work_people_v1(p_zone_id, v_channel) p));
end;
$function$;

create or replace function public.admin_driver_work_people_v1(p_zone_id uuid, p_channel text, p_group text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare v_channel text;
begin
  perform public.admin_driver_work_guard_v1();
  v_channel := public.admin_assert_environment(p_channel);
  p_zone_id := public.admin_scope_zone(p_zone_id);
  if p_group is null or p_group not in ('offered','fixed','both','paused') then raise exception 'Grupo inválido'; end if;
  return coalesce((select jsonb_agg(to_jsonb(p) order by p.name) from public.driver_work_people_v1(p_zone_id, v_channel) p
    where case p_group when 'offered' then p.offered and not p.fixed when 'fixed' then p.fixed and not p.offered
      when 'both' then p.fixed and p.offered else p.paused end), '[]'::jsonb);
end;
$function$;

create or replace function public.admin_driver_work_save_v1(p_zone_id uuid, p_channel text, p_version integer, p_settings jsonb)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare v_channel text; s record; v_percent numeric; v_min numeric; v_low numeric; v_max numeric; v_key text;
begin
  perform public.admin_driver_work_guard_v1();
  v_channel := public.admin_assert_environment(p_channel);
  p_zone_id := public.admin_scope_zone(p_zone_id);
  perform pg_advisory_xact_lock(hashtextextended('driver_work:'||p_zone_id::text||':'||v_channel, 0));
  select * into s from public.driver_work_settings_v1(p_zone_id, v_channel);
  if not found then raise exception 'Zona no encontrada'; end if;
  if p_version is distinct from s.version then
    raise exception 'Alguien más cambió estos ajustes. Vuelve a cargar.';
  end if;
  foreach v_key in array array['percent','min_balance','low_balance'] loop
    if jsonb_typeof(p_settings->v_key) is distinct from 'number' then raise exception 'Faltan datos'; end if;
  end loop;
  if jsonb_typeof(p_settings->'parcels_commission') is distinct from 'boolean' then raise exception 'Faltan datos'; end if;
  v_percent := round((p_settings->>'percent')::numeric, 2);
  v_min := round((p_settings->>'min_balance')::numeric, 2);
  v_low := round((p_settings->>'low_balance')::numeric, 2);
  v_max := case when s.currency = 'CLP' then 100000 else 1000 end;
  if v_percent < 0 or v_percent > 30 then raise exception 'La comisión debe estar entre 0 y 30'; end if;
  if v_min < 0 or v_min > v_max then raise exception 'El saldo mínimo debe estar entre 0 y %', v_max; end if;
  if v_low < v_min or v_low > v_max then
    raise exception 'El aviso debe ser igual o mayor que el saldo mínimo, y como máximo %', v_max;
  end if;
  insert into public.driver_work_settings(channel, zone_id, commission_percent, min_balance, low_balance,
    parcels_commission, version, updated_by)
  values (v_channel, p_zone_id, v_percent, v_min, v_low, (p_settings->>'parcels_commission')::boolean, 1, auth.uid())
  on conflict (channel, zone_id) do update set commission_percent = excluded.commission_percent,
    min_balance = excluded.min_balance, low_balance = excluded.low_balance,
    parcels_commission = excluded.parcels_commission,
    version = public.driver_work_settings.version + 1, updated_by = auth.uid(), updated_at = now();
  perform public.admin_log_action('driver_work_save', 'service_zone', p_zone_id::text,
    jsonb_build_object('channel', v_channel, 'settings', p_settings,
      'previous', jsonb_build_object('percent', s.percent, 'min_balance', s.min_balance,
        'low_balance', s.low_balance, 'parcels_commission', s.parcels)));
  return public.admin_driver_work_get_v1(p_zone_id, v_channel);
end;
$function$;

-- Bloque «Cómo trabaja» de la ficha del conductor.
create or replace function public.admin_driver_work_card_v1(p_driver_id uuid, p_channel text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare v_zone uuid; v_channel text := public.normalize_runtime_channel(p_channel); s record;
  v_offered boolean; v_fixed boolean; v_balance numeric; v_plan jsonb;
begin
  perform public.admin_assert_target_environment(p_driver_id, v_channel);
  if public.admin_zone_role_now() = 'operator' then
    perform public.admin_operator_assert_record('drivers', 'driver', p_driver_id);
  end if;
  select dp.zone_id into v_zone from public.driver_profiles dp where dp.id = p_driver_id;
  if v_zone is null or not public.driver_work_modes_on_v1(v_zone, v_channel) then
    return jsonb_build_object('enabled', false);
  end if;
  select m.offered, m.fixed into v_offered, v_fixed from public.driver_work_modes m where m.driver_id = p_driver_id;
  select * into s from public.driver_work_settings_v1(v_zone, v_channel);
  select jsonb_build_object('name', p.name, 'expires_at', x.expires_at) into v_plan
    from public.driver_zone_subscriptions x join public.driver_subscription_plans p on p.id = x.plan_id
   where x.driver_id = p_driver_id and x.zone_id = v_zone and x.status = 'active' and x.expires_at > now()
   order by x.expires_at desc limit 1;
  v_balance := public.driver_work_balance_v1(p_driver_id, s.country_code, v_channel);
  return jsonb_build_object('enabled', true, 'offered', coalesce(v_offered, true), 'fixed', coalesce(v_fixed, false),
    'paused', coalesce(v_fixed, false) and v_balance < s.min_balance, 'plan', v_plan, 'currency', s.currency)
    || case when public.is_admin() then jsonb_build_object('balance', v_balance,
      'month_commissions', (select coalesce(sum(c.amount), 0) from public.driver_trip_commissions c
        where c.driver_id = p_driver_id and c.channel = v_channel and c.country_code = s.country_code
          and c.status = 'charged' and c.closed_at >= public.zone_period_start_v1(v_zone, 'month')))
      else '{}'::jsonb end;
end;
$function$;

-- 11. Permisos: lo interno no se llama desde la app ---------------------------------------------

do $acl$
declare f text;
begin
  foreach f in array array[
    'driver_work_modes_on_v1(uuid,text)','driver_work_settings_v1(uuid,text)',
    'driver_commission_held_v1(uuid,text,text)','driver_work_balance_v1(uuid,text,text)',
    'driver_ride_is_fixed_v1(public.ride_requests)','driver_ride_money_v1(public.ride_requests,numeric)',
    'driver_ride_block_v1(uuid,public.ride_requests)','driver_can_take_ride_v1(uuid,public.ride_requests)',
    'driver_work_block_v1(uuid)','driver_can_work_v1(uuid)','driver_can_take_delivery_v1(uuid,text)',
    'driver_ride_counts_v1(public.ride_requests)','driver_fixed_on_v1(uuid)',
    'driver_commission_reserve_v1(public.ride_requests,uuid,uuid,numeric,boolean)',
    'driver_commission_on_request_v1()','driver_commission_on_trip_v1()','settle_trip_commission_for_payment()',
    'admin_driver_work_guard_v1()','driver_work_people_v1(uuid,text)'] loop
    execute 'revoke all on function public.' || f || ' from public, anon, authenticated';
  end loop;
  foreach f in array array[
    'my_driver_work_modes_v1(text)','set_my_driver_work_modes_v1(boolean,boolean,text)',
    'my_driver_ride_money_v1(text,uuid[])','admin_driver_work_get_v1(uuid,text)',
    'admin_driver_work_people_v1(uuid,text,text)','admin_driver_work_save_v1(uuid,text,integer,jsonb)',
    'admin_driver_work_card_v1(uuid,text)'] loop
    execute 'revoke all on function public.' || f || ' from public, anon';
    execute 'grant execute on function public.' || f || ' to authenticated';
  end loop;
end $acl$;
drop function pg_temp.patch_fn(text,text,text,integer);
