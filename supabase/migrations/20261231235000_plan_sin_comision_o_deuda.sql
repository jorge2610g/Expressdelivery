-- «Plan sin comisión, o precio fijo con comisión y límite de deuda» (propietario, 2026-12-26).
-- Reemplaza el prepago de 20261231180000:
--   Con plan vigente: elige ofertado, precio fijo o los dos, y no paga comisión por viaje.
--   Sin plan: recibe solo precio fijo, paga el % por viaje y puede deber hasta un límite.
-- Todo sigue detrás de «driver_work_modes_enabled»: apagado, cada función responde lo mismo
-- que antes. Envíos y pedidos de locales no cambian.

-- 1. Límite de deuda ----------------------------------------------------------------------------

-- null = valor de fábrica (10 BOB / 1400 CLP). min_balance y low_balance quedan sin uso.
alter table public.driver_work_settings
  add column if not exists debt_limit numeric(12,2) check (debt_limit >= 0);

drop function public.driver_work_settings_v1(uuid, text);
create function public.driver_work_settings_v1(p_zone_id uuid, p_channel text)
returns table(percent numeric, debt_limit numeric, min_commission numeric, parcels boolean,
              version integer, currency text, country_code text)
language sql stable security definer set search_path to 'public' as $function$
  select coalesce(s.commission_percent, 10),
         coalesce(s.debt_limit, case when upper(z.currency_code) = 'CLP' then 1400 else 10 end),
         -- La comisión más chica posible en la ciudad; sin tarifa fija, 0.
         coalesce(round(
           (select min(f.minimum_fare) from public.fare_rules f
             where f.active and f.scope_type = 'zone_service' and f.zone_id = z.id
               and f.price_mode = 'fixed' and f.service_key not like 'parcel%' and f.minimum_fare > 0)
           * coalesce(s.commission_percent, 10) / 100,
           case when upper(z.currency_code) = 'CLP' then 0 else 2 end), 0),
         coalesce(s.parcels_commission, false), coalesce(s.version, 0),
         upper(z.currency_code), z.country_code
    from public.service_zones z
    left join public.driver_work_settings s on s.zone_id = z.id and s.channel = p_channel
   where z.id = p_zone_id
$function$;
revoke all on function public.driver_work_settings_v1(uuid, text) from public, anon, authenticated;

-- 2. La elección efectiva: la usan los bloqueos, la app y el panel --------------------------------

-- Con plan vale lo guardado (sin guardar: los dos). Sin plan: solo precio fijo, sin poder apagarlo.
-- La elección guardada no se toca: vuelve al renovar.
create or replace function public.driver_work_choice_v1(p_driver uuid)
returns table(has_plan boolean, offered boolean, fixed boolean)
language sql stable security definer set search_path to 'public' as $function$
  select p.has_plan,
         p.has_plan and coalesce(m.offered, true),
         not p.has_plan or coalesce(m.fixed, true)
    from (select public.driver_subscription_allows_dispatch(p_driver) as has_plan) p
    left join public.driver_work_modes m on m.driver_id = p_driver
$function$;
revoke all on function public.driver_work_choice_v1(uuid) from public, anon, authenticated;

create or replace function public.driver_fixed_on_v1(p_driver uuid)
returns boolean language sql stable security definer set search_path to 'public' as $function$
  select c.fixed from public.driver_work_choice_v1(p_driver) c
$function$;

-- 3. Montos del viaje (sin el saldo mínimo) -------------------------------------------------------

drop function public.driver_ride_money_v1(public.ride_requests, numeric);
create function public.driver_ride_money_v1(r public.ride_requests, p_fare numeric default null)
returns table(ride_value numeric, passenger_pays numeric, coupon numeric, percent numeric,
              commission numeric, currency text, country_code text)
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
    s.currency, s.country_code;
end;
$function$;
revoke all on function public.driver_ride_money_v1(public.ride_requests, numeric) from public, anon, authenticated;

-- 4. Quién recibe cada viaje y quién puede estar en línea -----------------------------------------

create or replace function public.driver_ride_block_v1(p_driver uuid, r public.ride_requests)
returns text language plpgsql stable security definer set search_path to 'public' as $function$
declare v_choice record; s record; q record;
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
  select * into v_choice from public.driver_work_choice_v1(p_driver);
  -- Con plan solo manda la elección: no hace falta saldo.
  if v_choice.has_plan then
    if public.driver_ride_is_fixed_v1(r) then
      return case when v_choice.fixed then null else 'No tienes encendidos los viajes de precio fijo' end;
    end if;
    return case when v_choice.offered then null else 'No tienes encendidos los viajes ofertados' end;
  end if;
  if not public.driver_ride_is_fixed_v1(r) then return 'Tu suscripción no está activa'; end if;
  select * into q from public.driver_ride_money_v1(r);
  select * into s from public.driver_work_settings_v1(r.zone_id, r.channel);
  if public.driver_work_balance_v1(p_driver, q.country_code, r.channel) - q.commission < -s.debt_limit then
    return 'Llegaste al límite de tu deuda. Recarga para recibir viajes';
  end if;
  return null;
end;
$function$;

-- null = puede estar en línea; si no, la causa: 'plan' (apagado) o 'saldo' (límite de deuda).
create or replace function public.driver_work_block_v1(p_driver uuid)
returns text language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_zone uuid; v_channel text; v_plan boolean; s record;
begin
  v_plan := public.driver_subscription_allows_dispatch(p_driver);
  select dp.zone_id into v_zone from public.driver_profiles dp where dp.id = p_driver;
  v_channel := public.admin_user_runtime_environment(p_driver);
  if v_zone is null or not public.driver_work_modes_on_v1(v_zone, v_channel) then
    return case when v_plan then null else 'plan' end;
  end if;
  -- Con plan siempre hay algo elegido: driver_work_modes exige offered o fixed.
  if v_plan then return null; end if;
  select * into s from public.driver_work_settings_v1(v_zone, v_channel);
  if public.driver_work_balance_v1(p_driver, s.country_code, v_channel) + s.debt_limit >= s.min_commission then
    return null;
  end if;
  return 'saldo';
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
        when 'saldo' then 'Llegaste al límite de tu deuda. Recarga para recibir viajes'
        else 'Tu suscripción no está activa' end;
    end if;
  end if;
  return new;
end;
$function$;

create or replace function public.expire_driver_subscriptions_offline_v1()
returns integer
language plpgsql security definer set search_path to 'public'
as $function$
declare
  r record; v_count integer := 0; v_channel text;
begin
  for r in
    select d.id, public.driver_work_block_v1(d.id) as cause
    from public.driver_profiles d
    where d.online_status = 'online'
      and d.zone_id is not null
      and not public.driver_can_work_v1(d.id)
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
          case r.cause when 'saldo' then 'Precio fijo en pausa' else 'Tu plan acaba de vencer' end,
          case r.cause
            when 'saldo' then 'Llegaste al límite de tu deuda de comisiones. Recarga para volver a recibir viajes, o compra un plan y trabaja sin comisión.'
            else 'Te desconectamos porque tu suscripción venció. Compra un plan para volver a conectarte y recibir viajes.' end,
          case r.cause when 'saldo' then 'driver_balance_paused' else 'driver_subscription_expired' end,
          jsonb_build_object('channel', v_channel, 'cause', r.cause),
          v_channel
        );
      exception when others then null;  -- el aviso nunca debe impedir la desconexión
      end;
    end if;
  end loop;

  -- Plan recién vencido y todavía puede trabajar: un solo aviso de que pasa a precio fijo.
  for r in
    select d.id, d.zone_id
    from public.driver_zone_subscriptions x
    join public.driver_profiles d on d.id = x.driver_id and d.zone_id = x.zone_id
    where x.status in ('active','expired')
      and x.expires_at <= now() and x.expires_at > now() - interval '10 minutes'
      and public.driver_work_modes_on_v1(d.zone_id, coalesce(public.admin_user_runtime_environment(d.id), 'production'))
      and not public.driver_subscription_allows_dispatch(d.id)
      and public.driver_can_work_v1(d.id)
      and not exists (
        select 1 from public.notifications n
        where n.user_id = d.id and n.type = 'driver_plan_ended_fixed' and n.created_at >= x.expires_at)
  loop
    begin
      v_channel := coalesce(public.admin_user_runtime_environment(r.id), 'production');
      insert into public.notifications(user_id, title, body, type, metadata, channel)
      select
        r.id,
        'Tu plan venció',
        'Ahora recibes solo viajes de precio fijo, con ' || replace(trim_scale(s.percent)::text, '.', ',')
          || ' % de comisión. Compra un plan para recibir todos sin comisión.',
        'driver_plan_ended_fixed',
        jsonb_build_object('channel', v_channel),
        v_channel
      from public.driver_work_settings_v1(r.zone_id, v_channel) s;
    exception when others then null;
    end;
  end loop;
  return v_count;
end;
$function$;

-- 5. La comisión: solo sin plan, y nunca pasa del límite ------------------------------------------

create or replace function public.driver_commission_reserve_v1(
  r public.ride_requests, p_driver uuid, p_trip uuid, p_fare numeric, p_strict boolean)
returns void language plpgsql security definer set search_path to 'public' as $function$
declare c public.driver_trip_commissions%rowtype; q record; s record;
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
  elsif p_trip is not null and (r.queued_driver_id = p_driver or r.reserved_driver_id = p_driver) then
    -- Lo aceptó antes (en espera o programado) sin comisión: se respeta aunque el plan haya vencido.
    return;
  end if;
  -- Con plan no hay comisión.
  if r.zone_id is null or not public.driver_work_modes_on_v1(r.zone_id, r.channel)
     or not public.driver_ride_is_fixed_v1(r)
     or (select w.has_plan from public.driver_work_choice_v1(p_driver) w) then
    return;
  end if;
  select * into q from public.driver_ride_money_v1(r, p_fare);
  select * into s from public.driver_work_settings_v1(r.zone_id, r.channel);
  -- Sin fila de billetera (saldo cero) el «for update» no frena nada: el candado sí.
  perform pg_advisory_xact_lock(hashtextextended(
    'driver_commission:' || p_driver::text || ':' || q.country_code || ':' || r.channel, 0));
  perform 1 from public.wallet_country_accounts w
    where w.user_id = p_driver and w.country_code = q.country_code and w.channel = r.channel for update;
  if public.driver_work_balance_v1(p_driver, q.country_code, r.channel) - q.commission < -s.debt_limit then
    if not p_strict then return; end if;
    raise exception '%', case when auth.uid() = p_driver
      then 'Llegaste al límite de tu deuda. Recarga para recibir viajes'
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

-- 6. Lo que usa la app del conductor --------------------------------------------------------------

create or replace function public.my_driver_work_modes_v1(p_channel text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare
  v_uid uuid := auth.uid(); v_channel text := public.driver_zone_extra_channel_v1(p_channel);
  v_zone uuid; v_balance numeric; s record; c record;
  v_required boolean; v_until timestamptz;
begin
  select dp.zone_id into v_zone from public.driver_profiles dp where dp.id = v_uid;
  if v_zone is null or not public.driver_work_modes_on_v1(v_zone, v_channel) then
    return jsonb_build_object('enabled', false);
  end if;
  select * into c from public.driver_work_choice_v1(v_uid);
  select * into s from public.driver_work_settings_v1(v_zone, v_channel);
  v_balance := public.driver_work_balance_v1(v_uid, s.country_code, v_channel);
  select f.enforce_access into v_required
    from public.subscription_flags_for_driver_v1(v_uid, v_zone, public.subscription_group_for_driver(v_uid, v_zone)) f;
  select max(x.expires_at) into v_until from public.driver_zone_subscriptions x
   where x.driver_id = v_uid and x.zone_id = v_zone and x.status = 'active' and x.expires_at > now();
  return jsonb_build_object(
    'enabled', true, 'offered', c.offered, 'fixed', c.fixed, 'can_choose', c.has_plan,
    'percent', s.percent, 'debt_limit', s.debt_limit,
    'min_balance', -s.debt_limit, 'low_balance', -0.7 * s.debt_limit,
    'currency', s.currency, 'balance', v_balance,
    'fixed_state', case
      when not c.fixed then 'off'
      when c.has_plan then 'ok'
      when v_balance + s.debt_limit < s.min_commission then 'paused'
      when v_balance < 0 and v_balance <= -0.7 * s.debt_limit then 'low'
      else 'ok' end,
    'plan_required', coalesce(v_required, false),
    'plan_ok', c.has_plan,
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
  if not (select c.has_plan from public.driver_work_choice_v1(v_uid) c) then
    raise exception 'Compra un plan para elegir qué viajes recibes';
  end if;
  insert into public.driver_work_modes(driver_id, offered, fixed) values (v_uid, p_offered, p_fixed)
  on conflict (driver_id) do update set offered = excluded.offered, fixed = excluded.fixed, updated_at = now();
  return public.my_driver_work_modes_v1(v_channel);
end;
$function$;

-- Montos de cada solicitud. La app no calcula la comisión por su cuenta.
create or replace function public.my_driver_ride_money_v1(p_channel text, p_ids uuid[])
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare v_uid uuid := auth.uid(); v_channel text := public.driver_zone_extra_channel_v1(p_channel); v_choice record;
begin
  if coalesce(cardinality(p_ids),0) > 50 then raise exception 'Máximo 50 solicitudes'; end if;
  select * into v_choice from public.driver_work_choice_v1(v_uid);
  if not v_choice.fixed then return '{}'::jsonb; end if;
  return coalesce((
    select jsonb_object_agg(r.id::text, jsonb_build_object(
      'value', m.ride_value, 'passenger_pays', m.passenger_pays, 'coupon', m.coupon,
      -- Con plan no hay comisión, salvo la que ya quedó reservada al aceptar.
      'percent', coalesce(c.percent, case when v_choice.has_plan then 0 else m.percent end),
      'commission', coalesce(c.amount, case when v_choice.has_plan then 0 else m.commission end),
      'extra', coalesce(x.amount, 0), 'extra_name', x.zone_name,
      'net', m.ride_value + coalesce(x.amount, 0)
             - coalesce(c.amount, case when v_choice.has_plan then 0 else m.commission end)))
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

-- 7. Panel ----------------------------------------------------------------------------------------

drop function public.driver_work_people_v1(uuid, text);
create function public.driver_work_people_v1(p_zone_id uuid, p_channel text)
returns table(driver_id uuid, name text, avatar_url text, offered boolean, fixed boolean, balance numeric,
              paused boolean, has_plan boolean)
language sql stable security definer set search_path to 'public' as $function$
  select d.id, coalesce(nullif(trim(u.full_name),''),'Conductor'), u.avatar_url,
         c.offered, c.fixed, b.balance,
         not c.has_plan and b.balance + s.debt_limit < s.min_commission,
         c.has_plan
    from public.driver_profiles d
    join public.users u on u.id = d.id
    left join public.account_runtime_bindings rb on rb.user_id = d.id
   cross join lateral public.driver_work_choice_v1(d.id) c
   cross join lateral public.driver_work_settings_v1(p_zone_id, p_channel) s
   cross join lateral (select public.driver_work_balance_v1(d.id, s.country_code, p_channel) as balance) b
   where d.zone_id = p_zone_id and d.approval_status = 'approved' and u.account_status = 'active'
     and public.admin_people_channel_v1(d.id, rb.environment) = p_channel
$function$;
revoke all on function public.driver_work_people_v1(uuid, text) from public, anon, authenticated;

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
    -- min_balance y low_balance solo por el panel anterior.
    'settings', jsonb_build_object('percent', s.percent, 'debt_limit', s.debt_limit,
      'parcels_commission', s.parcels, 'min_balance', 0, 'low_balance', 0),
    'counts', (select jsonb_build_object(
        'no_plan', count(*) filter (where not p.has_plan),
        'offered', count(*) filter (where p.has_plan and p.offered and not p.fixed),
        'fixed', count(*) filter (where p.has_plan and p.fixed and not p.offered),
        'both', count(*) filter (where p.has_plan and p.fixed and p.offered),
        'paused', count(*) filter (where p.paused),
        'debt_total', coalesce(sum(-p.balance) filter (where p.balance < 0), 0))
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
  if p_group is null or p_group not in ('no_plan','offered','fixed','both','paused') then
    raise exception 'Grupo inválido';
  end if;
  return coalesce((select jsonb_agg(to_jsonb(p) || jsonb_build_object('plan',
      (select jsonb_build_object('name', q.name, 'expires_at', x.expires_at)
         from public.driver_zone_subscriptions x join public.driver_subscription_plans q on q.id = x.plan_id
        where x.driver_id = p.driver_id and x.zone_id = p_zone_id and x.status = 'active' and x.expires_at > now()
        order by x.expires_at desc limit 1)) order by p.name)
    from public.driver_work_people_v1(p_zone_id, v_channel) p
    where case p_group
      when 'no_plan' then not p.has_plan
      when 'offered' then p.has_plan and p.offered and not p.fixed
      when 'fixed' then p.has_plan and p.fixed and not p.offered
      when 'both' then p.has_plan and p.fixed and p.offered
      else p.paused end), '[]'::jsonb);
end;
$function$;

create or replace function public.admin_driver_work_save_v1(p_zone_id uuid, p_channel text, p_version integer, p_settings jsonb)
returns jsonb language plpgsql security definer set search_path to 'public' as $function$
declare v_channel text; s record; v_percent numeric; v_limit numeric; v_max numeric; v_key text;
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
  foreach v_key in array array['percent','debt_limit'] loop
    if jsonb_typeof(p_settings->v_key) is distinct from 'number' then raise exception 'Faltan datos'; end if;
  end loop;
  if jsonb_typeof(p_settings->'parcels_commission') is distinct from 'boolean' then raise exception 'Faltan datos'; end if;
  v_percent := round((p_settings->>'percent')::numeric, 2);
  v_limit := round((p_settings->>'debt_limit')::numeric, 2);
  v_max := case when s.currency = 'CLP' then 100000 else 1000 end;
  if v_percent < 0 or v_percent > 30 then raise exception 'La comisión debe estar entre 0 y 30'; end if;
  if v_limit < 0 or v_limit > v_max then raise exception 'El límite de deuda debe estar entre 0 y %', v_max; end if;
  insert into public.driver_work_settings(channel, zone_id, commission_percent, min_balance, low_balance,
    debt_limit, parcels_commission, version, updated_by)
  values (v_channel, p_zone_id, v_percent, 0, 0, v_limit, (p_settings->>'parcels_commission')::boolean, 1, auth.uid())
  on conflict (channel, zone_id) do update set commission_percent = excluded.commission_percent,
    debt_limit = excluded.debt_limit, parcels_commission = excluded.parcels_commission,
    version = public.driver_work_settings.version + 1, updated_by = auth.uid(), updated_at = now();
  perform public.admin_log_action('driver_work_save', 'service_zone', p_zone_id::text,
    jsonb_build_object('channel', v_channel, 'settings', p_settings,
      'previous', jsonb_build_object('percent', s.percent, 'debt_limit', s.debt_limit,
        'parcels_commission', s.parcels)));
  return public.admin_driver_work_get_v1(p_zone_id, v_channel);
end;
$function$;

-- Bloque «Cómo trabaja» de la ficha del conductor.
create or replace function public.admin_driver_work_card_v1(p_driver_id uuid, p_channel text)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $function$
declare v_zone uuid; v_channel text := public.normalize_runtime_channel(p_channel); s record; c record;
  v_balance numeric; v_plan jsonb;
begin
  perform public.admin_assert_target_environment(p_driver_id, v_channel);
  if public.admin_zone_role_now() = 'operator' then
    perform public.admin_operator_assert_record('drivers', 'driver', p_driver_id);
  end if;
  select dp.zone_id into v_zone from public.driver_profiles dp where dp.id = p_driver_id;
  if v_zone is null or not public.driver_work_modes_on_v1(v_zone, v_channel) then
    return jsonb_build_object('enabled', false);
  end if;
  select * into c from public.driver_work_choice_v1(p_driver_id);
  select * into s from public.driver_work_settings_v1(v_zone, v_channel);
  select jsonb_build_object('name', p.name, 'expires_at', x.expires_at) into v_plan
    from public.driver_zone_subscriptions x join public.driver_subscription_plans p on p.id = x.plan_id
   where x.driver_id = p_driver_id and x.zone_id = v_zone and x.status = 'active' and x.expires_at > now()
   order by x.expires_at desc limit 1;
  v_balance := public.driver_work_balance_v1(p_driver_id, s.country_code, v_channel);
  return jsonb_build_object('enabled', true, 'offered', c.offered, 'fixed', c.fixed,
    'has_plan', c.has_plan, 'percent', s.percent, 'debt_limit', s.debt_limit,
    'paused', not c.has_plan and v_balance + s.debt_limit < s.min_commission,
    'plan', v_plan, 'currency', s.currency)
    || case when public.is_admin() then jsonb_build_object('balance', v_balance,
      'month_commissions', (select coalesce(sum(t.amount), 0) from public.driver_trip_commissions t
        where t.driver_id = p_driver_id and t.channel = v_channel and t.country_code = s.country_code
          and t.status = 'charged' and t.closed_at >= public.zone_period_start_v1(v_zone, 'month')))
      else '{}'::jsonb end;
end;
$function$;
