-- Viaje programado = reserva (orden del propietario, 2026-12-11).
--
-- Reglas (T = hora del viaje):
--  * T-10 min: la solicitud sale a los conductores, de uno en uno, con precio fijo.
--  * Cuando un conductor acepta queda una RESERVA, no un viaje: el pasajero ve «aceptó tu viaje programado»
--    y el conductor «viaje programado aceptado». El conductor queda ocupado: no recibe ni acepta otras solicitudes.
--  * Hasta T-3 min el conductor puede liberar el viaje: vuelve a buscarse otro conductor y el pasajero no se entera.
--  * T-3 min: la reserva se activa y se crea el viaje real (conductor en camino, PIN, mapa).
--    Desde ahí ya no se puede liberar.
--  * Si nadie acepta, la búsqueda dura de T-10 a T; si nadie acepta, se cancela y se avisa al pasajero.
-- Solo para los viajes cuya zona tiene encendido scheduled_fixed_price_enabled; sin interruptor se mantiene
-- el comportamiento anterior (el conductor que acepta crea el viaje al instante).

alter table public.ride_requests
  add column if not exists reserved_driver_id uuid,
  add column if not exists reserved_at timestamptz;
create index if not exists ride_requests_reserved_driver_idx
  on public.ride_requests(reserved_driver_id) where reserved_driver_id is not null;

-- Un conductor con reserva cuenta como ocupado (no recibe ni acepta otros viajes).
create or replace function public.driver_has_active_trip(p_driver_id uuid)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $function$
  select exists (
    select 1 from public.trips t
    where t.driver_id = p_driver_id and t.status not in ('completed', 'cancelled')
  ) or exists (
    select 1 from public.ride_requests r
    where r.reserved_driver_id = p_driver_id and r.status = 'searching'
  );
$function$;

-- Despacho uno a uno: una solicitud reservada no se vuelve a ofrecer; los programados no usan «en espera».
create or replace function public.fixed_dispatch_advance_v1(p_ride_request_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_ride public.ride_requests%rowtype; v_seconds integer; v_max numeric; v_next record;
  v_rank integer; v_attempt uuid; v_amount text; v_wait integer; v_trip_status text;
begin
  select * into v_ride from public.ride_requests where id = p_ride_request_id for update;
  if not found or v_ride.dispatch_style <> 'sequential' or v_ride.status not in ('searching','offers_received')
     or v_ride.expires_at is null or v_ride.expires_at <= now() then
    return jsonb_build_object('state','closed');
  end if;
  if v_ride.reserved_driver_id is not null then
    return jsonb_build_object('state','reserved');
  end if;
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
     where v_ride.scheduled_for is null
       and not exists (select 1 from public.ride_dispatch_attempts a where a.ride_request_id = v_ride.id and a.driver_id = c.driver_id and a.round = v_ride.dispatch_round)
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
  if not v_next.is_queued then
  insert into public.notifications(user_id, title, body, type, metadata)
  values (v_next.driver_id,
    case when v_ride.scheduled_for is not null then 'Nuevo viaje programado' else 'Nueva solicitud de viaje' end,
    case when v_ride.scheduled_for is not null
      then 'Viaje programado con precio fijo de ' || public.express_push_currency_label(v_ride.currency) || v_amount || '. Tienes ' || v_seconds || ' segundos para aceptar.'
      else 'Viaje con precio fijo de ' || public.express_push_currency_label(v_ride.currency) || v_amount || '. Tienes ' || v_seconds || ' segundos para aceptar.' end,
    'ride_request',
    jsonb_build_object('ride_request_id', v_ride.id, 'zone_id', v_ride.zone_id, 'mode', 'driver', 'service_mode', v_ride.service_mode, 'deep_link', 'ride_request', 'dispatch_style', 'sequential', 'queued', v_next.is_queued));
  end if;
  return jsonb_build_object('state','offered','attempt_id',v_attempt,'driver_id',v_next.driver_id,'seconds',v_seconds,'queued',v_next.is_queued);
end; $function$;

-- Ciclo de 5 s: no cancela por «agotada» una solicitud reservada; avisa al pasajero si un programado se queda sin conductor.
create or replace function public.fixed_dispatch_tick_all_v1()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_id uuid; v_count integer := 0;
begin
  with c as (
    update public.ride_requests set status = 'cancelled', cancellation_reason = 'Tiempo de búsqueda vencido', updated_at = now()
     where dispatch_style = 'sequential' and status in ('searching','offers_received')
       and reserved_driver_id is null
       and dispatch_exhausted_at is not null and dispatch_exhausted_at <= now() - interval '30 seconds'
    returning passenger_id, scheduled_for
  )
  insert into public.notifications(user_id, title, body, type)
  select passenger_id, 'Sin conductor para tu viaje programado',
         'Ningún conductor aceptó tu viaje programado. Puedes pedir un viaje ahora.', 'ride_cancelled'
    from c where scheduled_for is not null;
  update public.ride_dispatch_attempts a set status = 'cancelled', responded_at = now()
   where a.status = 'pending' and exists (select 1 from public.ride_requests r where r.id = a.ride_request_id and r.status not in ('searching','offers_received'));
  for v_id in
    select r.id from public.ride_requests r
    where r.dispatch_style = 'sequential' and r.status in ('searching','offers_received') and r.expires_at > now()
      and r.dispatch_exhausted_at is null
      and r.reserved_driver_id is null
      and (r.scheduled_for is null or r.scheduled_published_at is not null)
      and not exists (select 1 from public.ride_dispatch_attempts a where a.ride_request_id = r.id and a.status = 'pending' and a.expires_at > now())
    order by r.created_at limit 50
  loop
    perform public.fixed_dispatch_advance_v1(v_id);
    v_count := v_count + 1;
  end loop;
  return v_count;
end; $function$;

-- Publicación (cada minuto): el programado busca conductor durante todo el periodo T-10 a T.
create or replace function public.publish_due_scheduled_rides()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  r public.ride_requests%rowtype; v_id uuid; v_lead integer; v_max numeric; v_count integer := 0;
begin
  select least(greatest(coalesce(scheduled_publish_before_minutes, 10), 5), 1440),
         coalesce(max_driver_request_radius_km, 15)
    into v_lead, v_max from public.app_settings where id = true;
  for v_id in
    select id from public.ride_requests
     where status = 'searching' and scheduled_for is not null
       and scheduled_published_at is null and expires_at > now()
       and scheduled_for <= now() + make_interval(mins => v_lead)
     order by scheduled_for
     limit 200
  loop
    update public.ride_requests set scheduled_published_at = now() where id = v_id;
    select * into r from public.ride_requests where id = v_id;
    if r.dispatch_style = 'sequential' then
      update public.ride_requests
         set dispatch_window_ends_at = greatest(scheduled_for, now() + interval '3 minutes'),
             dispatch_exhausted_at = null,
             expires_at = greatest(expires_at, scheduled_for + interval '4 minutes')
       where id = v_id;
      perform public.fixed_dispatch_advance_v1(v_id);
      v_count := v_count + 1;
      continue;
    end if;
    if r.zone_id is null or r.pickup_latitude is null or r.pickup_longitude is null then
      continue;
    end if;
    perform public.notify_ride_candidates(r, 0,
      least(greatest(coalesce(r.dispatch_ring_km, v_max), 1), 100));
    v_count := v_count + 1;
  end loop;
  return v_count;
end $function$;

-- El conductor acepta: antes de T-3 min queda una reserva; después (o sin interruptor) se crea el viaje al instante.
create or replace function public.driver_accept_fixed_dispatch_v1(p_ride_request_id uuid, p_channel text default 'production')
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_channel text := public.normalize_runtime_channel(p_channel);
  v_ride public.ride_requests%rowtype;
  v_attempt public.ride_dispatch_attempts%rowtype;
  v_offer_id uuid; v_trip_id uuid; v_pin text; v_driver_name text; v_amount text;
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  select * into v_ride from public.ride_requests where id = p_ride_request_id for update;
  if not found then raise exception 'Solicitud no disponible'; end if;
  if v_ride.channel is distinct from v_channel then raise exception 'Solicitud fuera del entorno seleccionado'; end if;
  if v_ride.dispatch_style <> 'sequential' then raise exception 'Esta solicitud no es de precio fijo'; end if;
  if v_ride.status not in ('searching','offers_received') or v_ride.expires_at is null or v_ride.expires_at <= now()
     or v_ride.reserved_driver_id is not null then
    raise exception 'Solicitud vencida o no disponible';
  end if;
  select * into v_attempt from public.ride_dispatch_attempts a
   where a.ride_request_id = v_ride.id and a.driver_id = v_uid and a.status = 'pending' and a.expires_at > now() for update;
  if not found then raise exception 'Se acabó el tiempo para aceptar este viaje'; end if;
  if not exists (select 1 from public.driver_profiles dp where dp.id = v_uid and dp.online_status = 'online' and dp.approval_status = 'approved' and dp.zone_id = v_ride.zone_id) then
    raise exception 'Solicitud no disponible para tu estado en línea o tu zona';
  end if;
  perform pg_advisory_xact_lock(hashtext('driver_trip:' || v_uid::text));
  if public.driver_has_active_trip(v_uid) then raise exception 'Tienes un viaje activo. Termínalo antes de aceptar otro.'; end if;
  select nullif(trim(u.full_name), '') into v_driver_name from public.users u where u.id = v_uid;
  perform set_config('app.runtime_channel', v_channel, true);

  -- Reserva: el viaje real se crea 3 minutos antes de la hora.
  if v_ride.scheduled_for is not null
     and v_ride.scheduled_for > now() + interval '3 minutes'
     and public.feature_switch_enabled_v1('scheduled_fixed_price_enabled', v_ride.passenger_id, v_ride.zone_id, v_ride.channel) then
    update public.ride_dispatch_attempts set status = 'accepted', responded_at = now() where id = v_attempt.id;
    update public.ride_requests set reserved_driver_id = v_uid, reserved_at = now(),
           expires_at = greatest(expires_at, scheduled_for + interval '10 minutes'), updated_at = now() where id = v_ride.id;
    update public.driver_profiles set online_status = 'busy', updated_at = now() where id = v_uid;
    insert into public.notifications(user_id, title, body, type)
    values
      (v_uid, 'Viaje programado aceptado', 'Tu viaje comenzará a la hora programada. Hasta entonces no recibirás otras solicitudes. Puedes liberarlo hasta 3 minutos antes.', 'ride_assigned'),
      (v_ride.passenger_id, 'Viaje programado aceptado', coalesce(v_driver_name, 'Un conductor') || ' aceptó tu viaje programado. Comenzará a la hora indicada.', 'ride_assigned');
    return v_ride.id;
  end if;

  perform set_config('app.fixed_dispatch_accept', 'on', true);
  insert into public.driver_offers(ride_request_id, driver_id, channel, proposed_fare, eta_minutes, status, created_at, expires_at)
  values (v_ride.id, v_uid, v_channel, v_ride.proposed_fare, null, 'selected', now(), now() + interval '1 minute')
  on conflict (ride_request_id, driver_id) do update set
    status = 'selected', proposed_fare = excluded.proposed_fare, channel = excluded.channel,
    eta_minutes = null, created_at = excluded.created_at, expires_at = excluded.expires_at
  returning id into v_offer_id;
  update public.ride_dispatch_attempts set status = 'accepted', responded_at = now() where id = v_attempt.id;
  update public.ride_requests set status = 'driver_selected', updated_at = now() where id = v_ride.id;
  v_pin := lpad((floor(random() * 10000))::int::text, 4, '0');
  insert into public.trips(ride_request_id, passenger_id, driver_id, status, final_fare, payment_status, boarding_pin)
  values (v_ride.id, v_ride.passenger_id, v_uid, 'driver_arriving', v_ride.proposed_fare, 'pending', v_pin)
  returning id into v_trip_id;
  insert into public.trip_status_history(trip_id, status, changed_by) values (v_trip_id, 'driver_arriving', v_uid);
  update public.driver_profiles set online_status = 'busy', updated_at = now() where id = v_uid;
  v_amount := trim(to_char(v_ride.proposed_fare, 'FM999999990.00'));
  insert into public.notifications(user_id, title, body, type)
  values
    (v_uid, '¡Viaje confirmado!', 'Viaje con precio fijo de ' || public.express_push_currency_label(v_ride.currency) || v_amount || '. Ya estás en camino al punto de recogida.', 'ride_assigned'),
    (v_ride.passenger_id, 'Conductor confirmado', coalesce(v_driver_name, 'Tu conductor') || ' fue asignado y ya va en camino. Sigue su llegada en el mapa.', 'ride_assigned');
  return v_trip_id;
end; $function$;

-- Activa las reservas que llegaron a T-3 min: se crea el viaje real.
create or replace function public.activate_scheduled_reservations_v1()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  r public.ride_requests%rowtype; v_id uuid; v_count integer := 0;
  v_trip_id uuid; v_pin text; v_driver_name text; v_amount text; v_ok boolean;
begin
  for v_id in
    select id from public.ride_requests
     where status = 'searching' and reserved_driver_id is not null
       and scheduled_for <= now() + interval '3 minutes'
     order by scheduled_for limit 50
  loop
    select * into r from public.ride_requests where id = v_id for update skip locked;
    if not found or r.status <> 'searching' or r.reserved_driver_id is null then continue; end if;
    perform set_config('app.runtime_channel', r.channel, true);
    select exists (select 1 from public.driver_profiles dp
                    where dp.id = r.reserved_driver_id and dp.approval_status = 'approved')
           and not exists (select 1 from public.trips t
                            where t.driver_id = r.reserved_driver_id and t.status not in ('completed','cancelled'))
      into v_ok;
    if not v_ok then
      -- El conductor ya no puede tomarlo: se libera y sigue la búsqueda.
      update public.ride_requests set reserved_driver_id = null, reserved_at = null,
             dispatch_exhausted_at = null,
             dispatch_window_ends_at = greatest(scheduled_for, now() + interval '3 minutes'),
             updated_at = now()
       where id = r.id;
      perform public.fixed_dispatch_advance_v1(r.id);
      continue;
    end if;
    perform set_config('app.fixed_dispatch_accept', 'on', true);
    insert into public.driver_offers(ride_request_id, driver_id, channel, proposed_fare, eta_minutes, status, created_at, expires_at)
    values (r.id, r.reserved_driver_id, r.channel, r.proposed_fare, null, 'selected', now(), now() + interval '1 minute')
    on conflict (ride_request_id, driver_id) do update set
      status = 'selected', proposed_fare = excluded.proposed_fare, channel = excluded.channel,
      eta_minutes = null, created_at = excluded.created_at, expires_at = excluded.expires_at;
    update public.ride_requests set status = 'driver_selected', updated_at = now() where id = r.id;
    v_pin := lpad((floor(random() * 10000))::int::text, 4, '0');
    insert into public.trips(ride_request_id, passenger_id, driver_id, status, final_fare, payment_status, boarding_pin)
    values (r.id, r.passenger_id, r.reserved_driver_id, 'driver_arriving', r.proposed_fare, 'pending', v_pin)
    returning id into v_trip_id;
    insert into public.trip_status_history(trip_id, status, changed_by) values (v_trip_id, 'driver_arriving', r.reserved_driver_id);
    update public.driver_profiles set online_status = 'busy', updated_at = now() where id = r.reserved_driver_id;
    select nullif(trim(u.full_name), '') into v_driver_name from public.users u where u.id = r.reserved_driver_id;
    v_amount := trim(to_char(r.proposed_fare, 'FM999999990.00'));
    insert into public.notifications(user_id, title, body, type)
    values
      (r.reserved_driver_id, 'Tu viaje programado comienza', 'Ve al punto de recogida. Viaje con precio fijo de ' || public.express_push_currency_label(r.currency) || v_amount || '.', 'ride_assigned'),
      (r.passenger_id, 'Tu conductor va en camino', coalesce(v_driver_name, 'Tu conductor') || ' va hacia ti para tu viaje programado. Sigue su llegada en el mapa.', 'ride_assigned');
    v_count := v_count + 1;
  end loop;
  return v_count;
end; $function$;

do $$
begin
  if not exists (select 1 from cron.job where jobname = 'activate-scheduled-reservations') then
    perform cron.schedule('activate-scheduled-reservations', '10 seconds', 'select public.activate_scheduled_reservations_v1()');
  end if;
end $$;

-- El conductor libera la reserva (hasta 3 minutos antes): otro conductor puede tomarla.
create or replace function public.driver_release_scheduled_ride_v1(p_ride_request_id uuid, p_channel text default 'production')
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_channel text := public.normalize_runtime_channel(p_channel);
  r public.ride_requests%rowtype;
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  select * into r from public.ride_requests where id = p_ride_request_id for update;
  if not found or r.channel is distinct from v_channel or r.reserved_driver_id is distinct from v_uid
     or r.status <> 'searching' then
    raise exception 'Este viaje programado ya no está disponible';
  end if;
  if r.scheduled_for <= now() + interval '3 minutes' then
    raise exception 'Ya no puedes liberar el viaje: comienza en menos de 3 minutos';
  end if;
  perform set_config('app.runtime_channel', v_channel, true);
  update public.ride_requests set reserved_driver_id = null, reserved_at = null,
         dispatch_exhausted_at = null,
         dispatch_window_ends_at = greatest(scheduled_for, now() + interval '3 minutes'),
         updated_at = now()
   where id = r.id;
  update public.driver_profiles set online_status = 'online', updated_at = now()
   where id = v_uid and online_status = 'busy'
     and not exists (select 1 from public.trips t where t.driver_id = v_uid and t.status not in ('completed','cancelled'));
  perform public.fixed_dispatch_advance_v1(r.id);
end; $function$;
revoke all on function public.driver_release_scheduled_ride_v1(uuid, text) from public, anon;
grant execute on function public.driver_release_scheduled_ride_v1(uuid, text) to authenticated;

-- Reserva vigente del conductor (para su pantalla de espera).
create or replace function public.driver_scheduled_reservation_v1(p_channel text default 'production')
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_channel text := public.normalize_runtime_channel(p_channel);
  r public.ride_requests%rowtype;
  v_name text;
begin
  if v_uid is null then return null; end if;
  select * into r from public.ride_requests
   where reserved_driver_id = v_uid and status = 'searching' and channel = v_channel
   order by scheduled_for limit 1;
  if not found then return null; end if;
  select nullif(trim(u.full_name), '') into v_name from public.users u where u.id = r.passenger_id;
  return jsonb_build_object(
    'id', r.id, 'scheduled_for', r.scheduled_for,
    'activates_at', r.scheduled_for - interval '3 minutes',
    'pickup_address', r.pickup_address, 'destination_address', r.destination_address,
    'pickup_latitude', r.pickup_latitude, 'pickup_longitude', r.pickup_longitude,
    'destination_latitude', r.destination_latitude, 'destination_longitude', r.destination_longitude,
    'proposed_fare', r.proposed_fare, 'currency', r.currency,
    'payment_method', r.payment_method, 'wallet_apply_amount', r.wallet_apply_amount,
    'category', r.category, 'passenger_name', v_name);
end; $function$;
revoke all on function public.driver_scheduled_reservation_v1(text) from public, anon;
grant execute on function public.driver_scheduled_reservation_v1(text) to authenticated;

-- Si el pasajero cancela (o la solicitud se cierra) con una reserva, el conductor queda libre y se le avisa.
create or replace function public.release_reserved_driver_on_close()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if old.reserved_driver_id is not null and new.status in ('cancelled','expired') then
    update public.driver_profiles set online_status = 'online', updated_at = now()
     where id = old.reserved_driver_id and online_status = 'busy'
       and not exists (select 1 from public.trips t where t.driver_id = old.reserved_driver_id and t.status not in ('completed','cancelled'));
    insert into public.notifications(user_id, title, body, type)
    values (old.reserved_driver_id, 'Viaje programado cancelado', 'El pasajero canceló el viaje programado. Ya puedes recibir otras solicitudes.', 'ride_cancelled');
    new.reserved_driver_id := null;
    new.reserved_at := null;
  end if;
  return new;
end; $function$;
drop trigger if exists zz_release_reserved_driver on public.ride_requests;
create trigger zz_release_reserved_driver
  before update of status on public.ride_requests
  for each row execute function public.release_reserved_driver_on_close();

-- El pasajero ve al conductor que aceptó (nombre, vehículo, calificación) mientras la reserva espera.
create or replace function public.passenger_home_state_v2(p_channel text default 'production')
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid:=auth.uid();
  v_channel text:=public.normalize_runtime_channel(p_channel);
  v_open_ride public.ride_requests%rowtype;
  v_active_trip public.trips%rowtype;
  v_active_delivery public.delivery_requests%rowtype;
  v_driver_id uuid;
  v_counterpart jsonb;
  v_driver_profile jsonb;
  v_offers jsonb:='[]'::jsonb;
  v_saved jsonb:='[]'::jsonb;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;

  update public.driver_offers o
  set status='declined'
  where o.channel=v_channel
    and o.status='pending'
    and exists(
      select 1 from public.ride_requests r
      where r.id=o.ride_request_id
        and r.channel=v_channel
        and r.passenger_id=v_uid
        and r.status in ('searching','offers_received')
        and o.expires_at<=now()
    );

  update public.ride_requests
  set status='cancelled',updated_at=now()
  where passenger_id=v_uid
    and channel=v_channel
    and status in ('searching','offers_received')
    and expires_at<=now()-interval '30 seconds';

  select * into v_active_trip
  from public.trips
  where passenger_id=v_uid
    and not public.is_merchant_courier_ride(ride_request_id)
    and channel=v_channel
    and status not in ('completed','cancelled')
  order by coalesce((select r2.extra_trip from public.ride_requests r2 where r2.id=ride_request_id),false) asc,
    created_at desc limit 1;

  if v_active_trip.id is null then
    select * into v_open_ride
    from public.ride_requests
    where passenger_id=v_uid
      and not merchant_courier
      and channel=v_channel
      and status in ('searching','offers_received')
      and expires_at>now()-interval '30 seconds'
    order by extra_trip asc, created_at desc limit 1;
  end if;

  select * into v_active_delivery
  from public.delivery_requests
  where customer_id=v_uid
    and channel=v_channel
    and status not in ('delivered','cancelled')
  order by created_at desc limit 1;

  if v_open_ride.id is not null then
    select coalesce(
      jsonb_agg(
        to_jsonb(o)||
        jsonb_build_object(
          'driver_profiles',jsonb_build_object(
            'id',dp.id,'rating',dp.rating,
            'completed_trips',dp.completed_trips,
            'vehicle_summary',dp.vehicle_summary,
            'city',dp.city,'approval_status',dp.approval_status,
            'online_status',dp.online_status
          ),
          'driver_user',jsonb_build_object(
            'id',u.id,'full_name',u.full_name,'avatar_url',u.avatar_url
          )
        )
        order by o.created_at asc
      ),
      '[]'::jsonb
    )
    into v_offers
    from public.driver_offers o
    left join public.driver_profiles dp on dp.id=o.driver_id
    left join public.users u on u.id=o.driver_id
    where o.ride_request_id=v_open_ride.id
      and o.channel=v_channel
      and o.status='pending'
      and coalesce(o.expires_at,now()+interval '1 second')>now();
  end if;

  select coalesce(
    jsonb_agg(to_jsonb(sa) order by sa.created_at desc),'[]'::jsonb
  )
  into v_saved
  from public.saved_addresses sa
  where sa.user_id=v_uid;

  v_driver_id:=coalesce(v_active_trip.driver_id,v_active_delivery.courier_id,v_open_ride.reserved_driver_id);

  if v_driver_id is not null then
    select jsonb_build_object(
      'id',u.id,'full_name',u.full_name,'phone',u.phone,
      'avatar_url',u.avatar_url,'active_mode',u.active_mode
    )
    into v_counterpart
    from public.users u where u.id=v_driver_id;

    select jsonb_build_object(
      'id',dp.id,'rating',dp.rating,
      'completed_trips',dp.completed_trips,
      'vehicle_summary',dp.vehicle_summary,
      'city',dp.city,'approval_status',dp.approval_status,
      'online_status',dp.online_status
    )
    into v_driver_profile
    from public.driver_profiles dp where dp.id=v_driver_id;
  end if;

  return jsonb_build_object(
    'open_ride',
      case when v_open_ride.id is null then null else to_jsonb(v_open_ride) end,
    'active_trip',
      case
        when v_active_trip.id is null then null
        else to_jsonb(v_active_trip)||jsonb_build_object(
          'ride_requests',(
            select to_jsonb(r) from public.ride_requests r
            where r.id=v_active_trip.ride_request_id
              and r.channel=v_channel
          )
        )
      end,
    'active_delivery',
      case
        when v_active_delivery.id is null then null
        else to_jsonb(v_active_delivery)
      end,
    'offers',v_offers,
    'saved',v_saved,
    'counterpart',v_counterpart,
    'driver_profile',v_driver_profile
  );
end;
$function$;
