-- Pago mixto: el pasajero paga una parte del viaje con su billetera Express y el resto
-- (efectivo o QR del conductor) al conductor. Orden del propietario (2026-12-10).
--
-- Interruptor por alcance (entorno + país + zona): mixed_wallet_payment_enabled.
-- Nace ENCENDIDO solo en Prueba; en Producción apagado (sin regla = apagado).
-- Los conductores con una app que no conoce el pago mixto verían el monto completo en
-- efectivo; por eso Producción debe seguir apagado hasta que todos tengan el APK nuevo.
--
-- Funcionamiento:
--  * El pasajero pide el viaje con efectivo / QR del conductor y marca «usar mi billetera»
--    (ride_requests.wallet_apply_requested). El servidor ignora la marca si el interruptor
--    está apagado, si es un envío, un viaje adicional, un viaje programado o hay cupón que
--    cubre todo el viaje. El monto lo calcula SIEMPRE el servidor: min(saldo disponible, tarifa).
--  * Ese monto se reserva (mixed_payment_holds). La reserva baja el saldo disponible para
--    viajes adicionales y retiros, y se suelta al cancelar / expirar el pedido o cancelar el viaje.
--  * trips.wallet_paid_amount = min(reserva, lo que debe el pasajero tras el cupón). Es lo que el
--    conductor ve «ya pagado con billetera». trips.passenger_due_amount pasa a ser SOLO lo que se
--    cobra en mano / QR.
--  * Al cerrarse el cobro del viaje (cualquier camino: conductor o administración) se debita la
--    billetera del pasajero y se acredita al conductor, una sola vez por viaje (idempotente).
--    Express no cobra comisión sobre viajes de pasajeros.

begin;

-- 1. Interruptor por alcance --------------------------------------------------------------
create or replace function public.feature_switch_scoped_keys_v1()
returns text[]
language sql
immutable
as $function$
  select array[
    'coupon_sequential_dispatch_enabled','coupons_window_enforced',
    'driver_floating_offer_enabled','driver_zone_policy_enabled',
    'passenger_available_coupons_enabled',
    'simulated_drivers_move_enabled','auto_trip_messages_enabled',
    'driver_phone_test_enabled','extra_moto_trips_enabled',
    'motocar_coming_soon_enabled','auto_coming_soon_enabled','driver_in_app_navigation_enabled',
    'whatsapp_verification_enabled','whatsapp_verification_critical_enabled',
    'driver_vector_map_test_enabled','luxand_face_pilot_enabled',
    'doc_review_shadow_enabled','doc_review_enforce_enabled',
    'auto_approval_shadow_enabled','auto_approval_real_enabled',
    'passenger_identity_verification_enabled','rain_surcharge_enabled','rain_simulation_iquique_enabled',
    'didit_id_reader_enabled','zego_calls_enabled',
    'call_normal_enabled','call_whatsapp_enabled',
    'mixed_wallet_payment_enabled'
  ]
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('mixed_wallet_payment_enabled', 'preview', true)
on conflict do nothing;

-- 2. Columnas y tabla de reservas ---------------------------------------------------------
alter table public.ride_requests
  add column if not exists wallet_apply_requested boolean not null default false,
  add column if not exists wallet_apply_amount numeric(12,2) not null default 0
    check (wallet_apply_amount >= 0);

alter table public.trips
  add column if not exists wallet_paid_amount numeric(12,2) not null default 0
    check (wallet_paid_amount >= 0);

create table if not exists public.mixed_payment_holds (
  ride_request_id uuid primary key references public.ride_requests(id) on delete cascade,
  user_id uuid not null,
  channel text not null,
  amount numeric(12,2) not null check (amount > 0),
  state text not null default 'held' check (state in ('held','applied','released')),
  applied_amount numeric(12,2),
  release_reason text,
  created_at timestamptz not null default now(),
  released_at timestamptz
);
create index if not exists mixed_payment_holds_user_idx on public.mixed_payment_holds(user_id, state);
alter table public.mixed_payment_holds enable row level security;
revoke all on public.mixed_payment_holds from public, anon, authenticated;

-- La app inserta el pedido directo: solo la marca la pone el cliente; el monto lo pone el servidor.
grant insert (wallet_apply_requested) on public.ride_requests to authenticated;
grant select (wallet_apply_requested, wallet_apply_amount) on public.ride_requests to authenticated;
grant select (wallet_paid_amount) on public.trips to authenticated;

-- 3. Saldo reservado y saldo disponible ----------------------------------------------------
-- Una reserva cuenta solo mientras el pedido sigue vivo (evita dejar dinero atrapado si el pedido
-- expira sin que nadie cambie su estado).
create or replace function public.mixed_wallet_held_total_v1(p_user uuid, p_country text, p_channel text)
returns numeric
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce(sum(h.amount), 0)
    from public.mixed_payment_holds h
    join public.ride_requests r on r.id = h.ride_request_id
    join public.service_zones z on z.id = r.zone_id
   where h.user_id = p_user and h.channel = p_channel and h.state = 'held'
     and z.country_code = p_country
     and (
       (r.status = 'driver_selected')
       or (r.status in ('searching','offers_received') and (r.expires_at is null or r.expires_at > now()))
     )
$$;
revoke all on function public.mixed_wallet_held_total_v1(uuid, text, text) from public, anon, authenticated;

create or replace function public.extra_trip_available_balance_v1(p_user uuid, p_country text, p_channel text)
returns numeric
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce((select w.balance from public.wallet_country_accounts w
                    where w.user_id = p_user and w.country_code = p_country and w.channel = p_channel), 0)
       - coalesce((select sum(h.amount) from public.extra_trip_holds h
                    where h.user_id = p_user and h.channel = p_channel and h.state = 'held'), 0)
       - public.mixed_wallet_held_total_v1(p_user, p_country, p_channel)
$$;
revoke all on function public.extra_trip_available_balance_v1(uuid, text, text) from public, anon, authenticated;

-- Un retiro tampoco puede tocar dinero reservado para un viaje en curso.
do $do$
declare v_def text;
begin
  select pg_get_functiondef('public.request_wallet_withdrawal_v1(numeric,text,text)'::regprocedure) into v_def;
  if position('mixed_wallet_held_total_v1' in v_def) = 0 then
    if position('if coalesce(v_balance,0) < p_amount then' in v_def) = 0 then
      raise exception 'request_wallet_withdrawal_v1 cambió: revisar el reemplazo';
    end if;
    v_def := replace(v_def, 'if coalesce(v_balance,0) < p_amount then',
      'v_balance := coalesce(v_balance,0) - public.mixed_wallet_held_total_v1(v_uid, v_country, v_channel);' || E'\n  ' ||
      'if coalesce(v_balance,0) < p_amount then');
    execute v_def;
  end if;
end
$do$;

-- 4. Estado para la app: ¿se puede usar la billetera en este viaje? -------------------------
create or replace function public.passenger_mixed_wallet_status_v1(p_fare numeric default null)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_channel text;
  v_zone uuid;
  v_country text;
  v_enabled boolean;
  v_available numeric := 0;
begin
  if v_uid is null then return jsonb_build_object('enabled', false); end if;
  v_channel := public.feature_switch_env_v1(v_uid);
  v_zone := public.feature_switch_zone_v1(v_uid);
  v_enabled := public.feature_switch_enabled_v1('mixed_wallet_payment_enabled', v_uid, v_zone, v_channel);
  if not v_enabled or v_zone is null then return jsonb_build_object('enabled', false); end if;
  select z.country_code into v_country from public.service_zones z where z.id = v_zone;
  if v_country is null then return jsonb_build_object('enabled', false); end if;
  v_available := greatest(public.extra_trip_available_balance_v1(v_uid, v_country, v_channel), 0);
  return jsonb_build_object(
    'enabled', true,
    'available', v_available,
    'apply', case when p_fare is null then v_available else least(v_available, greatest(p_fare, 0)) end
  );
end;
$$;
revoke all on function public.passenger_mixed_wallet_status_v1(numeric) from public, anon;
grant execute on function public.passenger_mixed_wallet_status_v1(numeric) to authenticated;

-- 5. Al pedir el viaje: el servidor valida y fija el monto -----------------------------------
create or replace function public.mixed_wallet_guard()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_country text;
  v_available numeric;
  v_amount numeric(12,2);
begin
  new.wallet_apply_amount := 0;
  if not coalesce(new.wallet_apply_requested, false) then return new; end if;
  new.wallet_apply_requested := false;

  if new.service_mode = 'parcel'
     or coalesce(new.extra_trip, false)
     or new.scheduled_for is not null
     or coalesce(new.payment_method, '') not in ('cash', 'driver_qr') then
    return new;
  end if;
  -- Cupón que cubre todo el viaje: el pasajero ya no debe nada, no hay qué pagar con billetera.
  if new.benefit_coupon_code is not null and new.benefit_original_fare is null then
    return new;
  end if;
  if not public.feature_switch_enabled_v1('mixed_wallet_payment_enabled', new.passenger_id, new.zone_id, new.channel) then
    return new;
  end if;

  select z.country_code into v_country from public.service_zones z where z.id = new.zone_id;
  if v_country is null then return new; end if;
  v_available := greatest(public.extra_trip_available_balance_v1(new.passenger_id, v_country, new.channel), 0);
  v_amount := round(least(v_available, greatest(coalesce(new.proposed_fare, 0), 0)), 2);
  if v_amount <= 0 then return new; end if;

  new.wallet_apply_requested := true;
  new.wallet_apply_amount := v_amount;
  return new;
end;
$$;
revoke all on function public.mixed_wallet_guard() from public, anon, authenticated;
drop trigger if exists zzzzzz_mixed_wallet_guard on public.ride_requests;
create trigger zzzzzz_mixed_wallet_guard before insert on public.ride_requests
  for each row execute function public.mixed_wallet_guard();

-- La reserva se crea después del insert (si el insert falla no queda nada reservado).
create or replace function public.mixed_wallet_hold_create()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if new.wallet_apply_amount > 0 then
    insert into public.mixed_payment_holds(ride_request_id, user_id, channel, amount)
    values (new.id, new.passenger_id, new.channel, new.wallet_apply_amount)
    on conflict (ride_request_id) do nothing;
  end if;
  return new;
end;
$$;
revoke all on function public.mixed_wallet_hold_create() from public, anon, authenticated;
drop trigger if exists mixed_wallet_hold_create on public.ride_requests;
create trigger mixed_wallet_hold_create after insert on public.ride_requests
  for each row execute function public.mixed_wallet_hold_create();

-- Pedido cancelado o expirado, o viaje cancelado: el dinero sigue en la billetera.
create or replace function public.mixed_wallet_hold_release_request()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if new.status in ('cancelled', 'expired') and old.status is distinct from new.status then
    update public.mixed_payment_holds
       set state = 'released', release_reason = new.status, released_at = now()
     where ride_request_id = new.id and state = 'held';
  end if;
  return new;
end;
$$;
revoke all on function public.mixed_wallet_hold_release_request() from public, anon, authenticated;
drop trigger if exists mixed_wallet_hold_release_request on public.ride_requests;
create trigger mixed_wallet_hold_release_request after update of status on public.ride_requests
  for each row execute function public.mixed_wallet_hold_release_request();

create or replace function public.mixed_wallet_hold_release_trip()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if new.status = 'cancelled' and old.status is distinct from 'cancelled' then
    update public.mixed_payment_holds
       set state = 'released', release_reason = 'trip_cancelled', released_at = now()
     where ride_request_id = new.ride_request_id and state = 'held';
  end if;
  return new;
end;
$$;
revoke all on function public.mixed_wallet_hold_release_trip() from public, anon, authenticated;
drop trigger if exists mixed_wallet_hold_release_trip on public.trips;
create trigger mixed_wallet_hold_release_trip after update of status on public.trips
  for each row execute function public.mixed_wallet_hold_release_trip();

-- 6. Antes de terminar: lo que ve el conductor ---------------------------------------------
-- Corre después de zzzz_trip_benefit_quote (que ya aplicó el cupón sobre passenger_due_amount).
create or replace function public.mixed_wallet_trip_quote()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_hold numeric;
  v_wallet numeric(12,2);
begin
  select h.amount into v_hold from public.mixed_payment_holds h
   where h.ride_request_id = new.ride_request_id and h.state = 'held';
  if not found then return new; end if;
  v_wallet := round(least(v_hold, greatest(coalesce(new.passenger_due_amount, 0), 0)), 2);
  new.wallet_paid_amount := v_wallet;
  new.passenger_due_amount := round(greatest(coalesce(new.passenger_due_amount, 0) - v_wallet, 0), 2);
  return new;
end;
$$;
revoke all on function public.mixed_wallet_trip_quote() from public, anon, authenticated;
drop trigger if exists zzzzz_trip_mixed_wallet_quote on public.trips;
create trigger zzzzz_trip_mixed_wallet_quote before insert or update of final_fare on public.trips
  for each row execute function public.mixed_wallet_trip_quote();

-- 7. Al cobrar el viaje: se mueve el dinero de la billetera ---------------------------------
-- Idempotente por viaje. Devuelve lo que realmente se pasó del pasajero al conductor.
create or replace function public.settle_mixed_wallet_part_v1(
  p_trip_id uuid, p_request_id uuid, p_due numeric,
  p_country text, p_channel text, p_currency text
) returns numeric
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_hold public.mixed_payment_holds%rowtype;
  v_trip public.trips%rowtype;
  v_balance numeric;
  v_wallet numeric(12,2);
begin
  select * into v_trip from public.trips where id = p_trip_id;
  if exists (select 1 from public.wallet_transactions
              where trip_id = p_trip_id and reference = 'wallet:mixed:passenger:' || p_trip_id::text) then
    return coalesce(v_trip.wallet_paid_amount, 0);
  end if;

  select * into v_hold from public.mixed_payment_holds where ride_request_id = p_request_id for update;
  if not found or v_hold.state <> 'held' then return 0; end if;

  v_wallet := round(least(v_hold.amount, greatest(coalesce(p_due, 0), 0)), 2);
  if v_wallet <= 0 then
    update public.mixed_payment_holds set state = 'released', release_reason = 'nothing_due', released_at = now()
     where ride_request_id = p_request_id;
    return 0;
  end if;

  insert into public.wallet_country_accounts(user_id, country_code, channel, currency, balance)
  values (v_hold.user_id, p_country, p_channel, upper(coalesce(p_currency, 'BOB')), 0)
  on conflict (user_id, country_code, channel) do nothing;
  select balance into v_balance from public.wallet_country_accounts
   where user_id = v_hold.user_id and country_code = p_country and channel = p_channel for update;
  v_wallet := round(least(v_wallet, greatest(coalesce(v_balance, 0), 0)), 2);
  if v_wallet <= 0 then
    update public.mixed_payment_holds set state = 'released', release_reason = 'insufficient_balance', released_at = now()
     where ride_request_id = p_request_id;
    return 0;
  end if;

  insert into public.wallet_transactions(user_id, amount, type, status, reference, trip_id, country_code, channel)
  values (v_hold.user_id, -v_wallet, 'payment', 'completed',
          'wallet:mixed:passenger:' || p_trip_id::text, p_trip_id, p_country, p_channel);
  insert into public.wallet_transactions(user_id, amount, type, status, reference, trip_id, country_code, channel)
  values (v_trip.driver_id, v_wallet, 'earning', 'completed',
          'wallet:mixed:driver:' || p_trip_id::text, p_trip_id, p_country, p_channel);
  if p_channel = 'production' then
    perform public.mirror_legacy_wallet_delta(v_hold.user_id, upper(coalesce(p_currency, 'BOB')), -v_wallet);
    perform public.mirror_legacy_wallet_delta(v_trip.driver_id, upper(coalesce(p_currency, 'BOB')), v_wallet);
  end if;

  update public.mixed_payment_holds
     set state = 'applied', applied_amount = v_wallet, released_at = now()
   where ride_request_id = p_request_id;
  return v_wallet;
end;
$$;
revoke all on function public.settle_mixed_wallet_part_v1(uuid, uuid, numeric, text, text, text) from public, anon, authenticated;

-- settle_trip_benefits_for_payment: el monto cobrado en mano / QR es lo que debe el pasajero
-- menos la parte pagada con billetera. El resto de la función queda igual.
do $do$
declare
  v_def text;
  v_old constant text :=
    'update public.payment_transactions set amount=v_due,commission_percent=0,commission_amount=0,' || E'\n' ||
    '    driver_net_amount=v_due where id=new.id;' || E'\n' ||
    '  update public.trips set passenger_due_amount=v_due,promotion_credit_amount=v_discount where id=v_trip.id;';
  v_new constant text :=
    'v_wallet:=public.settle_mixed_wallet_part_v1(v_trip.id,v_request.id,v_due,v_zone.country_code,v_request.channel,v_zone.currency_code);' || E'\n' ||
    '  update public.payment_transactions set amount=v_due,commission_percent=0,commission_amount=0,' || E'\n' ||
    '    driver_net_amount=v_due where id=new.id;' || E'\n' ||
    '  update public.trips set passenger_due_amount=greatest(v_due-v_wallet,0),promotion_credit_amount=v_discount,wallet_paid_amount=v_wallet where id=v_trip.id;';
begin
  select pg_get_functiondef('public.settle_trip_benefits_for_payment()'::regprocedure) into v_def;
  if position('settle_mixed_wallet_part_v1' in v_def) > 0 then return; end if;
  if position(v_old in v_def) = 0 then
    raise exception 'settle_trip_benefits_for_payment cambió: revisar el reemplazo';
  end if;
  v_def := replace(v_def, v_old, v_new);
  v_def := replace(v_def, 'v_due numeric(12,2);', 'v_due numeric(12,2); v_wallet numeric(12,2):=0;');
  execute v_def;
end
$do$;

commit;
