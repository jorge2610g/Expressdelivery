-- Adicionales «Noche» (propietario, 2026-12-25): calor y adicionales son un solo sistema.
-- * Las zonas dejan de ser cuadritos: son barrios con su forma real (polígono).
-- * El adicional se enciende solo cuando en un barrio piden más pasajeros que los conductores
--   libres que hay cerca, y se apaga cuando llegan.
-- * Cuenta en precio fijo Y ofertados.
-- * Horario y demanda en el mismo barrio: se paga solo el MAYOR, nunca la suma.
-- Mismo interruptor por alcance driver_zone_extras_enabled (Prueba encendido, Producción apagado).

do $$
begin
  if exists (select 1 from public.driver_zone_extra_slots where channel = 'production') then
    raise exception 'Hay horarios de adicionales guardados en Producción: hay que convertirlos a barrios';
  end if;
end $$;

-- Los horarios de Prueba eran de ejemplo y estaban hechos de cuadritos (se van con sus áreas).
delete from public.driver_zone_extra_slots where channel = 'preview';

-- Barrios. center_* y min/max_* los calcula el disparador a partir del polígono.
create table if not exists public.driver_zone_extra_places (
  id uuid primary key default gen_random_uuid(),
  channel text not null check (channel in ('preview','production')),
  zone_id uuid not null,
  name text not null check (char_length(name) between 1 and 60),
  polygon jsonb not null check (jsonb_typeof(polygon) = 'array'
    and jsonb_array_length(polygon) between 3 and 400),
  sort integer not null default 0,
  min_lat double precision not null,
  max_lat double precision not null,
  min_lng double precision not null,
  max_lng double precision not null,
  center_lat double precision not null,
  center_lng double precision not null,
  foreign key (channel, zone_id)
    references public.driver_zone_extra_settings(channel, zone_id) on delete cascade
);
create index if not exists driver_zone_extra_places_zona_idx
  on public.driver_zone_extra_places(channel, zone_id, sort);

alter table public.driver_zone_extra_areas
  add column if not exists place_id uuid not null
    references public.driver_zone_extra_places(id) on delete cascade;
alter table public.driver_zone_extra_areas alter column cells drop not null;
create index if not exists driver_zone_extra_areas_place_idx
  on public.driver_zone_extra_areas(place_id);

-- La rejilla ya no se usa.
alter table public.driver_zone_extra_settings alter column grid_lat drop not null;
alter table public.driver_zone_extra_settings alter column grid_lng drop not null;
-- Montos y tope sin valor = los de la moneda (ver driver_zone_extra_demand_config_v1).
alter table public.driver_zone_extra_settings
  add column if not exists demand_on boolean not null default false,
  add column if not exists demand_min_passengers integer not null default 2,
  add column if not exists demand_window_minutes integer not null default 15,
  add column if not exists demand_radius_m integer not null default 1500,
  add column if not exists demand_min_amount numeric(12,2),
  add column if not exists demand_max_amount numeric(12,2),
  add column if not exists demand_hold_minutes integer not null default 15,
  add column if not exists demand_daily_cap numeric(12,2),
  add column if not exists demand_start_minute integer not null default 0,
  add column if not exists demand_end_minute integer not null default 1440;

-- Sin llaves foráneas al barrio a propósito: el historial queda aunque se borre. Copia el nombre.
create table if not exists public.driver_zone_extra_demand_events (
  id uuid primary key default gen_random_uuid(),
  channel text not null check (channel in ('preview','production')),
  zone_id uuid not null,
  place_id uuid not null,
  name text not null,
  amount numeric(12,2) not null check (amount > 0),
  passengers integer not null default 0,
  drivers integer not null default 0,
  max_passengers integer not null default 0,
  max_drivers integer not null default 0,
  started_at timestamptz not null default now(),
  last_needed_at timestamptz not null default now(),
  last_tick_at timestamptz not null default now(),
  ended_at timestamptz,
  end_reason text check (end_reason in ('drivers_arrived','quiet','cap','admin','closed')),
  stopped_by uuid,
  blocked_until timestamptz
);
create unique index if not exists driver_zone_extra_demand_abierto_uq
  on public.driver_zone_extra_demand_events(channel, zone_id, place_id) where ended_at is null;
create index if not exists driver_zone_extra_demand_zona_idx
  on public.driver_zone_extra_demand_events(channel, zone_id, started_at desc);

alter table public.driver_zone_extra_awards
  add column if not exists source text not null default 'schedule'
    check (source in ('schedule','demand')),
  add column if not exists event_id uuid;
create index if not exists driver_zone_extra_awards_evento_idx
  on public.driver_zone_extra_awards(event_id) where event_id is not null;

create index if not exists ride_requests_zona_creada_idx
  on public.ride_requests(zone_id, channel, created_at desc);

alter table public.driver_zone_extra_places enable row level security;
alter table public.driver_zone_extra_demand_events enable row level security;
revoke all on public.driver_zone_extra_places, public.driver_zone_extra_demand_events
  from public, anon, authenticated;

-- Punto en polígono (rayo), sin PostGIS. polygon = [[lat,lng],…] sin repetir el primero.
-- Cada lado se calcula siempre de sur a norte, así dos barrios que comparten un borde hacen
-- exactamente la misma cuenta y el punto cae en uno solo.
create or replace function public.driver_zone_extra_in_polygon_v1(
  p_lat double precision, p_lng double precision, p_polygon jsonb)
returns boolean
language sql
immutable
set search_path to ''
as $function$
  with v as (
    select (e.p->>0)::double precision as la, (e.p->>1)::double precision as ln, e.n
      from jsonb_array_elements(p_polygon) with ordinality e(p, n)
  ), lados as (
    select la as a_la, ln as a_ln,
           coalesce(lead(la) over w, first_value(la) over w) as b_la,
           coalesce(lead(ln) over w, first_value(ln) over w) as b_ln
      from v
    window w as (order by n)
  ), norte as (
    select case when a_la <= b_la then a_la else b_la end as s_la,
           case when a_la <= b_la then a_ln else b_ln end as s_ln,
           case when a_la <= b_la then b_la else a_la end as t_la,
           case when a_la <= b_la then b_ln else a_ln end as t_ln
      from lados
  )
  select count(*) % 2 = 1
    from norte
   where case when p_lat >= s_la and p_lat < t_la
              then p_lng < s_ln + (t_ln - s_ln) * (p_lat - s_la) / (t_la - s_la)
              else false end;
$function$;
revoke all on function public.driver_zone_extra_in_polygon_v1(double precision,double precision,jsonb)
  from public, anon, authenticated;

create or replace function public.driver_zone_extra_distance_m_v1(
  p_lat1 double precision, p_lng1 double precision,
  p_lat2 double precision, p_lng2 double precision)
returns double precision
language sql
immutable
set search_path to ''
as $function$
  select 2 * 6371000 * asin(least(1, sqrt(
    power(sin(radians(p_lat2 - p_lat1) / 2), 2)
    + cos(radians(p_lat1)) * cos(radians(p_lat2)) * power(sin(radians(p_lng2 - p_lng1) / 2), 2))));
$function$;
revoke all on function public.driver_zone_extra_distance_m_v1(double precision,double precision,double precision,double precision)
  from public, anon, authenticated;

-- Caja envolvente y centro (centroide del área) del barrio.
create or replace function public.driver_zone_extra_place_box_v1()
returns trigger
language plpgsql
set search_path to 'public'
as $function$
declare
  v_a double precision;
  v_cla double precision;
  v_cln double precision;
begin
  select min((e.p->>0)::double precision), max((e.p->>0)::double precision),
         min((e.p->>1)::double precision), max((e.p->>1)::double precision)
    into new.min_lat, new.max_lat, new.min_lng, new.max_lng
    from jsonb_array_elements(new.polygon) e(p);
  with v as (
    select (e.p->>0)::double precision - new.min_lat as y,
           (e.p->>1)::double precision - new.min_lng as x, e.n
      from jsonb_array_elements(new.polygon) with ordinality e(p, n)
  ), l as (
    select x, y, coalesce(lead(x) over w, first_value(x) over w) as x2,
                 coalesce(lead(y) over w, first_value(y) over w) as y2
      from v window w as (order by n)
  )
  select sum(x * y2 - x2 * y), sum((y + y2) * (x * y2 - x2 * y)), sum((x + x2) * (x * y2 - x2 * y))
    into v_a, v_cla, v_cln
    from l;
  if abs(coalesce(v_a, 0)) > 1e-12 then
    new.center_lat := new.min_lat + v_cla / (3 * v_a);
    new.center_lng := new.min_lng + v_cln / (3 * v_a);
  else
    new.center_lat := (new.min_lat + new.max_lat) / 2;
    new.center_lng := (new.min_lng + new.max_lng) / 2;
  end if;
  return new;
end;
$function$;
revoke all on function public.driver_zone_extra_place_box_v1() from public, anon, authenticated;

drop trigger if exists driver_zone_extra_place_box on public.driver_zone_extra_places;
create trigger driver_zone_extra_place_box
  before insert or update of polygon on public.driver_zone_extra_places
  for each row execute function public.driver_zone_extra_place_box_v1();

-- Barrio que contiene un punto (para contar quién pide).
create or replace function public.driver_zone_extra_place_at_v1(
  p_channel text, p_zone_id uuid, p_lat double precision, p_lng double precision)
returns uuid
language sql
stable
security definer
set search_path to 'public'
as $function$
  select p.id from public.driver_zone_extra_places p
   where p.channel = p_channel and p.zone_id = p_zone_id
     and p_lat between p.min_lat and p.max_lat and p_lng between p.min_lng and p.max_lng
     and public.driver_zone_extra_in_polygon_v1(p_lat, p_lng, p.polygon)
   order by p.sort, p.id
   limit 1;
$function$;
revoke all on function public.driver_zone_extra_place_at_v1(text,uuid,double precision,double precision)
  from public, anon, authenticated;

-- Ajustes de demanda con los valores por defecto de la moneda. Acepta una fila vacía.
create or replace function public.driver_zone_extra_demand_config_v1(
  s public.driver_zone_extra_settings, p_currency text)
returns jsonb
language sql
immutable
set search_path to 'public'
as $function$
  select jsonb_build_object(
    'on', coalesce(s.demand_on, false),
    'min_passengers', coalesce(s.demand_min_passengers, 2),
    'window_minutes', coalesce(s.demand_window_minutes, 15),
    'radius_m', coalesce(s.demand_radius_m, 1500),
    'min_amount', coalesce(s.demand_min_amount, case when p_currency = 'CLP' then 300 else 1 end),
    'max_amount', coalesce(s.demand_max_amount, case when p_currency = 'CLP' then 800 else 3 end),
    'hold_minutes', coalesce(s.demand_hold_minutes, 15),
    'daily_cap', coalesce(s.demand_daily_cap, case when p_currency = 'CLP' then 20000 else 60 end),
    'start_minute', coalesce(s.demand_start_minute, 0),
    'end_minute', coalesce(s.demand_end_minute, 1440));
$function$;
revoke all on function public.driver_zone_extra_demand_config_v1(public.driver_zone_extra_settings,text)
  from public, anon, authenticated;

-- Cuánto paga una solicitud a un conductor: el mayor entre horario y demanda, nunca la suma.
-- Horario: la hora programada o la de creación. Demanda: el barrio está encendido ahora, o lo
-- estaba cuando se creó la solicitud (no se le quita al conductor lo que vio). Cada uno tiene su
-- tope del día; el máximo por conductor es común. Si el mayor no entra en su tope, se prueba el otro.
drop function if exists public.driver_zone_extra_quote_v1(uuid,uuid,boolean);
create function public.driver_zone_extra_quote_v1(
  p_request_id uuid, p_driver uuid, p_check_caps boolean default true)
returns table(amount numeric, zone_name text, zone_id uuid, channel text, currency text, award_day date,
  source text, event_id uuid)
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
#variable_conflict use_column
declare
  q public.ride_requests%rowtype;
  s public.driver_zone_extra_settings%rowtype;
  v_tz text; v_currency text; v_local timestamp; v_minute integer; v_day date;
  v_lat double precision; v_lng double precision;
  v_sched numeric; v_sched_name text;
  v_dem numeric; v_dem_name text; v_event uuid;
  v_spent_sched numeric; v_spent_dem numeric; v_count integer;
begin
  select * into q from public.ride_requests r where r.id = p_request_id;
  if not found or p_driver is null or q.zone_id is null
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
  v_lat := q.pickup_latitude::double precision;
  v_lng := q.pickup_longitude::double precision;

  v_local := coalesce(q.scheduled_for, q.created_at) at time zone v_tz;
  if extract(isodow from v_local)::smallint = any(s.days) then
    v_minute := extract(hour from v_local)::integer * 60 + extract(minute from v_local)::integer;
    select a.amount, p.name into v_sched, v_sched_name
      from public.driver_zone_extra_slots t
      join public.driver_zone_extra_areas a on a.slot_id = t.id
      join public.driver_zone_extra_places p on p.id = a.place_id
     where t.channel = q.channel and t.zone_id = q.zone_id
       and v_minute >= t.start_minute and v_minute < t.end_minute
       and v_lat between p.min_lat and p.max_lat and v_lng between p.min_lng and p.max_lng
       and public.driver_zone_extra_in_polygon_v1(v_lat, v_lng, p.polygon)
     order by a.amount desc, p.sort, p.id
     limit 1;
  end if;

  -- La demanda es de ahora: una reserva para más tarde no la cobra.
  if q.scheduled_for is null or q.scheduled_for <= q.created_at + interval '15 minutes' then
    select e.amount, p.name, e.id into v_dem, v_dem_name, v_event
      from public.driver_zone_extra_demand_events e
      join public.driver_zone_extra_places p on p.id = e.place_id
     where e.channel = q.channel and e.zone_id = q.zone_id
       and ((e.ended_at is null and e.last_tick_at > now() - interval '5 minutes')
         or (q.created_at >= e.started_at
             and q.created_at <= coalesce(e.ended_at, e.last_tick_at + interval '5 minutes')))
       and v_lat between p.min_lat and p.max_lat and v_lng between p.min_lng and p.max_lng
       and public.driver_zone_extra_in_polygon_v1(v_lat, v_lng, p.polygon)
     order by e.amount desc, e.started_at desc
     limit 1;
  end if;
  if v_sched is null and v_dem is null then return; end if;

  v_day := (now() at time zone v_tz)::date;
  if p_check_caps then
    select coalesce(sum(w.amount) filter (where w.source = 'schedule'), 0),
           coalesce(sum(w.amount) filter (where w.source = 'demand'), 0),
           count(*) filter (where w.driver_id = p_driver)
      into v_spent_sched, v_spent_dem, v_count
      from public.driver_zone_extra_awards w
     where w.channel = q.channel and w.zone_id = q.zone_id and w.award_day = v_day
       and w.status in ('reserved','paid','error');
    if v_count >= s.driver_daily_max then return; end if;
    if v_spent_sched + v_sched > s.daily_cap then v_sched := null; end if;
    if v_spent_dem + v_dem > (public.driver_zone_extra_demand_config_v1(s, v_currency)->>'daily_cap')::numeric then
      v_dem := null;
    end if;
    if v_sched is null and v_dem is null then return; end if;
  end if;
  if v_dem is not null and (v_sched is null or v_dem > v_sched) then
    return query select v_dem, v_dem_name, q.zone_id, q.channel, v_currency, v_day, 'demand'::text, v_event;
  else
    return query select v_sched, v_sched_name, q.zone_id, q.channel, v_currency, v_day, 'schedule'::text, null::uuid;
  end if;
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
            ride_request_id, trip_id, driver_id, channel, zone_id, currency, amount, zone_name, award_day,
            source, event_id)
          values (new.ride_request_id, new.id, new.driver_id, q.channel, q.zone_id, q.currency,
            q.amount, q.zone_name, q.award_day, q.source, q.event_id)
          on conflict (ride_request_id) do update set
            trip_id = excluded.trip_id, driver_id = excluded.driver_id, channel = excluded.channel,
            zone_id = excluded.zone_id, currency = excluded.currency, amount = excluded.amount,
            zone_name = excluded.zone_name, award_day = excluded.award_day,
            source = excluded.source, event_id = excluded.event_id,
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

-- Cada minuto: en cada barrio compara quién pide con quién está libre cerca.
create or replace function public.driver_zone_extra_demand_tick_v1()
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  r record;
  s public.driver_zone_extra_settings%rowtype;
  e public.driver_zone_extra_demand_events%rowtype;
  p record;
  c jsonb;
  v_tz text; v_currency text; v_active boolean;
  v_local timestamp; v_minute integer; v_on boolean;
  v_min numeric; v_max numeric; v_cap numeric; v_step numeric;
  v_spent numeric; v_amount numeric; v_new numeric;
  v_open boolean; v_asking integer; v_free integer; v_missing integer;
  v_places uuid[];
begin
  -- Si el anterior sigue corriendo, este no hace nada.
  if not pg_try_advisory_xact_lock(hashtextextended('zone_extra_demand_tick', 0)) then return; end if;

  for r in
    select t.channel, t.zone_id from public.driver_zone_extra_settings t
     where t.demand_on
        or exists (select 1 from public.driver_zone_extra_demand_events x
                    where x.channel = t.channel and x.zone_id = t.zone_id and x.ended_at is null)
     order by t.zone_id, t.channel
  loop
    begin
      perform pg_advisory_xact_lock(hashtextextended('zone_extra:'||r.zone_id::text||':'||r.channel, 0));
      select * into s from public.driver_zone_extra_settings t
       where t.channel = r.channel and t.zone_id = r.zone_id;
      if not found then continue; end if;
      select coalesce(z.timezone,'America/La_Paz'), upper(z.currency_code), z.active
        into v_tz, v_currency, v_active
        from public.service_zones z where z.id = r.zone_id;
      c := public.driver_zone_extra_demand_config_v1(s, v_currency);
      v_local := now() at time zone v_tz;
      v_minute := extract(hour from v_local)::integer * 60 + extract(minute from v_local)::integer;
      v_on := s.demand_on and coalesce(v_active, false) and v_currency is not null
        and (s.pays_rides or s.pays_parcels)
        and extract(isodow from v_local)::smallint = any(s.days)
        and v_minute >= (c->>'start_minute')::integer and v_minute < (c->>'end_minute')::integer
        and public.feature_switch_enabled_v1('driver_zone_extras_enabled', null::uuid, r.zone_id, r.channel);
      if not v_on then
        update public.driver_zone_extra_demand_events x
           set ended_at = now(), end_reason = 'closed', last_tick_at = now()
         where x.channel = r.channel and x.zone_id = r.zone_id and x.ended_at is null;
        continue;
      end if;

      v_min := (c->>'min_amount')::numeric;
      v_max := (c->>'max_amount')::numeric;
      v_cap := (c->>'daily_cap')::numeric;
      v_step := case when v_currency = 'CLP' then 100 else 0.5 end;

      -- Pasajeros distintos que piden y siguen sin viaje, por barrio. Cuenta su última solicitud.
      select coalesce(array_agg(public.driver_zone_extra_place_at_v1(r.channel, r.zone_id,
               u.pickup_latitude::double precision, u.pickup_longitude::double precision)), '{}')
        into v_places
        from (
          select distinct on (q.passenger_id)
                 q.id, q.status, q.service_mode, q.pickup_latitude, q.pickup_longitude
            from public.ride_requests q
           where q.zone_id = r.zone_id and q.channel = r.channel
             and q.created_at >= now() - make_interval(mins => (c->>'window_minutes')::integer)
             and q.passenger_id is not null
             and q.pickup_latitude is not null and q.pickup_longitude is not null
             and coalesce(q.pickup_address,'') not like '[LOADTEST:%'
             and (q.scheduled_for is null or q.scheduled_for <= now())
           order by q.passenger_id, q.created_at desc, q.id
        ) u
       where u.status in ('searching','offers_received','cancelled','expired')
         and (case when u.service_mode = 'parcel' then s.pays_parcels else s.pays_rides end)
         and not exists (select 1 from public.trips t where t.ride_request_id = u.id);

      for p in
        select * from public.driver_zone_extra_places x
         where x.channel = r.channel and x.zone_id = r.zone_id
         order by x.sort, x.id
      loop
        select count(*) into v_asking from unnest(v_places) a(id) where a.id = p.id;
        select count(*) into v_free
          from public.driver_profiles dp
         where dp.approval_status = 'approved'
           and dp.online_status = 'online'
           and dp.latitude is not null and dp.longitude is not null
           and dp.location_updated_at >= now() - interval '3 minutes'
           and coalesce((select b.environment from public.account_runtime_bindings b
                          where b.user_id = dp.id), 'production') = r.channel
           and not exists (select 1 from public.trips t
                            where t.driver_id = dp.id and t.status not in ('completed','cancelled'))
           and (public.driver_zone_extra_distance_m_v1(
                  p.center_lat, p.center_lng, dp.latitude::double precision, dp.longitude::double precision)
                  <= (c->>'radius_m')::integer
                or (dp.latitude between p.min_lat and p.max_lat
                    and dp.longitude between p.min_lng and p.max_lng
                    and public.driver_zone_extra_in_polygon_v1(
                      dp.latitude::double precision, dp.longitude::double precision, p.polygon)));
        v_missing := v_asking - v_free;
        v_amount := null;
        if v_missing > 0 then
          v_amount := v_min + (v_max - v_min) * least(1, (v_missing - 1) / 3.0);
          v_amount := round(least(v_max, greatest(v_min, round(v_amount / v_step) * v_step)), 2);
        end if;

        select coalesce(sum(w.amount), 0) into v_spent
          from public.driver_zone_extra_awards w
         where w.channel = r.channel and w.zone_id = r.zone_id and w.award_day = v_local::date
           and w.source = 'demand' and w.status in ('reserved','paid','error');

        select * into e from public.driver_zone_extra_demand_events x
         where x.channel = r.channel and x.zone_id = r.zone_id and x.place_id = p.id and x.ended_at is null;
        v_open := found;

        if v_open then
          v_new := e.amount;
          if v_spent + e.amount > v_cap then
            update public.driver_zone_extra_demand_events x
               set ended_at = now(), end_reason = 'cap', last_tick_at = now() where x.id = e.id;
            continue;
          end if;
          if v_missing <= 0
             and now() - e.started_at >= make_interval(mins => (c->>'hold_minutes')::integer) then
            update public.driver_zone_extra_demand_events x
               set ended_at = now(), last_tick_at = now(), passengers = v_asking, drivers = v_free,
                   max_drivers = greatest(x.max_drivers, v_free),
                   end_reason = case when v_asking = 0 then 'quiet' else 'drivers_arrived' end
             where x.id = e.id;
            continue;
          end if;
          -- Mientras dura, el monto solo puede subir.
          if v_amount > e.amount and v_spent + v_amount <= v_cap then v_new := v_amount; end if;
          update public.driver_zone_extra_demand_events x set
              amount = v_new, name = p.name, passengers = v_asking, drivers = v_free,
              max_passengers = greatest(x.max_passengers, v_asking),
              max_drivers = greatest(x.max_drivers, v_free),
              last_needed_at = case when v_missing > 0 then now() else x.last_needed_at end,
              last_tick_at = now()
           where x.id = e.id;
        elsif v_missing > 0 and v_asking >= (c->>'min_passengers')::integer
              and v_spent + v_amount <= v_cap
              and not exists (select 1 from public.driver_zone_extra_demand_events x
                               where x.channel = r.channel and x.zone_id = r.zone_id
                                 and x.place_id = p.id and x.blocked_until > now()) then
          insert into public.driver_zone_extra_demand_events(
            channel, zone_id, place_id, name, amount, passengers, drivers, max_passengers, max_drivers)
          values (r.channel, r.zone_id, p.id, p.name, v_amount, v_asking, v_free, v_asking, v_free);
        end if;
      end loop;
    exception when others then
      raise warning 'Adicional por demanda (zona %, %): %', r.zone_id, r.channel, sqlerrm;
    end;
  end loop;
end;
$function$;
revoke all on function public.driver_zone_extra_demand_tick_v1() from public, anon, authenticated;

do $$
begin
  if exists (select 1 from cron.job where jobname = 'driver-zone-extra-demand') then
    perform cron.unschedule('driver-zone-extra-demand');
  end if;
  perform cron.schedule('driver-zone-extra-demand', '* * * * *',
    'select public.driver_zone_extra_demand_tick_v1()');
end $$;

-- Horarios con sus barrios, en la forma del contrato.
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
                  'id', a.id, 'place_id', p.id, 'name', p.name, 'amount', a.amount)
                  order by p.sort, p.name, a.id), '[]'::jsonb)
                from public.driver_zone_extra_areas a
                join public.driver_zone_extra_places p on p.id = a.place_id
               where a.slot_id = t.id))
      order by t.start_minute), '[]'::jsonb)
  from public.driver_zone_extra_slots t
  where t.zone_id = p_zone_id and t.channel = p_channel;
$function$;
revoke all on function public.driver_zone_extra_slots_json_v1(uuid,text) from public, anon, authenticated;

-- Calor por barrio (0..1): la misma cuenta que my_driver_heat_glow_v1, sumada dentro del barrio.
create or replace function public.driver_zone_extra_heat_v1(p_zone_id uuid, p_channel text)
returns table(place_id uuid, heat numeric)
language sql
stable
security definer
set search_path to 'public'
as $function$
  with base as (
    select rr.id, rr.passenger_id, rr.created_at,
           round(rr.pickup_latitude::numeric / 0.001) * 0.001 as la,
           round(rr.pickup_longitude::numeric / 0.001) * 0.001 as ln,
           extract(epoch from now() - rr.created_at) / 60 as age_min
      from public.ride_requests rr
     where rr.zone_id = p_zone_id and rr.channel = p_channel
       and rr.created_at >= now() - interval '28 days'
       and rr.pickup_latitude is not null and rr.pickup_longitude is not null
       and coalesce(rr.pickup_address,'') not like '[LOADTEST:%'
  ), last30 as (
    select distinct on (passenger_id) la, ln, age_min
      from base where age_min between 0 and 30
     order by passenger_id, created_at desc, id
  ), hist as (
    select passenger_id, la, ln
      from base
     where age_min > 30
       and mod((extract(epoch from now() - created_at) / 60)::numeric, 1440) not between 60 and 1380
  ), puntos as materialized (
    -- Cada cuadrícula de unos 110 m se ubica una sola vez.
    select c.la, c.ln, public.driver_zone_extra_place_at_v1(
             p_channel, p_zone_id, c.la::double precision, c.ln::double precision) as place_id
      from (select la, ln from last30 union select la, ln from hist) c
  ), recent as (
    select p.place_id, sum(1 - r.age_min / 30) as w
      from last30 r join puntos p using (la, ln)
     where p.place_id is not null group by 1
  ), usual as (
    select p.place_id, count(distinct h.passenger_id)::numeric as n
      from hist h join puntos p using (la, ln)
     where p.place_id is not null group by 1
    having count(distinct h.passenger_id) >= 3
  ), tope as (
    select max(n) as n from usual
  )
  select x.id,
         round(least(1, greatest(
           case when r.w is null then 0 else 0.15 + 0.35 * r.w end,
           coalesce(0.35 * u.n / (select n from tope), 0)))::numeric, 2)
    from public.driver_zone_extra_places x
    left join recent r on r.place_id = x.id
    left join usual u on u.place_id = x.id
   where x.channel = p_channel and x.zone_id = p_zone_id;
$function$;
revoke all on function public.driver_zone_extra_heat_v1(uuid,text) from public, anon, authenticated;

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
  c jsonb;
  v_today boolean; v_current uuid;
  v_spent_sched numeric; v_spent_dem numeric; v_count integer; v_min numeric;
  v_done boolean; v_sched_full boolean; v_dem_full boolean; v_dem_cap numeric;
  v_places jsonb;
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
  -- Sin barrios no hay nada que mostrar.
  if not found or not exists (select 1 from public.driver_zone_extra_places p
                              where p.channel = v_channel and p.zone_id = v_zone) then
    return jsonb_build_object('enabled', false);
  end if;
  select coalesce(z.timezone,'America/La_Paz'), upper(z.currency_code) into v_tz, v_currency
    from public.service_zones z where z.id = v_zone;
  c := public.driver_zone_extra_demand_config_v1(s, v_currency);
  v_dem_cap := (c->>'daily_cap')::numeric;
  v_local := now() at time zone v_tz;
  v_minute := extract(hour from v_local)::integer * 60 + extract(minute from v_local)::integer;
  v_today := extract(isodow from v_local)::smallint = any(s.days);
  if v_today then
    select t.id into v_current from public.driver_zone_extra_slots t
     where t.channel = v_channel and t.zone_id = v_zone
       and v_minute >= t.start_minute and v_minute < t.end_minute
     limit 1;
  end if;
  select coalesce(sum(w.amount) filter (where w.source = 'schedule'), 0),
         coalesce(sum(w.amount) filter (where w.source = 'demand'), 0),
         count(*) filter (where w.driver_id = v_uid)
    into v_spent_sched, v_spent_dem, v_count
    from public.driver_zone_extra_awards w
   where w.channel = v_channel and w.zone_id = v_zone and w.award_day = v_local::date
     and w.status in ('reserved','paid','error');
  v_done := v_count >= s.driver_daily_max;

  -- Tope alcanzado: ni el horario más barato ni la demanda mínima entran ya.
  select min(a.amount) into v_min
    from public.driver_zone_extra_slots t
    join public.driver_zone_extra_areas a on a.slot_id = t.id
   where t.channel = v_channel and t.zone_id = v_zone;
  v_sched_full := case when v_min is null then null else v_spent_sched + v_min > s.daily_cap end;
  v_dem_full := case when s.demand_on then v_spent_dem + (c->>'min_amount')::numeric > v_dem_cap end;

  select coalesce(jsonb_agg(jsonb_build_object(
      'id', p.id, 'name', p.name, 'polygon', p.polygon,
      'heat', coalesce(h.heat, 0),
      'amount', case when m.source = 'demand' then d.amount when m.source = 'schedule' then h2.amount end,
      'source', m.source) order by p.sort, p.name, p.id), '[]'::jsonb)
    into v_places
    from public.driver_zone_extra_places p
    left join public.driver_zone_extra_heat_v1(v_zone, v_channel) h on h.place_id = p.id
    left join lateral (
      select a.amount from public.driver_zone_extra_areas a
       where a.slot_id = v_current and a.place_id = p.id
         and not v_done and v_spent_sched + a.amount <= s.daily_cap
       limit 1) h2 on true
    left join lateral (
      select x.amount from public.driver_zone_extra_demand_events x
       where x.channel = v_channel and x.zone_id = v_zone and x.place_id = p.id
         and x.ended_at is null and x.last_tick_at > now() - interval '5 minutes'
         and not v_done and v_spent_dem + x.amount <= v_dem_cap
       limit 1) d on true
    cross join lateral (
      select case
        when d.amount is not null and (h2.amount is null or d.amount > h2.amount) then 'demand'
        when h2.amount is not null then 'schedule' end as source) m
   where p.channel = v_channel and p.zone_id = v_zone;

  return jsonb_build_object(
    'enabled', true,
    'currency', v_currency,
    'capped', coalesce(v_sched_full, v_dem_full, false) and coalesce(v_dem_full, v_sched_full, false),
    'driver_done', v_done,
    'pays_rides', s.pays_rides,
    'pays_parcels', s.pays_parcels,
    'current_slot', v_current,
    'places', v_places,
    'slots', case when v_today then public.driver_zone_extra_slots_json_v1(v_zone, v_channel)
                  else '[]'::jsonb end);
end;
$function$;
revoke all on function public.my_driver_zone_extras_v1(text) from public, anon;
grant execute on function public.my_driver_zone_extras_v1(text) to authenticated;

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
    'center', jsonb_build_object('lat', v_lat, 'lng', v_lng),
    'settings', jsonb_build_object(
      'daily_cap', case when v_configured then s.daily_cap when v_currency = 'CLP' then 6000 else 60 end,
      'driver_daily_max', case when v_configured then s.driver_daily_max else 10 end,
      'days', case when v_configured then to_jsonb(s.days) else '[1,2,3,4,5,6,7]'::jsonb end,
      'pays_rides', case when v_configured then s.pays_rides else true end,
      'pays_parcels', case when v_configured then s.pays_parcels else false end),
    'demand', public.driver_zone_extra_demand_config_v1(s, v_currency),
    'places', (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name, 'polygon', p.polygon)
                  order by p.sort, p.name, p.id), '[]'::jsonb)
                 from public.driver_zone_extra_places p
                where p.channel = v_channel and p.zone_id = p_zone_id),
    'slots', (select coalesce(jsonb_agg(jsonb_build_object(
                  'id', t.id, 'start', t.start_minute, 'end', t.end_minute,
                  'zones', (select coalesce(jsonb_agg(jsonb_build_object(
                              'place_id', p.id, 'name', p.name, 'amount', a.amount)
                              order by p.sort, p.name, a.id), '[]'::jsonb)
                              from public.driver_zone_extra_areas a
                              join public.driver_zone_extra_places p on p.id = a.place_id
                             where a.slot_id = t.id))
                  order by t.start_minute), '[]'::jsonb)
                from public.driver_zone_extra_slots t
               where t.zone_id = p_zone_id and t.channel = v_channel),
    'today', v_today);
end;
$function$;

-- Un barrio: 3 a 400 puntos [lat,lng] válidos, cerca de la ciudad y sin lados cruzados.
create or replace function public.driver_zone_extra_check_polygon_v1(
  p_name text, p_polygon jsonb, p_city_lat double precision, p_city_lng double precision)
returns void
language plpgsql
immutable
set search_path to 'public'
as $function$
declare
  v_n integer; v_point jsonb; v_lat numeric; v_lng numeric;
begin
  if jsonb_typeof(p_polygon) is distinct from 'array' then
    raise exception 'El barrio «%» no tiene contorno', p_name;
  end if;
  v_n := jsonb_array_length(p_polygon);
  if v_n < 3 or v_n > 400 then
    raise exception 'El barrio «%» debe tener entre 3 y 400 puntos', p_name;
  end if;
  for v_point in select * from jsonb_array_elements(p_polygon) loop
    if jsonb_typeof(v_point) <> 'array' then
      raise exception 'El barrio «%» tiene un punto mal escrito', p_name;
    end if;
    if jsonb_array_length(v_point) <> 2
       or jsonb_typeof(v_point->0) <> 'number' or jsonb_typeof(v_point->1) <> 'number' then
      raise exception 'El barrio «%» tiene un punto mal escrito', p_name;
    end if;
    v_lat := (v_point->>0)::numeric; v_lng := (v_point->>1)::numeric;
    if abs(v_lat) > 85 or abs(v_lng) > 180 then
      raise exception 'El barrio «%» tiene un punto inválido', p_name;
    end if;
    if p_city_lat is not null and p_city_lng is not null
       and public.driver_zone_extra_distance_m_v1(p_city_lat, p_city_lng,
             v_lat::double precision, v_lng::double precision) > 60000 then
      raise exception 'El barrio «%» queda a más de 60 km del centro de la ciudad', p_name;
    end if;
  end loop;
  if exists (
    select 1 from jsonb_array_elements(p_polygon) with ordinality a(p, n)
      join jsonb_array_elements(p_polygon) with ordinality b(p, n)
        on b.n = case when a.n = v_n then 1 else a.n + 1 end
     where (a.p->>0)::numeric = (b.p->>0)::numeric and (a.p->>1)::numeric = (b.p->>1)::numeric) then
    raise exception 'El barrio «%» tiene puntos repetidos seguidos (el primero no se repite al final)', p_name;
  end if;
  -- Dos lados que no se tocan no pueden cruzarse.
  if exists (
    with v as materialized (
      select (e.p->>1)::numeric as x, (e.p->>0)::numeric as y, e.n
        from jsonb_array_elements(p_polygon) with ordinality e(p, n)
    ), l as materialized (
      select n, x as x1, y as y1,
             coalesce(lead(x) over w, first_value(x) over w) as x2,
             coalesce(lead(y) over w, first_value(y) over w) as y2
        from v window w as (order by n)
    )
    select 1 from l a join l b
      on b.n > a.n + 1 and not (a.n = 1 and b.n = v_n)
     and greatest(b.x1, b.x2) >= least(a.x1, a.x2) and least(b.x1, b.x2) <= greatest(a.x1, a.x2)
     and greatest(b.y1, b.y2) >= least(a.y1, a.y2) and least(b.y1, b.y2) <= greatest(a.y1, a.y2)
     where sign((a.x2-a.x1)*(b.y1-a.y1) - (a.y2-a.y1)*(b.x1-a.x1))
         * sign((a.x2-a.x1)*(b.y2-a.y1) - (a.y2-a.y1)*(b.x2-a.x1)) < 0
       and sign((b.x2-b.x1)*(a.y1-b.y1) - (b.y2-b.y1)*(a.x1-b.x1))
         * sign((b.x2-b.x1)*(a.y2-b.y1) - (b.y2-b.y1)*(a.x2-b.x1)) < 0) then
    raise exception 'El barrio «%» tiene lados que se cruzan', p_name;
  end if;
end;
$function$;
revoke all on function public.driver_zone_extra_check_polygon_v1(text,jsonb,double precision,double precision)
  from public, anon, authenticated;

create or replace function public.admin_zone_extras_save_v1(p_zone_id uuid, p_channel text, p_config jsonb)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_channel text; v_currency text; v_max numeric;
  v_city_lat double precision; v_city_lng double precision;
  s public.driver_zone_extra_settings%rowtype;
  v_exists boolean; v_version integer;
  v_set jsonb; v_dem jsonb; v_places jsonb; v_slots jsonb;
  v_place jsonb; v_slot jsonb; v_zone jsonb; v_key text;
  v_cap numeric; v_driver_max numeric; v_days smallint[]; v_rides boolean; v_parcels boolean;
  v_d_on boolean; v_d_min_p numeric; v_d_window numeric; v_d_radius numeric; v_d_min numeric;
  v_d_max numeric; v_d_hold numeric; v_d_cap numeric; v_d_start numeric; v_d_end numeric;
  v_start numeric; v_end numeric; v_amount numeric; v_name text;
  v_ids uuid[] := '{}'; v_names jsonb := '{}'::jsonb; v_seen uuid[];
  v_id uuid; v_sort integer := 0; v_slot_id uuid;
  uuid_re constant text := '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$';
begin
  if auth.uid() is null or not public.is_admin()
     or coalesce(public.admin_access_context()->>'role','') <> 'super_admin' then
    raise exception 'Solo el administrador central puede cambiar los adicionales';
  end if;
  v_channel := public.admin_assert_environment(p_channel);
  p_zone_id := public.admin_scope_zone(p_zone_id);
  select upper(z.currency_code), z.center_latitude, z.center_longitude
    into v_currency, v_city_lat, v_city_lng
    from public.service_zones z where z.id = p_zone_id;
  if not found then raise exception 'Zona no encontrada'; end if;
  v_max := case when v_currency = 'BOB' then 20 else 2000 end;

  -- El mismo candado que las reservas y la demanda: un solo cambio a la vez.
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
  v_dem := p_config->'demand';
  v_places := p_config->'places';
  v_slots := p_config->'slots';
  if jsonb_typeof(v_set) is distinct from 'object' or jsonb_typeof(v_dem) is distinct from 'object'
     or jsonb_typeof(v_places) is distinct from 'array' or jsonb_typeof(v_slots) is distinct from 'array'
     or jsonb_typeof(v_set->'daily_cap') is distinct from 'number'
     or jsonb_typeof(v_set->'driver_daily_max') is distinct from 'number'
     or jsonb_typeof(v_set->'days') is distinct from 'array'
     or jsonb_typeof(v_set->'pays_rides') is distinct from 'boolean'
     or jsonb_typeof(v_set->'pays_parcels') is distinct from 'boolean'
     or jsonb_typeof(v_dem->'on') is distinct from 'boolean' then
    raise exception 'Faltan datos de los adicionales';
  end if;
  foreach v_key in array array['min_passengers','window_minutes','radius_m','min_amount','max_amount',
      'hold_minutes','daily_cap','start_minute','end_minute'] loop
    if jsonb_typeof(v_dem->v_key) is distinct from 'number' then
      raise exception 'Faltan datos del adicional por demanda';
    end if;
  end loop;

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

  v_d_on := (v_dem->>'on')::boolean;
  v_d_min_p := (v_dem->>'min_passengers')::numeric;
  v_d_window := (v_dem->>'window_minutes')::numeric;
  v_d_radius := (v_dem->>'radius_m')::numeric;
  v_d_min := round((v_dem->>'min_amount')::numeric, 2);
  v_d_max := round((v_dem->>'max_amount')::numeric, 2);
  v_d_hold := (v_dem->>'hold_minutes')::numeric;
  v_d_cap := (v_dem->>'daily_cap')::numeric;
  v_d_start := (v_dem->>'start_minute')::numeric;
  v_d_end := (v_dem->>'end_minute')::numeric;
  if v_d_min_p < 1 or v_d_min_p > 50 or v_d_min_p <> trunc(v_d_min_p) then
    raise exception 'El mínimo de pasajeros debe estar entre 1 y 50';
  end if;
  if v_d_window < 5 or v_d_window > 60 or v_d_window <> trunc(v_d_window) then
    raise exception 'La ventana debe estar entre 5 y 60 minutos';
  end if;
  if v_d_radius < 200 or v_d_radius > 5000 or v_d_radius <> trunc(v_d_radius) then
    raise exception 'El radio debe estar entre 200 y 5000 metros';
  end if;
  if v_d_hold < 5 or v_d_hold > 120 or v_d_hold <> trunc(v_d_hold) then
    raise exception 'La espera para apagar debe estar entre 5 y 120 minutos';
  end if;
  if v_d_min <= 0 or v_d_max > v_max or v_d_min > v_d_max then
    raise exception 'Los montos por demanda deben ser mayores que 0, el mínimo no mayor que el máximo y como máximo %', v_max;
  end if;
  if v_d_cap < 0 or v_d_cap > 9999999999 then raise exception 'El tope por demanda no puede ser negativo'; end if;
  if v_d_start < 0 or v_d_end > 1440 or v_d_start >= v_d_end
     or v_d_start <> trunc(v_d_start) or v_d_end <> trunc(v_d_end) then
    raise exception 'El horario de la demanda es inválido: el inicio debe ser antes del final';
  end if;

  if jsonb_array_length(v_places) > 60 then raise exception 'Máximo 60 barrios'; end if;
  for v_place in select * from jsonb_array_elements(v_places) loop
    v_name := trim(coalesce(v_place->>'name',''));
    if v_name = '' or char_length(v_name) > 60 then
      raise exception 'Cada barrio necesita un nombre de hasta 60 letras';
    end if;
    if coalesce(v_place->>'id','') !~ uuid_re then
      raise exception 'El barrio «%» no tiene un identificador válido', v_name;
    end if;
    v_id := (v_place->>'id')::uuid;
    if v_id = any(v_ids) then raise exception 'Hay un barrio repetido'; end if;
    if exists (select 1 from public.driver_zone_extra_places p
                where p.id = v_id and (p.channel <> v_channel or p.zone_id <> p_zone_id)) then
      raise exception 'El barrio «%» pertenece a otra ciudad o entorno', v_name;
    end if;
    perform public.driver_zone_extra_check_polygon_v1(v_name, v_place->'polygon', v_city_lat, v_city_lng);
    v_ids := v_ids || v_id;
    v_names := v_names || jsonb_build_object(v_id::text, v_name);
  end loop;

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
    v_seen := '{}';
    for v_zone in select * from jsonb_array_elements(v_slot->'zones') loop
      if coalesce(v_zone->>'place_id','') !~ uuid_re
         or not ((v_zone->>'place_id')::uuid = any(v_ids)) then
        raise exception 'Un horario usa un barrio que no está en la lista';
      end if;
      v_id := (v_zone->>'place_id')::uuid;
      v_name := v_names->>(v_id::text);
      if v_id = any(v_seen) then raise exception 'El barrio «%» está dos veces en un horario', v_name; end if;
      v_seen := v_seen || v_id;
      if jsonb_typeof(v_zone->'amount') is distinct from 'number' then
        raise exception 'El barrio «%» no tiene monto', v_name;
      end if;
      v_amount := round((v_zone->>'amount')::numeric, 2);
      if v_amount <= 0 or v_amount > v_max then
        raise exception 'El monto de «%» debe ser mayor que 0 y como máximo %', v_name, v_max;
      end if;
    end loop;
  end loop;
  if exists (
    select 1
      from jsonb_array_elements(v_slots) with ordinality a(v, n)
      join jsonb_array_elements(v_slots) with ordinality b(v, n) on a.n < b.n
     where (a.v->>'start')::numeric < (b.v->>'end')::numeric
       and (b.v->>'start')::numeric < (a.v->>'end')::numeric) then
    raise exception 'Hay horarios que se pisan';
  end if;

  if not v_exists then
    insert into public.driver_zone_extra_settings(
      channel, zone_id, daily_cap, driver_daily_max, version)
    values (v_channel, p_zone_id, v_cap, v_driver_max::integer, 0);
  end if;
  update public.driver_zone_extra_settings e set
    daily_cap = v_cap, driver_daily_max = v_driver_max::integer, days = v_days,
    pays_rides = v_rides, pays_parcels = v_parcels, version = v_version + 1,
    demand_on = v_d_on, demand_min_passengers = v_d_min_p::integer,
    demand_window_minutes = v_d_window::integer, demand_radius_m = v_d_radius::integer,
    demand_min_amount = v_d_min, demand_max_amount = v_d_max, demand_hold_minutes = v_d_hold::integer,
    demand_daily_cap = v_d_cap, demand_start_minute = v_d_start::integer,
    demand_end_minute = v_d_end::integer, updated_by = auth.uid(), updated_at = now()
   where e.channel = v_channel and e.zone_id = p_zone_id;

  delete from public.driver_zone_extra_slots t where t.channel = v_channel and t.zone_id = p_zone_id;
  -- Los barrios se actualizan en su lugar: los que siguen conservan su adicional encendido.
  delete from public.driver_zone_extra_places p
   where p.channel = v_channel and p.zone_id = p_zone_id and not (p.id = any(v_ids));
  for v_place in select * from jsonb_array_elements(v_places) loop
    v_sort := v_sort + 1;
    insert into public.driver_zone_extra_places(id, channel, zone_id, name, polygon, sort)
    values ((v_place->>'id')::uuid, v_channel, p_zone_id, trim(v_place->>'name'), v_place->'polygon', v_sort)
    on conflict (id) do update set name = excluded.name, polygon = excluded.polygon, sort = excluded.sort;
  end loop;
  update public.driver_zone_extra_demand_events x
     set ended_at = now(), end_reason = 'closed'
   where x.channel = v_channel and x.zone_id = p_zone_id and x.ended_at is null
     and (not v_d_on or not (x.place_id = any(v_ids)));

  for v_slot in select * from jsonb_array_elements(v_slots) loop
    insert into public.driver_zone_extra_slots(channel, zone_id, start_minute, end_minute)
    values (v_channel, p_zone_id, (v_slot->>'start')::numeric::integer, (v_slot->>'end')::numeric::integer)
    returning id into v_slot_id;
    insert into public.driver_zone_extra_areas(slot_id, place_id, name, amount)
    select v_slot_id, (z->>'place_id')::uuid, v_names->>(((z->>'place_id')::uuid)::text),
           round((z->>'amount')::numeric, 2)
      from jsonb_array_elements(v_slot->'zones') z;
  end loop;

  perform public.admin_log_action('zone_extras_save', 'service_zone', p_zone_id::text,
    jsonb_build_object('channel', v_channel, 'version', v_version + 1, 'settings', v_set,
      'demand', v_dem, 'places', jsonb_array_length(v_places), 'slots', jsonb_array_length(v_slots)));
  return public.admin_zone_extras_get_v1(p_zone_id, v_channel);
end;
$function$;

create or replace function public.admin_zone_extras_demand_v1(p_zone_id uuid, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_channel text; v_currency text; v_tz text; v_local timestamp; v_from timestamptz;
  s public.driver_zone_extra_settings%rowtype;
  v_spent numeric;
begin
  if auth.uid() is null or not public.is_admin()
     or coalesce(public.admin_access_context()->>'role','') <> 'super_admin' then
    raise exception 'Solo el administrador central puede ver los adicionales';
  end if;
  v_channel := public.admin_assert_environment(p_channel);
  p_zone_id := public.admin_scope_zone(p_zone_id);
  select upper(z.currency_code), coalesce(z.timezone,'America/La_Paz') into v_currency, v_tz
    from public.service_zones z where z.id = p_zone_id;
  if not found then raise exception 'Zona no encontrada'; end if;
  select * into s from public.driver_zone_extra_settings e
   where e.channel = v_channel and e.zone_id = p_zone_id;
  v_local := now() at time zone v_tz;
  v_from := v_local::date::timestamp at time zone v_tz;
  select coalesce(sum(w.amount), 0) into v_spent
    from public.driver_zone_extra_awards w
   where w.channel = v_channel and w.zone_id = p_zone_id and w.award_day = v_local::date
     and w.source = 'demand' and w.status in ('reserved','paid','error');
  return jsonb_build_object(
    'now', to_char(v_local, 'HH24:MI'),
    'spent', v_spent,
    'cap', (public.driver_zone_extra_demand_config_v1(s, v_currency)->>'daily_cap')::numeric,
    'active', (select coalesce(jsonb_agg(jsonb_build_object(
        'event_id', x.id, 'place_id', x.place_id, 'name', x.name, 'amount', x.amount,
        'passengers', x.passengers, 'drivers', x.drivers, 'started_at', x.started_at,
        'trips', (select count(*) from public.driver_zone_extra_awards w
                   where w.event_id = x.id and w.status in ('reserved','paid','error')))
        order by x.started_at, x.name), '[]'::jsonb)
      from public.driver_zone_extra_demand_events x
     where x.channel = v_channel and x.zone_id = p_zone_id and x.ended_at is null),
    'quiet', (select coalesce(jsonb_agg(p.name order by p.sort, p.name), '[]'::jsonb)
      from public.driver_zone_extra_places p
     where p.channel = v_channel and p.zone_id = p_zone_id
       and not exists (select 1 from public.driver_zone_extra_demand_events x
                        where x.channel = v_channel and x.zone_id = p_zone_id
                          and x.place_id = p.id and x.ended_at is null)),
    'today', (select coalesce(jsonb_agg(jsonb_build_object(
        'event_id', x.id, 'name', x.name, 'amount', x.amount,
        'started_at', x.started_at, 'ended_at', x.ended_at,
        'passengers', x.max_passengers, 'drivers', x.max_drivers,
        'trips', (select count(*) from public.driver_zone_extra_awards w
                   where w.event_id = x.id and w.status in ('reserved','paid','error')),
        'paid', (select coalesce(sum(w.amount), 0) from public.driver_zone_extra_awards w
                  where w.event_id = x.id and w.status = 'paid'),
        'end_reason', x.end_reason) order by x.ended_at desc), '[]'::jsonb)
      from public.driver_zone_extra_demand_events x
     where x.channel = v_channel and x.zone_id = p_zone_id and x.ended_at >= v_from));
end;
$function$;

create or replace function public.admin_zone_extras_demand_stop_v1(p_event_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  e public.driver_zone_extra_demand_events%rowtype;
  v_channel text;
begin
  if auth.uid() is null or not public.is_admin()
     or coalesce(public.admin_access_context()->>'role','') <> 'super_admin' then
    raise exception 'Solo el administrador central puede apagar un adicional';
  end if;
  select * into e from public.driver_zone_extra_demand_events x where x.id = p_event_id;
  if not found then raise exception 'Ese adicional no existe'; end if;
  v_channel := public.admin_assert_environment(e.channel);
  if public.admin_scope_zone(e.zone_id) is distinct from e.zone_id then
    raise exception 'No tienes acceso a esa ciudad';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('zone_extra:'||e.zone_id::text||':'||v_channel, 0));
  update public.driver_zone_extra_demand_events x
     set ended_at = now(), end_reason = 'admin', stopped_by = auth.uid(),
         blocked_until = now() + interval '60 minutes'
   where x.id = p_event_id and x.ended_at is null;
  if not found then raise exception 'Ese adicional ya estaba apagado'; end if;
  perform public.admin_log_action('zone_extras_demand_stop', 'service_zone', e.zone_id::text,
    jsonb_build_object('channel', v_channel, 'event_id', p_event_id, 'place', e.name, 'amount', e.amount));
  return public.admin_zone_extras_demand_v1(e.zone_id, v_channel);
end;
$function$;

revoke all on function public.admin_zone_extras_get_v1(uuid,text) from public, anon;
revoke all on function public.admin_zone_extras_save_v1(uuid,text,jsonb) from public, anon;
revoke all on function public.admin_zone_extras_demand_v1(uuid,text) from public, anon;
revoke all on function public.admin_zone_extras_demand_stop_v1(uuid) from public, anon;
grant execute on function public.admin_zone_extras_get_v1(uuid,text) to authenticated;
grant execute on function public.admin_zone_extras_save_v1(uuid,text,jsonb) to authenticated;
grant execute on function public.admin_zone_extras_demand_v1(uuid,text) to authenticated;
grant execute on function public.admin_zone_extras_demand_stop_v1(uuid) to authenticated;

-- Mapa de calor: una persona pidiendo varias veces cuenta una sola (vale su solicitud más
-- reciente). Misma firma y misma salida de siempre.
create or replace function public.my_driver_heat_glow_v1(
  p_channel text default 'production'
) returns jsonb
language plpgsql stable security definer set search_path=public
as $$
declare
  v_uid uuid:=auth.uid();
  v_channel text:=public.normalize_runtime_channel(p_channel);
  v_bound text;
  v_zone uuid;
  v_glow jsonb;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'Autenticación requerida';
  end if;
  select b.environment into v_bound
  from public.account_runtime_bindings b where b.user_id=v_uid;
  if v_channel<>coalesce(v_bound,'production') then
    raise exception 'Entorno no autorizado';
  end if;
  select dp.zone_id into v_zone
  from public.driver_profiles dp
  join public.service_zones z on z.id=dp.zone_id and z.active
  where dp.id=v_uid;
  if v_zone is null then
    return jsonb_build_object('glow','[]'::jsonb);
  end if;

  with base as (
    select rr.id, rr.passenger_id,
           round(rr.pickup_latitude/0.004)::integer cy,
           round(rr.pickup_longitude/0.004)::integer cx,
           rr.created_at,
           extract(epoch from now()-rr.created_at)/60 age_min
    from public.ride_requests rr
    where rr.zone_id=v_zone
      and rr.channel=v_channel
      and rr.created_at>=now()-interval '28 days'
      and rr.pickup_latitude is not null
      and rr.pickup_longitude is not null
      and coalesce(rr.pickup_address,'') not like '[LOADTEST:%'
  ), recent as (
    -- Lo de los últimos 30 minutos; se va apagando con el tiempo.
    select cy,cx,sum(1-age_min/30) w
    from (select distinct on (passenger_id) cy,cx,age_min
          from base where age_min between 0 and 30
          order by passenger_id, created_at desc, id) t
    group by 1,2
  ), usual as (
    -- Lo habitual a esta hora (una hora antes y después), como brillo suave.
    select cy,cx,count(distinct passenger_id)::numeric n
    from base
    where age_min>30
      and mod((extract(epoch from now()-created_at)/60)::numeric,1440)
          not between 60 and 1380
    group by 1,2 having count(distinct passenger_id)>=3
  ), cells as (
    select coalesce(r.cy,u.cy) cy,coalesce(r.cx,u.cx) cx,
           least(1,greatest(
             case when r.w is null then 0 else 0.15+0.35*r.w end,
             coalesce(0.35*u.n/max(u.n) over (),0))) i
    from recent r full join usual u on u.cy=r.cy and u.cx=r.cx
  )
  select coalesce(jsonb_agg(jsonb_build_object(
    'latitude',(cy*0.004)::numeric(9,5),
    'longitude',(cx*0.004)::numeric(9,5),
    'intensity',round(i::numeric,2)) order by i desc),'[]'::jsonb)
  into v_glow
  from (select * from cells where i>=0.08 order by i desc limit 40) t;

  return jsonb_build_object('glow',v_glow);
end;
$$;
revoke all on function public.my_driver_heat_glow_v1(text) from public,anon;
grant execute on function public.my_driver_heat_glow_v1(text) to authenticated;
