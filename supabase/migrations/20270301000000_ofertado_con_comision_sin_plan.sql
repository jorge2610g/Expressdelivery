-- Regla del propietario (2027-01-01): con «Ofertado y precio fijo» encendido, el conductor sin plan
-- recibe todos los viajes, como el que tiene plan, y paga la misma comisión sobre el precio acordado.
-- Con plan nada cambia. «Pedir sin destino» no tiene precio en la app: lo recibe, sin comisión que
-- calcular. Los envíos siguen como estaban. Cupones, retos y adicionales, solo en precio fijo.

-- ¿Este viaje paga comisión si el conductor no tiene plan?
create or replace function public.driver_ride_pays_commission_v1(r public.ride_requests)
returns boolean language sql stable security definer set search_path to 'public' as $function$
  select public.driver_ride_is_fixed_v1(r)
      or (coalesce(r.pricing_mode, 'offer') in ('offer', 'driver_offer')
          and coalesce(r.service_mode, 'taxi') <> 'parcel')
$function$;
revoke all on function public.driver_ride_pays_commission_v1(public.ride_requests) from public, anon, authenticated;

-- Sin plan recibe los dos; con plan, lo que eligió.
create or replace function public.driver_work_choice_v1(p_driver uuid)
returns table(has_plan boolean, offered boolean, fixed boolean)
language sql stable security definer set search_path to 'public' as $function$
  select p.has_plan,
         not p.has_plan or coalesce(m.offered, true),
         not p.has_plan or coalesce(m.fixed, true)
    from (select public.driver_subscription_allows_dispatch(p_driver) as has_plan) p
    left join public.driver_work_modes m on m.driver_id = p_driver
$function$;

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
  -- Su oferta ya pasó el límite al enviarla: el pasajero puede elegirla.
  if not public.driver_ride_is_fixed_v1(r) and exists (
       select 1 from public.driver_offers o
        where o.ride_request_id = r.id and o.driver_id = p_driver
          and (o.status = 'selected' or (o.status = 'pending' and o.expires_at > now()))) then
    return null;
  end if;
  select * into q from public.driver_ride_money_v1(r);
  select * into s from public.driver_work_settings_v1(r.zone_id, r.channel);
  -- Sin precio todavía (sin destino, o lo pone el conductor) cuenta la comisión más chica de la ciudad.
  if public.driver_work_balance_v1(p_driver, q.country_code, r.channel)
       - (case when q.ride_value > 0 then q.commission else s.min_commission end) < -s.debt_limit then
    return 'Llegaste al límite de tu deuda. Recarga para recibir viajes';
  end if;
  return null;
end;
$function$;

-- Al ofertar, el límite se mide con el precio que propone el conductor.
create or replace function public.enforce_driver_subscription_offer()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
declare v_block text; r public.ride_requests%rowtype;
begin
  select * into r from public.ride_requests x where x.id = new.ride_request_id;
  if found then
    if not public.driver_ride_is_fixed_v1(r) then
      r.proposed_fare := coalesce(new.proposed_fare, r.proposed_fare);
    end if;
    v_block := public.driver_ride_block_v1(new.driver_id, r);
  else
    v_block := case when public.driver_subscription_allows_dispatch(new.driver_id) then null
                    else 'Tu suscripción no está activa' end;
  end if;
  if v_block is not null then raise exception '%', v_block; end if;
  return new;
end;
$function$;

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
     or not public.driver_ride_pays_commission_v1(r)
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
  -- En ofertado el límite ya se midió al ofertar: la elección del pasajero no falla aquí.
  if public.driver_ride_is_fixed_v1(r)
     and public.driver_work_balance_v1(p_driver, q.country_code, r.channel) - q.commission < -s.debt_limit then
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

-- Los avisos al vencer el plan o llegar al límite ya no hablan solo de precio fijo.
do $do$
declare v text; n text;
begin
  v := pg_get_functiondef('public.expire_driver_subscriptions_offline_v1()'::regprocedure);
  n := replace(v, '''Precio fijo en pausa''', '''Viajes en pausa''');
  if n = v then raise exception 'No se encontró el título de la pausa'; end if;
  v := n;
  n := replace(v, 'Ahora recibes solo viajes de precio fijo, con ', 'Sigues recibiendo viajes, ahora con ');
  if n = v then raise exception 'No se encontró el aviso del plan vencido'; end if;
  v := n;
  n := replace(v, 'Compra un plan para recibir todos sin comisión.', 'Compra un plan para trabajar sin comisión.');
  if n = v then raise exception 'No se encontró el final del aviso del plan vencido'; end if;
  execute n;
end
$do$;
