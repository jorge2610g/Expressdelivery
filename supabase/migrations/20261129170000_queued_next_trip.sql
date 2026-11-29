-- Viaje en espera: un conductor que está por dejar a su pasajero puede recibir
-- una oferta de precio fijo que empieza cuando termine el viaje actual.
-- Reglas (ajustables en app_settings):
--   * Solo viajes de precio fijo (asignación uno a uno) y solo si el conductor
--     está en un viaje en curso, a <= queued_dispatch_end_km del destino.
--   * La recogida del pasajero nuevo debe estar a <= queued_dispatch_pickup_km
--     del destino del viaje actual.
--   * Una sola reserva por conductor. Espera máxima queued_dispatch_wait_minutes.
--   * queued_dispatch_mode: 'off' | 'preview' (solo cuentas de Prueba) | 'all'.
-- No crea un segundo viaje activo: la reserva vive en ride_requests y se
-- convierte en viaje normal cuando el conductor completa el viaje actual.
-- Copia de seguridad de las funciones que reemplaza: esquema backup_20261129.
-- Reversión: supabase/rollbacks/20261129170000_queued_next_trip_rollback.sql

alter table public.app_settings
  add column if not exists queued_dispatch_mode text not null default 'preview',
  add column if not exists queued_dispatch_end_km numeric not null default 1.0,
  add column if not exists queued_dispatch_pickup_km numeric not null default 2.0,
  add column if not exists queued_dispatch_wait_minutes integer not null default 10;
alter table public.app_settings
  drop constraint if exists app_settings_queued_dispatch_mode_check;
alter table public.app_settings
  add constraint app_settings_queued_dispatch_mode_check
  check (queued_dispatch_mode in ('off','preview','all'));

alter table public.ride_requests
  add column if not exists queued_driver_id uuid references public.users(id) on delete set null,
  add column if not exists queued_trip_id uuid references public.trips(id) on delete set null,
  add column if not exists queued_at timestamptz;
create index if not exists ride_requests_queued_driver_idx
  on public.ride_requests (queued_driver_id) where queued_driver_id is not null;

alter table public.ride_dispatch_attempts
  add column if not exists queued boolean not null default false;

create or replace function public.queued_dispatch_enabled_v1(p_channel text)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce((
    select case a.queued_dispatch_mode
             when 'all' then true
             when 'preview' then p_channel = 'preview'
             else false end
    from public.app_settings a where a.id = true), false);
$$;

-- Conductores en viaje que están por terminar y pueden tomar esta solicitud.
create or replace function public.queued_dispatch_candidates_v1(p_ride public.ride_requests)
returns table(driver_id uuid, distance_km numeric)
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_end numeric; v_pickup numeric;
begin
  if p_ride.service_mode = 'parcel'
     or p_ride.pickup_latitude is null or p_ride.pickup_longitude is null
     or not public.queued_dispatch_enabled_v1(p_ride.channel) then
    return;
  end if;
  select coalesce(queued_dispatch_end_km, 1), coalesce(queued_dispatch_pickup_km, 2)
    into v_end, v_pickup from public.app_settings where id = true;
  return query
  select dp.id,
         (public.geo_distance_km(dp.latitude, dp.longitude, r1.destination_latitude, r1.destination_longitude)
          + public.geo_distance_km(r1.destination_latitude, r1.destination_longitude,
                                   p_ride.pickup_latitude, p_ride.pickup_longitude))::numeric
  from public.driver_profiles dp
  join public.users u on u.id = dp.id
  join public.trips t on t.driver_id = dp.id and t.status = 'in_progress'
  join public.ride_requests r1 on r1.id = t.ride_request_id
  where dp.approval_status = 'approved'
    and dp.online_status = 'busy'
    and u.account_status = 'active'
    and u.active_mode = 'driver'
    and dp.id <> p_ride.passenger_id
    and dp.zone_id = p_ride.zone_id
    and r1.service_mode <> 'parcel'
    and r1.destination_latitude is not null and r1.destination_longitude is not null
    and dp.latitude is not null and dp.longitude is not null
    and dp.location_updated_at is not null
    and dp.location_updated_at > now() - interval '3 minutes'
    and public.same_operational_scope(dp.id, p_ride.passenger_id)
    and public.driver_subscription_allows_dispatch(dp.id)
    and public.geo_distance_km(dp.latitude, dp.longitude, r1.destination_latitude, r1.destination_longitude) <= v_end
    and public.geo_distance_km(r1.destination_latitude, r1.destination_longitude,
                               p_ride.pickup_latitude, p_ride.pickup_longitude) <= v_pickup
    and not exists (
      select 1 from public.ride_requests q
      where q.queued_driver_id = dp.id and q.status in ('searching','offers_received'));
end;
$$;

-- Libera una reserva y reinicia la búsqueda con una ronda nueva.
create or replace function public.queued_dispatch_release_v1(p_ride_request_id uuid, p_reason text)
returns void
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_ride public.ride_requests%rowtype;
begin
  select * into v_ride from public.ride_requests where id = p_ride_request_id for update;
  if not found or v_ride.queued_driver_id is null then return; end if;
  update public.ride_requests
     set queued_driver_id = null, queued_trip_id = null, queued_at = null,
         dispatch_round = dispatch_round + 1, dispatch_exhausted_at = null,
         dispatch_window_ends_at = now() + interval '180 seconds',
         expires_at = greatest(expires_at, now() + interval '4 minutes'),
         updated_at = now()
   where id = v_ride.id and status in ('searching','offers_received');
  if found then
    insert into public.notifications(user_id, title, body, type)
    values (v_ride.passenger_id, 'Buscamos otro conductor',
            coalesce(nullif(p_reason, ''), 'El conductor ya no puede tomar tu viaje.') || ' Estamos buscando a otro conductor cercano.',
            'ride_request');
  end if;
end;
$$;

create or replace function public.fixed_dispatch_advance_v1(p_ride_request_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_ride public.ride_requests%rowtype; v_seconds integer; v_max numeric; v_next record;
  v_rank integer; v_attempt uuid; v_amount text; v_wait integer; v_trip_status text;
begin
  select * into v_ride from public.ride_requests where id = p_ride_request_id for update;
  if not found or v_ride.dispatch_style <> 'sequential' or v_ride.status not in ('searching','offers_received')
     or v_ride.expires_at is null or v_ride.expires_at <= now() then
    return jsonb_build_object('state','closed');
  end if;
  -- Viaje en espera: el conductor ya aceptó y está terminando otro viaje.
  if v_ride.queued_driver_id is not null then
    select coalesce(queued_dispatch_wait_minutes, 10) into v_wait from public.app_settings where id = true;
    select t.status into v_trip_status from public.trips t where t.id = v_ride.queued_trip_id;
    if v_trip_status is null or v_trip_status in ('completed','cancelled')
       or v_ride.queued_at <= now() - make_interval(mins => v_wait) then
      perform public.queued_dispatch_release_v1(v_ride.id,
        case when v_trip_status is null or v_trip_status in ('completed','cancelled')
             then 'El conductor ya no puede tomar tu viaje.'
             else 'El conductor tardó más de lo esperado.' end);
      select * into v_ride from public.ride_requests where id = p_ride_request_id for update;
      if v_ride.queued_driver_id is not null then return jsonb_build_object('state','queued'); end if;
    else
      return jsonb_build_object('state','queued');
    end if;
  end if;
  update public.ride_dispatch_attempts set status = 'expired', responded_at = now()
   where ride_request_id = v_ride.id and status = 'pending' and expires_at <= now();
  if exists (select 1 from public.ride_dispatch_attempts where ride_request_id = v_ride.id and status = 'pending') then
    return jsonb_build_object('state','waiting');
  end if;
  if v_ride.dispatch_exhausted_at is not null
     or (v_ride.dispatch_window_ends_at is not null and v_ride.dispatch_window_ends_at <= now()) then
    update public.ride_requests set dispatch_exhausted_at = coalesce(dispatch_exhausted_at, now()) where id = v_ride.id;
    if v_ride.dispatch_exhausted_at is not null and v_ride.dispatch_exhausted_at <= now() - interval '30 seconds' then
      update public.ride_requests set status = 'cancelled', cancellation_reason = 'Tiempo de búsqueda vencido', updated_at = now()
       where id = v_ride.id;
      return jsonb_build_object('state','closed');
    end if;
    return jsonb_build_object('state','exhausted');
  end if;
  select greatest(coalesce(fixed_dispatch_seconds, 15), 5), coalesce(max_driver_request_radius_km, 15)
    into v_seconds, v_max from public.app_settings where id = true;
  with free as (
    select c.driver_id, c.distance_km, false as is_queued
      from public.ride_dispatch_candidates(v_ride, 0, v_max) c
     where not exists (select 1 from public.ride_dispatch_attempts a where a.ride_request_id = v_ride.id and a.driver_id = c.driver_id and a.round = v_ride.dispatch_round)
       and not public.driver_has_active_trip(c.driver_id)
       and not exists (select 1 from public.ride_dispatch_attempts a2 where a2.driver_id = c.driver_id and a2.status = 'pending' and a2.expires_at > now())
       and public.fixed_dispatch_vehicle_ok(c.driver_id, v_ride.category)
  ), soon as (
    select c.driver_id, c.distance_km, true as is_queued
      from public.queued_dispatch_candidates_v1(v_ride) c
     where not exists (select 1 from public.ride_dispatch_attempts a where a.ride_request_id = v_ride.id and a.driver_id = c.driver_id and a.round = v_ride.dispatch_round)
       and not exists (select 1 from public.ride_dispatch_attempts a2 where a2.driver_id = c.driver_id and a2.status = 'pending' and a2.expires_at > now())
       and public.fixed_dispatch_vehicle_ok(c.driver_id, v_ride.category)
  ), cands as (
    select * from free union all select * from soon
  ), cfg as (
    select coalesce((select dispatch_priority_enabled from public.driver_level_settings where id), false) as on_,
           coalesce((select dispatch_tolerance_km from public.driver_level_settings where id), 1.0) as tol
  ), near as (select min(distance_km) as d0 from cands)
  select c.driver_id, c.distance_km, c.is_queued into v_next
    from cands c cross join cfg cross join near
   order by case when cfg.on_ and c.distance_km <= near.d0 + cfg.tol then public.driver_level_rank(c.driver_id, v_ride.channel) else 9 end,
            c.distance_km asc
   limit 1;
  if v_next.driver_id is null then
    return jsonb_build_object('state','searching');
  end if;
  select coalesce(max(rank), 0) + 1 into v_rank from public.ride_dispatch_attempts where ride_request_id = v_ride.id;
  insert into public.ride_dispatch_attempts(ride_request_id, driver_id, round, rank, distance_km, expires_at, queued)
  values (v_ride.id, v_next.driver_id, v_ride.dispatch_round, v_rank, v_next.distance_km, now() + make_interval(secs => v_seconds), v_next.is_queued)
  returning id into v_attempt;
  v_amount := trim(to_char(v_ride.proposed_fare, 'FM999999990.00'));
  perform set_config('app.runtime_channel', v_ride.channel, true);
  insert into public.notifications(user_id, title, body, type, metadata)
  values (v_next.driver_id,
    case when v_next.is_queued then 'Viaje en espera' else 'Nueva solicitud de viaje' end,
    case when v_next.is_queued
      then 'Estás por llegar a tu destino. Viaje con precio fijo de ' || public.express_push_currency_label(v_ride.currency) || v_amount || ' que empieza cuando dejes a tu pasajero. Tienes ' || v_seconds || ' segundos para aceptar.'
      else 'Viaje con precio fijo de ' || public.express_push_currency_label(v_ride.currency) || v_amount || '. Tienes ' || v_seconds || ' segundos para aceptar.' end,
    'ride_request',
    jsonb_build_object('ride_request_id', v_ride.id, 'zone_id', v_ride.zone_id, 'mode', 'driver', 'service_mode', v_ride.service_mode, 'deep_link', 'ride_request', 'dispatch_style', 'sequential', 'queued', v_next.is_queued));
  return jsonb_build_object('state','offered','attempt_id',v_attempt,'driver_id',v_next.driver_id,'seconds',v_seconds,'queued',v_next.is_queued);
end; $$;

-- El conductor acepta el viaje en espera: queda reservado, sin crear otro viaje.
create or replace function public.driver_accept_queued_dispatch_v1(p_ride_request_id uuid, p_channel text default 'production')
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_channel text := public.normalize_runtime_channel(p_channel);
  v_ride public.ride_requests%rowtype;
  v_attempt public.ride_dispatch_attempts%rowtype;
  v_trip uuid; v_wait integer; v_name text;
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  select * into v_ride from public.ride_requests where id = p_ride_request_id for update;
  if not found then raise exception 'Solicitud no disponible'; end if;
  if v_ride.channel is distinct from v_channel then raise exception 'Solicitud fuera del entorno seleccionado'; end if;
  if v_ride.dispatch_style <> 'sequential' or v_ride.queued_driver_id is not null
     or v_ride.status not in ('searching','offers_received') or v_ride.expires_at is null or v_ride.expires_at <= now() then
    raise exception 'Solicitud vencida o no disponible';
  end if;
  select * into v_attempt from public.ride_dispatch_attempts a
   where a.ride_request_id = v_ride.id and a.driver_id = v_uid and a.status = 'pending'
     and a.queued = true and a.expires_at > now() for update;
  if not found then raise exception 'Se acabó el tiempo para aceptar este viaje'; end if;
  perform pg_advisory_xact_lock(hashtext('driver_trip:' || v_uid::text));
  if not exists (select 1 from public.queued_dispatch_candidates_v1(v_ride) c where c.driver_id = v_uid) then
    raise exception 'Ya no estás cerca de tu destino para tomar este viaje';
  end if;
  select t.id into v_trip from public.trips t
   where t.driver_id = v_uid and t.status = 'in_progress' order by t.created_at desc limit 1;
  if v_trip is null then raise exception 'No tienes un viaje en curso'; end if;
  select coalesce(queued_dispatch_wait_minutes, 10) into v_wait from public.app_settings where id = true;
  update public.ride_dispatch_attempts set status = 'accepted', responded_at = now() where id = v_attempt.id;
  update public.ride_requests
     set queued_driver_id = v_uid, queued_trip_id = v_trip, queued_at = now(),
         expires_at = greatest(expires_at, now() + make_interval(mins => v_wait + 2)),
         updated_at = now()
   where id = v_ride.id;
  select nullif(trim(u.full_name), '') into v_name from public.users u where u.id = v_uid;
  insert into public.notifications(user_id, title, body, type)
  values
    (v_uid, 'Viaje en espera confirmado', 'Cuando termines el viaje actual, vas directo por tu siguiente pasajero.', 'ride_assigned'),
    (v_ride.passenger_id, 'Conductor asignado', coalesce(v_name, 'Tu conductor') || ' está dejando a otro pasajero y luego va hacia tu ubicación. Puedes cancelar sin costo mientras espera.', 'ride_assigned');
  return v_trip;
end; $$;

-- Oferta pendiente y reserva del conductor (para su pantalla de viaje en curso).
create or replace function public.driver_queued_offer_v1()
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid(); v_offer jsonb; v_queued jsonb;
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  select jsonb_build_object(
           'ride_request_id', r.id, 'proposed_fare', r.proposed_fare, 'currency', r.currency,
           'pickup_address', r.pickup_address, 'destination_address', r.destination_address,
           'route_distance_km', r.route_distance_km, 'pickup_km_from_destination', round(a.distance_km::numeric, 2),
           'passenger_first_name', nullif(split_part(btrim(coalesce(pu.full_name, '')), ' ', 1), ''),
           'expires_at', a.expires_at,
           'seconds_left', greatest(0, ceil(extract(epoch from (a.expires_at - now())))))
    into v_offer
  from public.ride_dispatch_attempts a
  join public.ride_requests r on r.id = a.ride_request_id
  left join public.users pu on pu.id = r.passenger_id
  where a.driver_id = v_uid and a.status = 'pending' and a.queued = true and a.expires_at > now()
    and r.status in ('searching','offers_received') and r.queued_driver_id is null
  order by a.offered_at desc limit 1;
  select jsonb_build_object(
           'ride_request_id', r.id, 'proposed_fare', r.proposed_fare, 'currency', r.currency,
           'pickup_address', r.pickup_address,
           'passenger_first_name', nullif(split_part(btrim(coalesce(pu.full_name, '')), ' ', 1), ''),
           'queued_trip_id', r.queued_trip_id)
    into v_queued
  from public.ride_requests r
  left join public.users pu on pu.id = r.passenger_id
  where r.queued_driver_id = v_uid and r.status in ('searching','offers_received')
  order by r.queued_at desc limit 1;
  return jsonb_build_object('offer', v_offer, 'queued', v_queued, 'server_now', now());
end; $$;

-- Estado de búsqueda del pasajero: añade el bloque «queued».
do $migration$
declare
  v_sql text;
  v_anchor text := '''server_now'', now());';
  v_new text :=
    '''queued'', case when v_ride.queued_driver_id is null then null else (' || chr(10) ||
    '      select jsonb_build_object(''driver_id'', qd.id, ''full_name'', qu.full_name, ''avatar_url'', qu.avatar_url,' || chr(10) ||
    '        ''rating'', qd.rating, ''vehicle_summary'', qd.vehicle_summary,' || chr(10) ||
    '        ''vehicle_color'', (select v.color from public.driver_vehicles v where v.driver_id = qd.id and v.is_active order by v.created_at desc limit 1),' || chr(10) ||
    '        ''vehicle_plate'', (select v.plate from public.driver_vehicles v where v.driver_id = qd.id and v.is_active order by v.created_at desc limit 1),' || chr(10) ||
    '        ''queued_at'', v_ride.queued_at,' || chr(10) ||
    '        ''eta_minutes'', case when qd.latitude is null or r1.destination_latitude is null or v_ride.pickup_latitude is null then null else' || chr(10) ||
    '          greatest(1, ceil((public.geo_distance_km(qd.latitude, qd.longitude, r1.destination_latitude, r1.destination_longitude)' || chr(10) ||
    '            + public.geo_distance_km(r1.destination_latitude, r1.destination_longitude, v_ride.pickup_latitude, v_ride.pickup_longitude)) * 3)) end)' || chr(10) ||
    '      from public.driver_profiles qd' || chr(10) ||
    '      join public.users qu on qu.id = qd.id' || chr(10) ||
    '      left join public.trips qt on qt.id = v_ride.queued_trip_id' || chr(10) ||
    '      left join public.ride_requests r1 on r1.id = qt.ride_request_id' || chr(10) ||
    '      where qd.id = v_ride.queued_driver_id) end,' || chr(10) ||
    '    ' || v_anchor;
begin
  select pg_get_functiondef('public.passenger_fixed_dispatch_state_v1(uuid)'::regprocedure) into v_sql;
  if strpos(v_sql, '''queued'', case') > 0 then return; end if;
  if (length(v_sql) - length(replace(v_sql, v_anchor, ''))) / length(v_anchor) <> 1 then
    raise exception 'passenger_fixed_dispatch_state_v1 changed: review before applying';
  end if;
  execute replace(v_sql, v_anchor, v_new);
end
$migration$;

-- Al terminar o cancelarse el viaje actual: se activa o se libera la reserva.
create or replace function public.promote_queued_trip_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  r public.ride_requests%rowtype;
  v_offer uuid; v_trip uuid; v_pin text; v_name text; v_amount text;
begin
  for r in
    select * from public.ride_requests
     where queued_trip_id = new.id and queued_driver_id is not null
       and status in ('searching','offers_received')
     for update
  loop
    if new.status = 'completed' and r.expires_at > now() then
      perform pg_advisory_xact_lock(hashtext('driver_trip:' || r.queued_driver_id::text));
      perform set_config('app.runtime_channel', r.channel, true);
      perform set_config('app.fixed_dispatch_accept', 'on', true);
      insert into public.driver_offers(ride_request_id, driver_id, channel, proposed_fare, eta_minutes, status, created_at, expires_at)
      values (r.id, r.queued_driver_id, r.channel, r.proposed_fare, null, 'selected', now(), now() + interval '1 minute')
      on conflict (ride_request_id, driver_id) do update set
        status = 'selected', proposed_fare = excluded.proposed_fare, channel = excluded.channel,
        eta_minutes = null, created_at = excluded.created_at, expires_at = excluded.expires_at
      returning id into v_offer;
      update public.ride_requests set status = 'driver_selected', updated_at = now() where id = r.id;
      v_pin := lpad((floor(random() * 10000))::int::text, 4, '0');
      insert into public.trips(ride_request_id, passenger_id, driver_id, status, final_fare, payment_status, boarding_pin)
      values (r.id, r.passenger_id, r.queued_driver_id, 'driver_arriving', r.proposed_fare, 'pending', v_pin)
      returning id into v_trip;
      insert into public.trip_status_history(trip_id, status, changed_by) values (v_trip, 'driver_arriving', r.queued_driver_id);
      update public.driver_profiles set online_status = 'busy', updated_at = now() where id = r.queued_driver_id;
      select nullif(trim(u.full_name), '') into v_name from public.users u where u.id = r.queued_driver_id;
      v_amount := trim(to_char(r.proposed_fare, 'FM999999990.00'));
      insert into public.notifications(user_id, title, body, type)
      values
        (r.queued_driver_id, '¡Viaje confirmado!', 'Ya puedes ir por tu siguiente pasajero. Viaje con precio fijo de ' || public.express_push_currency_label(r.currency) || v_amount || '.', 'ride_assigned'),
        (r.passenger_id, 'Tu conductor va en camino', coalesce(v_name, 'Tu conductor') || ' ya terminó su viaje y va hacia tu ubicación.', 'ride_assigned');
    else
      perform public.queued_dispatch_release_v1(r.id,
        case when new.status = 'completed' then 'Tu viaje ya no está disponible.' else 'El conductor no pudo terminar su viaje actual.' end);
    end if;
  end loop;
  return new;
end; $$;

drop trigger if exists trg_promote_queued_trip on public.trips;
create trigger trg_promote_queued_trip
  after update of status on public.trips
  for each row
  when (new.status in ('completed','cancelled') and old.status is distinct from new.status)
  execute function public.promote_queued_trip_v1();

-- advance_trip pone al conductor «en línea» al completar: si ya tiene el viaje
-- en espera convertido en viaje, debe seguir «ocupado».
do $migration$
declare
  v_sql text;
  v_anchor text := 'online_status=''online'',updated_at=now()';
  v_new text := 'online_status=case when public.driver_has_active_trip(v_driver) then ''busy'' else ''online'' end,updated_at=now()';
begin
  select pg_get_functiondef('public.advance_trip(uuid,text)'::regprocedure) into v_sql;
  if strpos(v_sql, 'driver_has_active_trip(v_driver)') > 0 then return; end if;
  if (length(v_sql) - length(replace(v_sql, v_anchor, ''))) / length(v_anchor) <> 1 then
    raise exception 'advance_trip changed: review before applying';
  end if;
  execute replace(v_sql, v_anchor, v_new);
end
$migration$;

revoke all on function public.queued_dispatch_enabled_v1(text) from public, anon, authenticated;
revoke all on function public.queued_dispatch_candidates_v1(public.ride_requests) from public, anon, authenticated;
revoke all on function public.queued_dispatch_release_v1(uuid, text) from public, anon, authenticated;
revoke all on function public.promote_queued_trip_v1() from public, anon, authenticated;
grant execute on function public.driver_accept_queued_dispatch_v1(uuid, text) to authenticated;
grant execute on function public.driver_queued_offer_v1() to authenticated;
revoke execute on function public.driver_accept_queued_dispatch_v1(uuid, text) from anon, public;
revoke execute on function public.driver_queued_offer_v1() from anon, public;
