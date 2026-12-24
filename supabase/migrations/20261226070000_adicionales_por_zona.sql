-- Adicionales por zona y hora (propietario, 2026-12-24).
-- Express paga al conductor un extra por cada servicio a PRECIO FIJO (nunca «offer») recogido dentro
-- de una zona y en un horario. El pasajero paga lo mismo. Se reserva al asignar el viaje y se acredita
-- en la billetera del conductor al completarlo (no retirable). Tope de gasto por día y máximo de
-- servicios por conductor y día. Todo aislado por entorno (channel) y zona.
-- Interruptor por alcance driver_zone_extras_enabled: Prueba encendido, Producción apagado.
-- Las tablas solo se leen y escriben por RPC.

create table if not exists public.driver_zone_extra_settings (
  channel text not null check (channel in ('preview','production')),
  zone_id uuid not null references public.service_zones(id) on delete cascade,
  grid_lat double precision not null,
  grid_lng double precision not null,
  daily_cap numeric(12,2) not null check (daily_cap >= 0),
  driver_daily_max integer not null check (driver_daily_max >= 0),
  days smallint[] not null default '{1,2,3,4,5,6,7}',
  pays_rides boolean not null default true,
  pays_parcels boolean not null default false,
  version integer not null default 1,
  updated_by uuid,
  updated_at timestamptz not null default now(),
  primary key (channel, zone_id)
);

create table if not exists public.driver_zone_extra_slots (
  id uuid primary key default gen_random_uuid(),
  channel text not null,
  zone_id uuid not null,
  start_minute integer not null check (start_minute >= 0),
  end_minute integer not null check (end_minute <= 1440),
  check (start_minute < end_minute),
  foreign key (channel, zone_id)
    references public.driver_zone_extra_settings(channel, zone_id) on delete cascade
);
create index if not exists driver_zone_extra_slots_zona_idx
  on public.driver_zone_extra_slots(channel, zone_id, start_minute);

create table if not exists public.driver_zone_extra_areas (
  id uuid primary key default gen_random_uuid(),
  slot_id uuid not null references public.driver_zone_extra_slots(id) on delete cascade,
  name text not null,
  amount numeric(12,2) not null check (amount > 0),
  cells text[] not null
);
create index if not exists driver_zone_extra_areas_slot_idx
  on public.driver_zone_extra_areas(slot_id);

-- Copia nombre y monto: el guardado del panel reemplaza las áreas. Sin llaves foráneas a
-- propósito, para no impedir nunca borrar viajes, cuentas ni zonas.
create table if not exists public.driver_zone_extra_awards (
  id uuid primary key default gen_random_uuid(),
  ride_request_id uuid not null unique,
  trip_id uuid not null,
  driver_id uuid not null,
  channel text not null check (channel in ('preview','production')),
  zone_id uuid not null,
  currency text not null,
  amount numeric(12,2) not null check (amount > 0),
  zone_name text not null,
  status text not null default 'reserved' check (status in ('reserved','paid','cancelled','error')),
  award_day date not null,
  created_at timestamptz not null default now(),
  paid_at timestamptz,
  wallet_transaction_id uuid,
  error_detail text
);
create index if not exists driver_zone_extra_awards_dia_idx
  on public.driver_zone_extra_awards(channel, zone_id, award_day);
create index if not exists driver_zone_extra_awards_viaje_idx
  on public.driver_zone_extra_awards(trip_id);
create index if not exists driver_zone_extra_awards_conductor_idx
  on public.driver_zone_extra_awards(driver_id, channel, paid_at);

alter table public.driver_zone_extra_settings enable row level security;
alter table public.driver_zone_extra_slots enable row level security;
alter table public.driver_zone_extra_areas enable row level security;
alter table public.driver_zone_extra_awards enable row level security;
revoke all on public.driver_zone_extra_settings, public.driver_zone_extra_slots,
  public.driver_zone_extra_areas, public.driver_zone_extra_awards
  from public, anon, authenticated;

-- Interruptor por alcance.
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
    'passenger_identity_verification_enabled','rain_surcharge_enabled',
    'rain_simulation_iquique_enabled','didit_id_reader_enabled','zego_calls_enabled',
    'call_normal_enabled','call_whatsapp_enabled','mixed_wallet_payment_enabled',
    'gift_coupons_bulk_enabled','wallet_balance_check_enabled','wallet_fixed_price_enabled',
    'scheduled_fixed_price_enabled','driver_withdrawals_enabled',
    'driver_tutorials_required_enabled',
    'marketplace_merchant_payments_enabled',
    'marketplace_courier_live_map_enabled',
    'marketplace_fixed_dispatch_enabled',
    'marketplace_pickup_release_enabled',
    'passenger_service_bar_enabled',
    'marketplace_veripagos_real_test_enabled',
    'socure_docv_enabled',
    'service_arrival_radius_enabled',
    'driver_zone_extras_enabled'
  ]::text[];
$function$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('driver_zone_extras_enabled','preview',true),
       ('driver_zone_extras_enabled','production',false)
on conflict do nothing;

-- Rejilla hexagonal (igual que en la app y el panel): punta arriba, R=150 m, clave "q,r".
create or replace function public.driver_zone_extra_cell_v1(
  p_lat double precision, p_lng double precision,
  p_lat0 double precision, p_lng0 double precision)
returns text
language plpgsql
immutable
set search_path to 'public'
as $function$
declare
  r_m constant double precision := 150;
  mx double precision; my double precision;
  x double precision; y double precision; z double precision;
  rx double precision; ry double precision; rz double precision;
  dx double precision; dy double precision; dz double precision;
begin
  if p_lat is null or p_lng is null or p_lat0 is null or p_lng0 is null then return null; end if;
  mx := (p_lng - p_lng0) * cos(radians(p_lat0)) * 111320;
  my := (p_lat - p_lat0) * 110540;
  x := (sqrt(3::double precision) / 3 * mx - my / 3) / r_m;
  z := (2::double precision / 3 * my) / r_m;
  y := -x - z;
  rx := floor(x + 0.5); ry := floor(y + 0.5); rz := floor(z + 0.5);
  dx := abs(rx - x); dy := abs(ry - y); dz := abs(rz - z);
  if dx > dy and dx > dz then
    rx := -ry - rz;
  elsif dy > dz then
    ry := -rx - rz;
  else
    rz := -rx - ry;
  end if;
  return rx::integer::text || ',' || rz::integer::text;
end;
$function$;
revoke all on function public.driver_zone_extra_cell_v1(double precision,double precision,double precision,double precision)
  from public, anon, authenticated;

-- Cuánto paga una solicitud a un conductor. La hora que manda es la programada o la de creación,
-- en la hora de la ciudad. Sin fila = no paga. p_check_caps aplica tope del día y máximo del conductor.
create or replace function public.driver_zone_extra_quote_v1(
  p_request_id uuid, p_driver uuid, p_check_caps boolean default true)
returns table(amount numeric, zone_name text, zone_id uuid, channel text, currency text, award_day date)
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
#variable_conflict use_column
declare
  q public.ride_requests%rowtype;
  s public.driver_zone_extra_settings%rowtype;
  v_tz text; v_currency text; v_local timestamp; v_minute integer; v_cell text;
  v_amount numeric; v_name text; v_day date; v_spent numeric; v_count integer;
begin
  select * into q from public.ride_requests r where r.id = p_request_id;
  if not found or p_driver is null or q.zone_id is null
     or q.pricing_mode is distinct from 'fixed'
     or q.pickup_latitude is null or q.pickup_longitude is null
     or coalesce(q.pickup_address,'') like '[LOADTEST:%' then
    return;
  end if;
  select * into s from public.driver_zone_extra_settings e
   where e.channel = q.channel and e.zone_id = q.zone_id;
  if not found then return; end if;
  if (case when q.service_mode = 'parcel' then not s.pays_parcels else not s.pays_rides end) then
    return;
  end if;
  if not public.feature_switch_enabled_v1('driver_zone_extras_enabled', p_driver, q.zone_id, q.channel) then
    return;
  end if;
  select coalesce(z.timezone,'America/La_Paz'), upper(z.currency_code) into v_tz, v_currency
    from public.service_zones z where z.id = q.zone_id;
  if v_currency is null then return; end if;
  v_local := coalesce(q.scheduled_for, q.created_at) at time zone v_tz;
  if not (extract(isodow from v_local)::smallint = any(s.days)) then return; end if;
  v_minute := extract(hour from v_local)::integer * 60 + extract(minute from v_local)::integer;
  v_cell := public.driver_zone_extra_cell_v1(
    q.pickup_latitude::double precision, q.pickup_longitude::double precision, s.grid_lat, s.grid_lng);
  select a.amount, a.name into v_amount, v_name
    from public.driver_zone_extra_slots t
    join public.driver_zone_extra_areas a on a.slot_id = t.id
   where t.channel = q.channel and t.zone_id = q.zone_id
     and v_minute >= t.start_minute and v_minute < t.end_minute
     and v_cell = any(a.cells)
   limit 1;
  if v_amount is null then return; end if;
  v_day := (now() at time zone v_tz)::date;
  if p_check_caps then
    select coalesce(sum(w.amount),0), count(*) filter (where w.driver_id = p_driver)
      into v_spent, v_count
      from public.driver_zone_extra_awards w
     where w.channel = q.channel and w.zone_id = q.zone_id and w.award_day = v_day
       and w.status in ('reserved','paid','error');
    if v_spent + v_amount > s.daily_cap or v_count >= s.driver_daily_max then return; end if;
  end if;
  return query select v_amount, v_name, q.zone_id, q.channel, v_currency, v_day;
end;
$function$;
revoke all on function public.driver_zone_extra_quote_v1(uuid,uuid,boolean) from public, anon, authenticated;

-- Reserva, traspaso, cancelación y pago. Nada de esto puede impedir guardar el viaje.
create or replace function public.driver_zone_extra_on_trip_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  w public.driver_zone_extra_awards%rowtype;
  s public.driver_zone_extra_settings%rowtype;
  q record;
  v_driver_changed boolean := false;
  v_country text;
  v_ledger uuid;
  v_count integer;
begin
  if tg_op = 'UPDATE' then
    v_driver_changed := new.driver_id is distinct from old.driver_id
      and old.status is distinct from 'completed';
  end if;

  -- Cancelar libera la reserva; lo pagado no se quita.
  if new.status = 'cancelled' then
    begin
      update public.driver_zone_extra_awards a set status = 'cancelled'
       where a.trip_id = new.id and a.status in ('reserved','error');
    exception when others then
      raise warning 'Adicional de zona (cancelar) %: %', new.id, sqlerrm;
    end;
    return null;
  end if;

  -- Cambio de conductor en un viaje sin terminar.
  if v_driver_changed then
    begin
      select * into w from public.driver_zone_extra_awards a
       where a.trip_id = new.id and a.status = 'reserved';
      if found then
        perform pg_advisory_xact_lock(hashtextextended('zone_extra:'||w.zone_id::text||':'||w.channel, 0));
        select * into s from public.driver_zone_extra_settings e
         where e.channel = w.channel and e.zone_id = w.zone_id;
        select count(*) into v_count from public.driver_zone_extra_awards a
         where a.channel = w.channel and a.zone_id = w.zone_id and a.award_day = w.award_day
           and a.driver_id = new.driver_id and a.id <> w.id
           and a.status in ('reserved','paid','error');
        if new.driver_id is not null and v_count < coalesce(s.driver_daily_max, 0) then
          update public.driver_zone_extra_awards a set driver_id = new.driver_id where a.id = w.id;
        else
          update public.driver_zone_extra_awards a set status = 'cancelled' where a.id = w.id;
        end if;
      end if;
    exception when others then
      raise warning 'Adicional de zona (cambio de conductor) %: %', new.id, sqlerrm;
    end;
  end if;

  -- Reserva: viaje nuevo, reactivado o con otro conductor.
  if tg_op = 'INSERT' or v_driver_changed or (tg_op = 'UPDATE' and old.status = 'cancelled') then
    begin
      select * into q from public.driver_zone_extra_quote_v1(new.ride_request_id, new.driver_id, false);
      if found then
        perform pg_advisory_xact_lock(hashtextextended('zone_extra:'||q.zone_id::text||':'||q.channel, 0));
        select * into q from public.driver_zone_extra_quote_v1(new.ride_request_id, new.driver_id, true);
        if found then
          insert into public.driver_zone_extra_awards(
            ride_request_id, trip_id, driver_id, channel, zone_id, currency, amount, zone_name, award_day)
          values (new.ride_request_id, new.id, new.driver_id, q.channel, q.zone_id, q.currency,
            q.amount, q.zone_name, q.award_day)
          on conflict (ride_request_id) do update set
            trip_id = excluded.trip_id, driver_id = excluded.driver_id, channel = excluded.channel,
            zone_id = excluded.zone_id, currency = excluded.currency, amount = excluded.amount,
            zone_name = excluded.zone_name, award_day = excluded.award_day,
            status = 'reserved', created_at = now(), error_detail = null
          where public.driver_zone_extra_awards.status = 'cancelled';
        end if;
      end if;
    exception when others then
      raise warning 'Adicional de zona (reserva) %: %', new.id, sqlerrm;
    end;
  end if;

  -- Pago al completar, una sola vez.
  if new.status = 'completed' and (tg_op = 'INSERT' or old.status is distinct from 'completed') then
    begin
      begin
        update public.driver_zone_extra_awards a set status = 'paid', paid_at = now()
         where a.trip_id = new.id and a.status = 'reserved'
         returning a.* into w;
        if found then
          select z.country_code into v_country from public.service_zones z where z.id = w.zone_id;
          if v_country is null then raise exception 'La zona no tiene país'; end if;
          -- El disparador de wallet_transactions ya suma el saldo del país.
          insert into public.wallet_transactions(
            user_id, amount, type, status, reference, trip_id, country_code, channel)
          values (w.driver_id, w.amount, 'adjustment', 'completed', 'zone_extra:'||w.zone_name,
            new.id, v_country, w.channel)
          returning id into v_ledger;
          update public.driver_zone_extra_awards a set wallet_transaction_id = v_ledger where a.id = w.id;
          if w.channel = 'production' then
            perform public.mirror_legacy_wallet_delta(w.driver_id, w.currency, w.amount);
          end if;
        end if;
      exception when others then
        -- El bloque anterior ya se deshizo: no quedó dinero a medias.
        update public.driver_zone_extra_awards a set status = 'error', error_detail = sqlerrm
         where a.trip_id = new.id and a.status = 'reserved';
        raise warning 'Adicional de zona (pago) %: %', new.id, sqlerrm;
      end;
    exception when others then
      raise warning 'Adicional de zona (registro del error) %: %', new.id, sqlerrm;
    end;
  end if;
  return null;
end;
$function$;
revoke all on function public.driver_zone_extra_on_trip_v1() from public, anon, authenticated;

drop trigger if exists zzzz_driver_zone_extra on public.trips;
create trigger zzzz_driver_zone_extra
  after insert or update of driver_id, status on public.trips
  for each row execute function public.driver_zone_extra_on_trip_v1();

-- Horarios con sus zonas, en la forma del contrato.
create or replace function public.driver_zone_extra_slots_json_v1(p_zone_id uuid, p_channel text)
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $function$
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', t.id, 'start', t.start_minute, 'end', t.end_minute,
      'zones', (select coalesce(jsonb_agg(jsonb_build_object(
                  'id', a.id, 'name', a.name, 'amount', a.amount, 'cells', to_jsonb(a.cells))
                  order by a.name, a.id), '[]'::jsonb)
                from public.driver_zone_extra_areas a where a.slot_id = t.id))
      order by t.start_minute), '[]'::jsonb)
  from public.driver_zone_extra_slots t
  where t.zone_id = p_zone_id and t.channel = p_channel;
$function$;
revoke all on function public.driver_zone_extra_slots_json_v1(uuid,text) from public, anon, authenticated;

-- Sesión activa y entorno de la cuenta.
create or replace function public.driver_zone_extra_channel_v1(p_channel text)
returns text
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_channel text := public.normalize_runtime_channel(p_channel);
  v_bound text;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'Autenticación requerida';
  end if;
  select b.environment into v_bound
    from public.account_runtime_bindings b where b.user_id = v_uid;
  if v_channel <> coalesce(v_bound,'production') then
    raise exception 'Entorno no autorizado';
  end if;
  return v_channel;
end;
$function$;
revoke all on function public.driver_zone_extra_channel_v1(text) from public, anon, authenticated;

create or replace function public.my_driver_zone_extras_v1(p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_channel text := public.driver_zone_extra_channel_v1(p_channel);
  v_zone uuid; v_tz text; v_currency text; v_local timestamp; v_minute integer;
  s public.driver_zone_extra_settings%rowtype;
  v_today boolean; v_current uuid; v_spent numeric; v_count integer; v_min numeric;
begin
  select dp.zone_id into v_zone
    from public.driver_profiles dp
    join public.service_zones z on z.id = dp.zone_id and z.active
   where dp.id = v_uid;
  if v_zone is null
     or not public.feature_switch_enabled_v1('driver_zone_extras_enabled', v_uid, v_zone, v_channel) then
    return jsonb_build_object('enabled', false);
  end if;
  select * into s from public.driver_zone_extra_settings e
   where e.channel = v_channel and e.zone_id = v_zone;
  -- Sin horarios cargados no hay nada que mostrar.
  if not found or not exists (select 1 from public.driver_zone_extra_slots t
                              where t.channel = v_channel and t.zone_id = v_zone) then
    return jsonb_build_object('enabled', false);
  end if;
  select coalesce(z.timezone,'America/La_Paz'), upper(z.currency_code) into v_tz, v_currency
    from public.service_zones z where z.id = v_zone;
  v_local := now() at time zone v_tz;
  v_minute := extract(hour from v_local)::integer * 60 + extract(minute from v_local)::integer;
  v_today := extract(isodow from v_local)::smallint = any(s.days);
  if v_today then
    select t.id into v_current from public.driver_zone_extra_slots t
     where t.channel = v_channel and t.zone_id = v_zone
       and v_minute >= t.start_minute and v_minute < t.end_minute
     limit 1;
  end if;
  select coalesce(sum(w.amount),0), count(*) filter (where w.driver_id = v_uid)
    into v_spent, v_count
    from public.driver_zone_extra_awards w
   where w.channel = v_channel and w.zone_id = v_zone and w.award_day = v_local::date
     and w.status in ('reserved','paid','error');
  -- Tope alcanzado: ya no entra ni el adicional más barato.
  select min(a.amount) into v_min
    from public.driver_zone_extra_slots t
    join public.driver_zone_extra_areas a on a.slot_id = t.id
   where t.channel = v_channel and t.zone_id = v_zone;
  return jsonb_build_object(
    'enabled', true,
    'currency', v_currency,
    'grid', jsonb_build_object('lat', s.grid_lat, 'lng', s.grid_lng, 'radius', 150),
    'current_slot', v_current,
    'capped', v_spent + coalesce(v_min,0) > s.daily_cap,
    'driver_done', v_count >= s.driver_daily_max,
    'pays_rides', s.pays_rides,
    'pays_parcels', s.pays_parcels,
    'slots', case when v_today then public.driver_zone_extra_slots_json_v1(v_zone, v_channel)
                  else '[]'::jsonb end);
end;
$function$;

create or replace function public.my_driver_zone_extras_for_requests_v1(p_channel text, p_ids uuid[])
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_channel text := public.driver_zone_extra_channel_v1(p_channel);
begin
  if coalesce(cardinality(p_ids),0) > 50 then
    raise exception 'Máximo 50 solicitudes';
  end if;
  if not exists (select 1 from public.driver_profiles dp where dp.id = v_uid) then
    return '{}'::jsonb;
  end if;
  return coalesce((
    select jsonb_object_agg(i.id::text, q.amount)
      from (select distinct u as id from unnest(p_ids) u) i
     cross join lateral public.driver_zone_extra_quote_v1(i.id, v_uid, true) q
     where q.channel = v_channel
  ), '{}'::jsonb);
end;
$function$;

create or replace function public.my_driver_zone_extra_trip_v1(p_trip_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'Autenticación requerida';
  end if;
  return (
    select jsonb_build_object('amount', w.amount, 'status', w.status,
             'zone_name', w.zone_name, 'currency', w.currency)
      from public.driver_zone_extra_awards w
     where w.trip_id = p_trip_id and w.driver_id = v_uid
       and w.channel = coalesce((select b.environment from public.account_runtime_bindings b
                                  where b.user_id = v_uid), 'production')
     order by w.created_at desc
     limit 1);
end;
$function$;

create or replace function public.my_driver_zone_extras_earned_v1(
  p_channel text, p_start timestamptz, p_end timestamptz)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_channel text := public.driver_zone_extra_channel_v1(p_channel);
  v_currency text; v_total numeric; v_count integer;
begin
  -- Se suma una sola moneda: la de la ciudad actual del conductor.
  select upper(z.currency_code) into v_currency
    from public.driver_profiles dp join public.service_zones z on z.id = dp.zone_id
   where dp.id = v_uid;
  if v_currency is null then
    select w.currency into v_currency from public.driver_zone_extra_awards w
     where w.driver_id = v_uid and w.channel = v_channel
     order by w.created_at desc limit 1;
  end if;
  select coalesce(sum(w.amount),0), count(*) into v_total, v_count
    from public.driver_zone_extra_awards w
   where w.driver_id = v_uid and w.channel = v_channel and w.status = 'paid'
     and w.currency = v_currency and w.paid_at >= p_start and w.paid_at < p_end;
  return jsonb_build_object('total', v_total, 'count', v_count, 'currency', v_currency);
end;
$function$;

revoke all on function public.my_driver_zone_extras_v1(text) from public, anon;
revoke all on function public.my_driver_zone_extras_for_requests_v1(text,uuid[]) from public, anon;
revoke all on function public.my_driver_zone_extra_trip_v1(uuid) from public, anon;
revoke all on function public.my_driver_zone_extras_earned_v1(text,timestamptz,timestamptz) from public, anon;
grant execute on function public.my_driver_zone_extras_v1(text) to authenticated;
grant execute on function public.my_driver_zone_extras_for_requests_v1(text,uuid[]) to authenticated;
grant execute on function public.my_driver_zone_extra_trip_v1(uuid) to authenticated;
grant execute on function public.my_driver_zone_extras_earned_v1(text,timestamptz,timestamptz) to authenticated;

-- Panel (solo super_admin).
create or replace function public.admin_zone_extras_get_v1(p_zone_id uuid, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_channel text; v_currency text; v_tz text; v_lat double precision; v_lng double precision;
  s public.driver_zone_extra_settings%rowtype;
  v_configured boolean; v_day date; v_today jsonb;
begin
  if auth.uid() is null or not public.is_admin()
     or coalesce(public.admin_access_context()->>'role','') <> 'super_admin' then
    raise exception 'Solo el administrador central puede ver los adicionales';
  end if;
  v_channel := public.admin_assert_environment(p_channel);
  p_zone_id := public.admin_scope_zone(p_zone_id);
  select upper(z.currency_code), coalesce(z.timezone,'America/La_Paz'), z.center_latitude, z.center_longitude
    into v_currency, v_tz, v_lat, v_lng
    from public.service_zones z where z.id = p_zone_id;
  if not found then raise exception 'Zona no encontrada'; end if;
  select * into s from public.driver_zone_extra_settings e
   where e.channel = v_channel and e.zone_id = p_zone_id;
  v_configured := found;
  v_day := (now() at time zone v_tz)::date;
  select jsonb_build_object('paid', coalesce(sum(w.amount),0), 'count', count(*),
           'drivers', count(distinct w.driver_id))
    into v_today
    from public.driver_zone_extra_awards w
   where w.channel = v_channel and w.zone_id = p_zone_id and w.status = 'paid'
     and w.paid_at >= v_day::timestamp at time zone v_tz
     and w.paid_at < (v_day + 1)::timestamp at time zone v_tz;
  return jsonb_build_object(
    'enabled', public.feature_switch_enabled_v1('driver_zone_extras_enabled', auth.uid(), p_zone_id, v_channel),
    'currency', v_currency,
    'timezone', v_tz,
    'configured', v_configured,
    'version', case when v_configured then s.version else 0 end,
    'grid', jsonb_build_object(
      'lat', case when v_configured then s.grid_lat else v_lat end,
      'lng', case when v_configured then s.grid_lng else v_lng end,
      'radius', 150),
    'settings', jsonb_build_object(
      'daily_cap', case when v_configured then s.daily_cap when v_currency = 'CLP' then 6000 else 60 end,
      'driver_daily_max', case when v_configured then s.driver_daily_max else 10 end,
      'days', case when v_configured then to_jsonb(s.days) else '[1,2,3,4,5,6,7]'::jsonb end,
      'pays_rides', case when v_configured then s.pays_rides else true end,
      'pays_parcels', case when v_configured then s.pays_parcels else false end),
    'slots', public.driver_zone_extra_slots_json_v1(p_zone_id, v_channel),
    'today', v_today);
end;
$function$;

create or replace function public.admin_zone_extras_save_v1(p_zone_id uuid, p_channel text, p_config jsonb)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_channel text; v_currency text; v_max numeric;
  s public.driver_zone_extra_settings%rowtype;
  v_exists boolean; v_version integer;
  v_set jsonb; v_slots jsonb; v_slot jsonb; v_area jsonb; v_cell jsonb;
  v_lat double precision; v_lng double precision;
  v_cap numeric; v_driver_max numeric; v_days smallint[]; v_rides boolean; v_parcels boolean;
  v_start numeric; v_end numeric; v_amount numeric; v_name text;
  v_cells text[]; v_seen text[]; v_slot_id uuid;
begin
  if auth.uid() is null or not public.is_admin()
     or coalesce(public.admin_access_context()->>'role','') <> 'super_admin' then
    raise exception 'Solo el administrador central puede cambiar los adicionales';
  end if;
  v_channel := public.admin_assert_environment(p_channel);
  p_zone_id := public.admin_scope_zone(p_zone_id);
  select upper(z.currency_code) into v_currency from public.service_zones z where z.id = p_zone_id;
  if not found then raise exception 'Zona no encontrada'; end if;
  v_max := case when v_currency = 'BOB' then 20 else 2000 end;

  -- El mismo candado que las reservas: un solo cambio a la vez.
  perform pg_advisory_xact_lock(hashtextextended('zone_extra:'||p_zone_id::text||':'||v_channel, 0));
  select * into s from public.driver_zone_extra_settings e
   where e.channel = v_channel and e.zone_id = p_zone_id;
  v_exists := found;
  v_version := case when v_exists then s.version else 0 end;
  if jsonb_typeof(p_config->'version') is distinct from 'number'
     or (p_config->>'version')::numeric <> v_version then
    raise exception 'Alguien más cambió los adicionales. Vuelve a cargar.';
  end if;

  v_set := p_config->'settings';
  v_slots := p_config->'slots';
  if jsonb_typeof(v_set) is distinct from 'object' or jsonb_typeof(v_slots) is distinct from 'array'
     or jsonb_typeof(p_config->'grid'->'lat') is distinct from 'number'
     or jsonb_typeof(p_config->'grid'->'lng') is distinct from 'number'
     or jsonb_typeof(v_set->'daily_cap') is distinct from 'number'
     or jsonb_typeof(v_set->'driver_daily_max') is distinct from 'number'
     or jsonb_typeof(v_set->'days') is distinct from 'array'
     or jsonb_typeof(v_set->'pays_rides') is distinct from 'boolean'
     or jsonb_typeof(v_set->'pays_parcels') is distinct from 'boolean' then
    raise exception 'Faltan datos de los adicionales';
  end if;

  v_lat := (p_config->'grid'->>'lat')::double precision;
  v_lng := (p_config->'grid'->>'lng')::double precision;
  if abs(v_lat) > 85 or abs(v_lng) > 180 then raise exception 'La rejilla tiene un punto inválido'; end if;
  if v_exists and (abs(v_lat - s.grid_lat) > 1e-7 or abs(v_lng - s.grid_lng) > 1e-7) then
    raise exception 'La rejilla de esta zona no se puede cambiar. Vuelve a cargar.';
  end if;
  if v_exists then v_lat := s.grid_lat; v_lng := s.grid_lng; end if;

  v_cap := (v_set->>'daily_cap')::numeric;
  v_driver_max := (v_set->>'driver_daily_max')::numeric;
  if v_cap < 0 or v_cap > 9999999999 then raise exception 'El tope del día no puede ser negativo'; end if;
  if v_driver_max < 0 or v_driver_max > 100000 or v_driver_max <> trunc(v_driver_max) then
    raise exception 'El máximo por conductor no es válido';
  end if;
  if exists (select 1 from jsonb_array_elements(v_set->'days') d
              where d::text not in ('1','2','3','4','5','6','7')) then
    raise exception 'Día de la semana inválido';
  end if;
  select coalesce(array_agg(distinct d::text::smallint order by d::text::smallint), '{}') into v_days
    from jsonb_array_elements(v_set->'days') d;
  v_rides := (v_set->>'pays_rides')::boolean;
  v_parcels := (v_set->>'pays_parcels')::boolean;

  if jsonb_array_length(v_slots) > 12 then raise exception 'Máximo 12 horarios'; end if;
  for v_slot in select * from jsonb_array_elements(v_slots) loop
    if jsonb_typeof(v_slot->'start') is distinct from 'number'
       or jsonb_typeof(v_slot->'end') is distinct from 'number'
       or jsonb_typeof(v_slot->'zones') is distinct from 'array' then
      raise exception 'Hay un horario incompleto';
    end if;
    v_start := (v_slot->>'start')::numeric; v_end := (v_slot->>'end')::numeric;
    if v_start < 0 or v_end > 1440 or v_start >= v_end
       or v_start <> trunc(v_start) or v_end <> trunc(v_end) then
      raise exception 'Hay un horario inválido: el inicio debe ser antes del final';
    end if;
  end loop;
  if exists (
    select 1
      from jsonb_array_elements(v_slots) with ordinality a(v, n)
      join jsonb_array_elements(v_slots) with ordinality b(v, n) on a.n < b.n
     where (a.v->>'start')::numeric < (b.v->>'end')::numeric
       and (b.v->>'start')::numeric < (a.v->>'end')::numeric) then
    raise exception 'Hay horarios que se pisan';
  end if;

  if v_exists then
    update public.driver_zone_extra_settings e set
      daily_cap = v_cap, driver_daily_max = v_driver_max::integer, days = v_days,
      pays_rides = v_rides, pays_parcels = v_parcels, version = e.version + 1,
      updated_by = auth.uid(), updated_at = now()
     where e.channel = v_channel and e.zone_id = p_zone_id;
    delete from public.driver_zone_extra_slots t where t.channel = v_channel and t.zone_id = p_zone_id;
  else
    insert into public.driver_zone_extra_settings(
      channel, zone_id, grid_lat, grid_lng, daily_cap, driver_daily_max, days,
      pays_rides, pays_parcels, version, updated_by)
    values (v_channel, p_zone_id, v_lat, v_lng, v_cap, v_driver_max::integer, v_days,
      v_rides, v_parcels, 1, auth.uid());
  end if;

  for v_slot in select * from jsonb_array_elements(v_slots) loop
    if jsonb_array_length(v_slot->'zones') > 20 then raise exception 'Máximo 20 zonas por horario'; end if;
    insert into public.driver_zone_extra_slots(channel, zone_id, start_minute, end_minute)
    values (v_channel, p_zone_id, (v_slot->>'start')::numeric::integer, (v_slot->>'end')::numeric::integer)
    returning id into v_slot_id;
    v_seen := '{}';
    for v_area in select * from jsonb_array_elements(v_slot->'zones') loop
      v_name := trim(coalesce(v_area->>'name',''));
      if v_name = '' or char_length(v_name) > 60 then
        raise exception 'Cada zona necesita un nombre de hasta 60 letras';
      end if;
      if jsonb_typeof(v_area->'amount') is distinct from 'number' then
        raise exception 'La zona «%» no tiene monto', v_name;
      end if;
      v_amount := round((v_area->>'amount')::numeric, 2);
      if v_amount <= 0 or v_amount > v_max then
        raise exception 'El monto de «%» debe ser mayor que 0 y como máximo %', v_name, v_max;
      end if;
      if jsonb_typeof(v_area->'cells') is distinct from 'array'
         or jsonb_array_length(v_area->'cells') = 0 then
        raise exception 'La zona «%» no tiene cuadritos', v_name;
      end if;
      if jsonb_array_length(v_area->'cells') > 2000 then
        raise exception 'La zona «%» tiene más de 2000 cuadritos', v_name;
      end if;
      for v_cell in select * from jsonb_array_elements(v_area->'cells') loop
        if jsonb_typeof(v_cell) <> 'string'
           or (v_cell #>> '{}') !~ '^(0|-?[1-9][0-9]{0,4}),(0|-?[1-9][0-9]{0,4})$' then
          raise exception 'La zona «%» tiene un cuadrito mal escrito', v_name;
        end if;
      end loop;
      select array_agg(distinct c) into v_cells from jsonb_array_elements_text(v_area->'cells') c;
      if v_seen && v_cells then
        raise exception 'Hay un cuadrito repetido en dos zonas del mismo horario';
      end if;
      v_seen := v_seen || v_cells;
      insert into public.driver_zone_extra_areas(slot_id, name, amount, cells)
      values (v_slot_id, v_name, v_amount, v_cells);
    end loop;
  end loop;

  perform public.admin_log_action('zone_extras_save', 'service_zone', p_zone_id::text,
    jsonb_build_object('channel', v_channel, 'version', v_version + 1, 'settings', v_set,
      'slots', jsonb_array_length(v_slots)));
  return public.admin_zone_extras_get_v1(p_zone_id, v_channel);
end;
$function$;

revoke all on function public.admin_zone_extras_get_v1(uuid,text) from public, anon;
revoke all on function public.admin_zone_extras_save_v1(uuid,text,jsonb) from public, anon;
grant execute on function public.admin_zone_extras_get_v1(uuid,text) to authenticated;
grant execute on function public.admin_zone_extras_save_v1(uuid,text,jsonb) to authenticated;

-- Los adicionales nunca se retiran. Lo que queda sin gastar de ellos se resta del saldo retirable:
-- cada gasto consume primero los adicionales; un retiro pagado no los consume.
-- Sin adicionales el resultado es el mismo de antes.
create or replace function public.driver_zone_extra_unspent_v1(p_user uuid, p_country text, p_channel text)
returns numeric
language sql
stable
security definer
set search_path to 'public'
as $function$
  with mov as (
    select t.created_at, t.id,
           case when t.reference like 'zone_extra:%' then t.amount else least(t.amount, 0) end as d
      from public.wallet_transactions t
     where t.user_id = p_user and t.country_code = p_country and t.channel = p_channel
       and t.status = 'completed'
       and not exists (select 1 from public.wallet_withdrawal_requests q
                        where q.wallet_transaction_id = t.id)
  ), acum as (
    select created_at, id, sum(d) over (order by created_at, id) as s from mov
  )
  select coalesce((select a.s from acum a order by a.created_at desc, a.id desc limit 1), 0)
       - least(0, coalesce((select min(a.s) from acum a), 0));
$function$;
revoke all on function public.driver_zone_extra_unspent_v1(uuid,text,text) from public, anon, authenticated;

create or replace function public.driver_withdrawable_v1(p_user uuid, p_country text, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_balance numeric; v_held numeric; v_pending numeric; v_earned numeric; v_withdrawn numeric;
  v_retirable numeric; v_non numeric; v_extras numeric;
begin
  select coalesce(w.balance, 0) into v_balance from public.wallet_country_accounts w
   where w.user_id = p_user and w.country_code = p_country and w.channel = p_channel;
  v_balance := coalesce(v_balance, 0);
  v_held := public.mixed_wallet_held_total_v1(p_user, p_country, p_channel);
  select coalesce(sum(q.amount), 0) into v_pending from public.wallet_withdrawal_requests q
   where q.user_id = p_user and q.country_code = p_country and q.channel = p_channel and q.status = 'pending';
  select coalesce(sum(q.amount), 0) into v_withdrawn from public.wallet_withdrawal_requests q
   where q.user_id = p_user and q.country_code = p_country and q.channel = p_channel and q.status in ('pending','paid');
  select coalesce(sum(t.amount), 0) into v_earned from public.wallet_transactions t
   where t.user_id = p_user and t.country_code = p_country and t.channel = p_channel
     and t.status = 'completed' and t.reference like 'benefit:coupon:%';
  -- Lo retenido para un pago mixto también se cubre primero con adicionales.
  v_extras := greatest(0, public.driver_zone_extra_unspent_v1(p_user, p_country, p_channel) - v_held);
  v_retirable := greatest(0, least(v_balance - v_held - v_pending - v_extras, v_earned - v_withdrawn));
  v_non := greatest(0, v_balance - v_held - v_pending - v_retirable);
  return jsonb_build_object('balance', v_balance, 'held', v_held, 'pending', v_pending,
    'retirable', v_retirable, 'non_retirable', v_non);
end;
$function$;
