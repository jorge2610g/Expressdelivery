-- Seguimiento fijo del viaje para el pasajero (notificación Android que se actualiza sola).
-- El servidor arma el contenido para que funcione con la app cerrada. NO inserta en
-- public.notifications: no aparece en la lista de avisos. Solo Android build >= 203
-- (el corte lo aplica la Edge Function express-push-dispatch).

alter table public.native_push_tokens
  add column if not exists app_build integer;

create table if not exists public.trip_tracking_push_state (
  trip_id uuid primary key references public.trips(id) on delete cascade,
  last_sent_at timestamptz,
  last_status text,
  start_distance_m numeric,
  arrived_at timestamptz
);
alter table public.trip_tracking_push_state enable row level security;
revoke all on public.trip_tracking_push_state from public, anon, authenticated;

create index if not exists trips_driver_active_tracking_idx
  on public.trips (driver_id)
  where status in ('driver_assigned', 'driver_arriving', 'in_progress');

create or replace function public.trip_tracking_money(p_amount numeric, p_currency text)
returns text
language sql
immutable
set search_path to 'public'
as $$
  select case
    when p_amount is null or p_amount <= 0 then ''
    when upper(coalesce(p_currency, '')) = 'CLP' then
      '$ ' || regexp_replace(round(p_amount)::bigint::text, '(\d)(?=(\d{3})+$)', '\1.', 'g')
    else 'Bs ' || (case when p_amount = trunc(p_amount) then trunc(p_amount)::bigint::text
                        else to_char(p_amount, 'FM999999990.00') end)
  end
$$;

create or replace function public.trip_tracking_distance_label(p_meters numeric)
returns text
language sql
immutable
set search_path to 'public'
as $$
  select case
    when p_meters is null then ''
    when p_meters < 1000 then (round(p_meters / 10) * 10)::int::text || ' m'
    else replace(to_char(p_meters / 1000.0, 'FM990.0'), '.', ',') || ' km'
  end
$$;

create or replace function public.trip_tracking_payload(p_trip_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_trip public.trips%rowtype;
  v_ride public.ride_requests%rowtype;
  v_drv public.driver_profiles%rowtype;
  v_state public.trip_tracking_push_state%rowtype;
  v_name text;
  v_veh record;
  v_phase text;
  v_parcel boolean;
  v_who text;
  v_title text;
  v_text text;
  v_sub text;
  v_dist numeric;
  v_target_lat double precision;
  v_target_lng double precision;
  v_start numeric;
  v_progress int;
  v_eta int;
  v_plate text;
  v_vehicle text;
  v_fare numeric;
  v_fare_label text;
  v_pay text;
  v_rating text;
  v_dest text;
  v_tz text;
  v_waiting_ms bigint;
  v_prev_phase text;
  v_arrived timestamptz;
begin
  select * into v_trip from public.trips where id = p_trip_id;
  if not found then return null; end if;
  select * into v_ride from public.ride_requests where id = v_trip.ride_request_id;
  v_parcel := coalesce(v_ride.service_mode, 'taxi') = 'parcel';
  v_who := case when v_parcel then 'repartidor' else 'conductor' end;

  v_phase := case v_trip.status
    when 'driver_assigned' then 'approach'
    when 'driver_arriving' then 'approach'
    when 'driver_waiting' then 'waiting'
    when 'in_progress' then 'trip'
    when 'completed' then 'completed'
    when 'cancelled' then 'cancelled'
    else null
  end;
  if v_phase is null then return null; end if;

  select * into v_drv from public.driver_profiles where id = v_trip.driver_id;
  select nullif(trim(u.full_name), '') into v_name from public.users u where u.id = v_trip.driver_id;
  v_name := split_part(coalesce(v_name, ''), ' ', 1);
  select dv.plate, dv.brand, dv.model, dv.color into v_veh
    from public.driver_vehicles dv
   where dv.driver_id = v_trip.driver_id and dv.is_active
   order by dv.created_at desc limit 1;
  v_plate := coalesce(nullif(trim(v_veh.plate), ''), '');
  v_vehicle := trim(concat_ws(' ', nullif(trim(v_veh.brand), ''), nullif(trim(v_veh.model), ''),
                              nullif(trim(v_veh.color), '')));
  if v_vehicle = '' then v_vehicle := coalesce(nullif(trim(v_drv.vehicle_summary), ''), ''); end if;
  v_rating := case when v_drv.rating is not null and v_drv.rating > 0
                   then replace(to_char(v_drv.rating, 'FM0.0'), '.', ',') else '' end;

  v_fare := coalesce(nullif(v_trip.final_fare, 0), v_ride.proposed_fare);
  v_fare_label := public.trip_tracking_money(v_fare, v_ride.currency);
  v_pay := case lower(coalesce(v_ride.payment_method, ''))
    when 'cash' then 'Efectivo'
    when 'wallet' then 'Billetera'
    when 'card' then 'Tarjeta'
    when 'qr' then 'QR'
    when 'driver_qr' then 'QR'
    when '' then ''
    else initcap(v_ride.payment_method)
  end;
  v_dest := coalesce(nullif(trim(v_ride.destination_address), ''), '');
  v_tz := case when upper(coalesce(v_ride.currency, '')) = 'CLP' then 'America/Santiago' else 'America/La_Paz' end;

  -- Distancia: conductor -> recogida (acercamiento) o conductor -> destino (viaje).
  if v_phase = 'approach' then
    v_target_lat := v_ride.pickup_latitude; v_target_lng := v_ride.pickup_longitude;
  elsif v_phase = 'trip' then
    v_target_lat := v_ride.destination_latitude; v_target_lng := v_ride.destination_longitude;
  end if;
  if v_phase in ('approach', 'trip') and v_drv.latitude is not null and v_drv.longitude is not null
     and v_target_lat is not null and v_target_lng is not null
     and (v_drv.location_updated_at is null or v_drv.location_updated_at > now() - interval '10 minutes') then
    v_dist := 6371000 * 2 * asin(sqrt(least(1, greatest(0,
      power(sin(radians(v_target_lat - v_drv.latitude) / 2), 2) +
      cos(radians(v_drv.latitude)) * cos(radians(v_target_lat)) *
      power(sin(radians(v_target_lng - v_drv.longitude) / 2), 2)))));
    v_eta := greatest(1, ceil((v_dist / 1000.0) * 1.35 / 24.0 * 60.0)::int);
  end if;

  select * into v_state from public.trip_tracking_push_state where trip_id = p_trip_id;
  v_prev_phase := case v_state.last_status
    when 'driver_assigned' then 'approach' when 'driver_arriving' then 'approach'
    when 'driver_waiting' then 'waiting' when 'in_progress' then 'trip'
    else v_state.last_status end;
  v_start := case when v_prev_phase = v_phase then v_state.start_distance_m else null end;
  if v_dist is not null and (v_start is null or v_start < v_dist) then v_start := v_dist; end if;
  if v_dist is not null and v_start is not null and v_start > 0 then
    v_progress := greatest(0, least(100, round(100 * (1 - v_dist / v_start))::int));
  end if;

  if v_phase = 'approach' then
    v_title := case when v_eta is not null then 'Llega en ' || v_eta || ' min'
                    else 'Tu ' || v_who || ' va en camino' end;
    v_text := trim(concat_ws(' · ', nullif(v_plate, ''), nullif(v_vehicle, '')));
    if v_text = '' then v_text := 'Tu ' || v_who || ' va hacia ti'; end if;
    v_sub := trim(concat_ws(' · ',
      nullif(trim(concat_ws(' ', nullif(v_name, ''), case when v_rating <> '' then '★ ' || v_rating end)), ''),
      case when v_dist is not null then 'a ' || public.trip_tracking_distance_label(v_dist) end));
  elsif v_phase = 'waiting' then
    v_title := 'El ' || v_who || ' te está esperando';
    v_text := trim(concat_ws(' · ', nullif(v_plate, ''), nullif(v_vehicle, '')));
    if v_text = '' then v_text := 'Ya llegó al punto de recogida'; end if;
    v_sub := trim(concat_ws(' ', nullif(v_name, ''), case when v_rating <> '' then '★ ' || v_rating end));
    v_arrived := coalesce(v_state.arrived_at,
                    (select h.created_at from public.trip_status_history h
                      where h.trip_id = p_trip_id and h.status = 'driver_waiting'
                      order by h.created_at desc limit 1));
    if v_arrived is not null then
      v_waiting_ms := (extract(epoch from v_arrived) * 1000)::bigint;
    end if;
  elsif v_phase = 'trip' then
    v_title := case when v_eta is not null
      then 'Llegas a las ' || to_char((now() + make_interval(mins => v_eta)) at time zone v_tz, 'HH24:MI')
      else 'En viaje' end;
    v_text := coalesce(nullif(v_dest, ''), 'Hacia tu destino');
    v_sub := trim(concat_ws(' · ',
      case when v_dist is not null then 'Faltan ' || public.trip_tracking_distance_label(v_dist) end,
      nullif(v_fare_label, ''), nullif(v_pay, '')));
  elsif v_phase = 'completed' then
    v_title := trim(concat_ws(' · ', 'Llegaste', nullif(v_fare_label, '')));
    v_text := case when v_name <> '' then 'Califica a ' || v_name else 'Califica tu viaje' end;
    v_sub := '';
  else
    v_title := case when v_parcel then 'Envío cancelado' else 'Viaje cancelado' end;
    v_text := '';
    v_sub := '';
  end if;

  return jsonb_build_object(
    'trip_id', v_trip.id,
    'phase', v_phase,
    'title', v_title,
    'text', v_text,
    'subtext', v_sub,
    'progress', coalesce(v_progress::text, ''),
    'eta_minutes', coalesce(v_eta::text, ''),
    'plate', v_plate,
    'vehicle', v_vehicle,
    'driver_name', v_name,
    'driver_rating', v_rating,
    'fare_label', v_fare_label,
    'destination', v_dest,
    'waiting_since_millis', coalesce(v_waiting_ms::text, ''),
    'service', case when v_parcel then 'delivery' else 'taxi' end,
    'channel', coalesce(v_trip.channel, 'production'),
    'passenger_id', v_trip.passenger_id,
    '_start_distance_m', v_start
  );
end $$;

create or replace function public.send_trip_tracking_push(p_trip_id uuid, p_alert boolean)
returns void
language plpgsql
security definer
set search_path to 'public', 'net'
as $$
declare
  v_secret text;
  v_payload jsonb;
  v_status text;
begin
  select webhook_secret into v_secret from public.push_server_config where id = true;
  if v_secret is null then return; end if;
  v_payload := public.trip_tracking_payload(p_trip_id);
  if v_payload is null then return; end if;
  -- Solo teléfonos Android con la versión que muestra el seguimiento (build 203+):
  -- sin ellos no se llama a la función de envío.
  if not exists (
    select 1 from public.native_push_tokens t
    where t.user_id = (v_payload ->> 'passenger_id')::uuid
      and t.active = true
      and t.platform = 'android'
      and coalesce(t.app_build, 0) >= 203
  ) then
    return;
  end if;
  select status into v_status from public.trips where id = p_trip_id;

  insert into public.trip_tracking_push_state as s (trip_id, last_sent_at, last_status, start_distance_m)
  values (p_trip_id, now(), v_status, nullif(v_payload ->> '_start_distance_m', '')::numeric)
  on conflict (trip_id) do update
    set last_sent_at = excluded.last_sent_at,
        last_status = excluded.last_status,
        start_distance_m = excluded.start_distance_m;

  perform net.http_post(
    url := 'https://zgpijrznvaskgcmauwxx.supabase.co/functions/v1/express-push-dispatch',
    body := jsonb_build_object(
      'user_id', v_payload ->> 'passenger_id',
      'type', 'trip_tracking',
      'title', v_payload ->> 'title',
      'body', coalesce(v_payload ->> 'text', ''),
      'metadata', (v_payload - '_start_distance_m' - 'passenger_id')
                  || jsonb_build_object('alert', case when p_alert then '1' else '0' end)
    ),
    params := '{}'::jsonb,
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-express-push-secret', v_secret
    ),
    timeout_milliseconds := 5000
  );
end $$;

create or replace function public.trips_tracking_push_status_trigger()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  begin
    if tg_op = 'UPDATE' and new.status is not distinct from old.status then
      return new;
    end if;
    if new.status = 'driver_waiting' then
      insert into public.trip_tracking_push_state (trip_id, arrived_at)
      values (new.id, now())
      on conflict (trip_id) do update set arrived_at = now();
    end if;
    perform public.send_trip_tracking_push(
      new.id,
      new.status in ('driver_assigned', 'driver_waiting', 'completed', 'cancelled'));
  exception when others then
    null;
  end;
  return new;
end $$;

drop trigger if exists trg_trip_tracking_push_status on public.trips;
create trigger trg_trip_tracking_push_status
after insert or update of status on public.trips
for each row execute function public.trips_tracking_push_status_trigger();

create or replace function public.driver_location_tracking_push_trigger()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_trip_id uuid;
begin
  begin
    select t.id into v_trip_id
      from public.trips t
     where t.driver_id = new.id
       and t.status in ('driver_assigned', 'driver_arriving', 'in_progress')
     order by t.created_at desc
     limit 1;
    if v_trip_id is null then return new; end if;
    if exists (select 1 from public.trip_tracking_push_state s
                where s.trip_id = v_trip_id
                  and s.last_sent_at >= now() - interval '30 seconds') then
      return new;
    end if;
    perform public.send_trip_tracking_push(v_trip_id, false);
  exception when others then
    null;
  end;
  return new;
end $$;

drop trigger if exists trg_driver_location_tracking_push on public.driver_profiles;
create trigger trg_driver_location_tracking_push
after update of latitude, longitude on public.driver_profiles
for each row
when (new.latitude is distinct from old.latitude or new.longitude is distinct from old.longitude)
execute function public.driver_location_tracking_push_trigger();

revoke all on function public.trip_tracking_money(numeric, text) from public, anon, authenticated;
revoke all on function public.trip_tracking_distance_label(numeric) from public, anon, authenticated;
revoke all on function public.trip_tracking_payload(uuid) from public, anon, authenticated;
revoke all on function public.send_trip_tracking_push(uuid, boolean) from public, anon, authenticated;
revoke all on function public.trips_tracking_push_status_trigger() from public, anon, authenticated;
revoke all on function public.driver_location_tracking_push_trigger() from public, anon, authenticated;
