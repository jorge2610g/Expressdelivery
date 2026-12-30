-- Precio fijo con el pasajero a 3 km o más: el conductor confirma antes de aceptar y,
-- si después cancela sin haber llegado, queda 1 día inactivo; a la tercera en 30 días,
-- hasta que un administrador lo active. Vale igual si cancela el pasajero con el motivo
-- «El tiempo de espera es muy largo» (pedido del propietario). Mismo interruptor que el aviso del pasajero
-- (`far_driver_warning_enabled`) y misma lista del panel.
-- Además, reactivar una suspensión de 1 día ya no borra la cuenta: solo la borra
-- reactivar la de la tercera vez (pedido del propietario, vale para los dos).

alter table public.passenger_wait_suspensions
  add column if not exists suspended_role text not null default 'passenger'
  check (suspended_role in ('passenger', 'driver'));
alter table public.passenger_wait_suspensions
  add column if not exists passenger_cancelled boolean not null default false;
create index if not exists passenger_wait_suspensions_driver_idx
  on public.passenger_wait_suspensions (driver_id, created_at desc) where suspended_role = 'driver';

create table if not exists public.driver_far_acks (
  ride_request_id uuid not null,
  driver_id uuid not null,
  zone_id uuid,
  environment text not null check (environment in ('preview','production')),
  distance_km numeric(8,3) not null,
  eta_minutes integer not null,
  created_at timestamptz not null default now(),
  primary key (ride_request_id, driver_id)
);
alter table public.driver_far_acks enable row level security;
revoke all on public.driver_far_acks from public, anon, authenticated;

-- Cuenta de cada papel por separado.
create or replace function public.wait_occurrence_v1(p_user uuid, p_role text)
returns integer
language sql
stable
security definer
set search_path to 'public'
as $function$
  with mine as (
    select s.created_at, s.lifted_at, s.requires_admin from public.passenger_wait_suspensions s
     where s.suspended_role = p_role
       and case p_role when 'driver' then s.driver_id else s.passenger_id end = p_user)
  select count(*)::integer + 1 from mine
   where created_at > greatest(now() - interval '30 days',
     coalesce((select max(l.lifted_at) from mine l where l.requires_admin), '-infinity'::timestamptz))
$function$;
revoke all on function public.wait_occurrence_v1(uuid, text) from public, anon, authenticated;

create or replace function public.passenger_wait_occurrence_v1(p_user uuid)
returns integer
language sql
stable
security definer
set search_path to 'public'
as $function$ select public.wait_occurrence_v1(p_user, 'passenger') $function$;

create or replace function public.wait_block_v1(p_user uuid, p_role text)
returns table(suspended_until timestamptz, requires_admin boolean, environment text)
language sql
stable
security definer
set search_path to 'public'
as $function$
  select s.suspended_until, s.requires_admin, s.environment
    from public.passenger_wait_suspensions s
   where s.suspended_role = p_role
     and case p_role when 'driver' then s.driver_id else s.passenger_id end = p_user
     and s.lifted_at is null
     and (s.requires_admin or s.suspended_until > now())
     and public.feature_switch_enabled_v1('far_driver_warning_enabled', p_user, s.zone_id, s.environment)
   order by s.requires_admin desc, s.suspended_until desc nulls last
   limit 1
$function$;
revoke all on function public.wait_block_v1(uuid, text) from public, anon, authenticated;

create or replace function public.passenger_wait_block_v1(p_user uuid)
returns table(suspended_until timestamptz, requires_admin boolean, environment text)
language sql
stable
security definer
set search_path to 'public'
as $function$ select * from public.wait_block_v1(p_user, 'passenger') $function$;

-- El conductor tocó «Sí, voy a ir» en un precio fijo lejano. La distancia la mide el servidor.
create or replace function public.far_pickup_ack_v1(p_ride_request_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  r public.ride_requests%rowtype;
  v_km numeric;
  v_far boolean;
begin
  if v_uid is null then raise exception 'No autorizado'; end if;
  select * into r from public.ride_requests where id = p_ride_request_id;
  if not found or r.status not in ('searching', 'offers_received')
     or not (r.dispatch_style = 'sequential' or r.pricing_mode = 'fixed') then
    raise exception 'Solicitud no disponible';
  end if;
  select public.geo_distance_km(r.pickup_latitude::numeric, r.pickup_longitude::numeric,
           d.latitude::numeric, d.longitude::numeric)
    into v_km from public.driver_profiles d
   where d.id = v_uid and d.online_status = 'online' and d.approval_status = 'approved';
  v_far := coalesce(round(v_km, 1) >= public.far_driver_threshold_km_v1(), false);
  if v_far and coalesce(public.feature_switch_enabled_v1(
       'far_driver_warning_enabled', v_uid, r.zone_id, r.channel), false) then
    insert into public.driver_far_acks(ride_request_id, driver_id, zone_id, environment, distance_km, eta_minutes)
    values (r.id, v_uid, r.zone_id, r.channel, v_km, public.far_driver_eta_minutes_v1(round(v_km, 1)))
    on conflict (ride_request_id, driver_id) do update
      set zone_id = excluded.zone_id, distance_km = excluded.distance_km,
          eta_minutes = excluded.eta_minutes, created_at = now();
  end if;
  return jsonb_build_object('far', v_far);
end;
$function$;
revoke all on function public.far_pickup_ack_v1(uuid) from public, anon;
grant execute on function public.far_pickup_ack_v1(uuid) to authenticated;

-- ¿Cancelar ahora deja inactivo al conductor? Solo antes de llegar y si aceptó el aviso de ese viaje.
create or replace function public.far_pickup_cancel_rule_v1(p_trip_id uuid, p_status text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  t public.trips%rowtype;
  a public.driver_far_acks%rowtype;
  v_no jsonb := jsonb_build_object('suspends', false);
begin
  if p_status is null or p_status not in ('driver_assigned', 'driver_arriving') then return v_no; end if;
  select * into t from public.trips where id = p_trip_id;
  if not found then return v_no; end if;
  select * into a from public.driver_far_acks k
   where k.ride_request_id = t.ride_request_id and k.driver_id = t.driver_id
     and k.created_at between t.created_at - interval '2 minutes' and t.created_at + interval '1 minute';
  if not found then return v_no; end if;
  if not coalesce(public.feature_switch_enabled_v1(
       'far_driver_warning_enabled', t.driver_id, a.zone_id, a.environment), false) then
    return v_no;
  end if;
  return jsonb_build_object('suspends', true, 'environment', a.environment, 'zone_id', a.zone_id,
    'distance_km', a.distance_km, 'eta_minutes', a.eta_minutes,
    'elapsed_minutes', round(extract(epoch from (now() - t.created_at)) / 60.0, 1));
end;
$function$;
revoke all on function public.far_pickup_cancel_rule_v1(uuid, text) from public, anon, authenticated;

create or replace function public.far_pickup_cancel_notice_v1(p_trip_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare t public.trips%rowtype;
begin
  select * into t from public.trips where id = p_trip_id and driver_id = auth.uid();
  if not found then return jsonb_build_object('suspends', false); end if;
  return jsonb_build_object(
    'suspends', (public.far_pickup_cancel_rule_v1(t.id, t.status)->>'suspends')::boolean,
    'one_day', public.wait_occurrence_v1(t.driver_id, 'driver') < 3);
end;
$function$;
revoke all on function public.far_pickup_cancel_notice_v1(uuid) from public, anon;
grant execute on function public.far_pickup_cancel_notice_v1(uuid) to authenticated;

create or replace function public.my_far_pickup_suspension_v1()
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare b record;
begin
  if auth.uid() is null then raise exception 'No autorizado'; end if;
  select * into b from public.wait_block_v1(auth.uid(), 'driver');
  if not found then
    return jsonb_build_object('suspended', false, 'until', null, 'requires_admin', false);
  end if;
  return jsonb_build_object('suspended', true, 'requires_admin', b.requires_admin,
    'passenger_cancelled', (select s.passenger_cancelled from public.passenger_wait_suspensions s
       where s.suspended_role = 'driver' and s.driver_id = auth.uid() and s.lifted_at is null
       order by s.created_at desc limit 1),
    'until', case when b.requires_admin then null else b.suspended_until end);
end;
$function$;
revoke all on function public.my_far_pickup_suspension_v1() from public, anon;
grant execute on function public.my_far_pickup_suspension_v1() to authenticated;

create or replace function public.driver_far_cancel_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_rule jsonb;
  v_n integer;
begin
  if auth.uid() is distinct from old.driver_id
     and not (auth.uid() is not distinct from old.passenger_id
              and coalesce(new.cancellation_reason, '') = 'El tiempo de espera es muy largo') then
    return null;
  end if;
  begin
    v_rule := public.far_pickup_cancel_rule_v1(old.id, old.status);
    if not coalesce((v_rule->>'suspends')::boolean, false) then return null; end if;
    perform pg_advisory_xact_lock(hashtext('wait_suspension:' || old.driver_id::text));
    v_n := public.wait_occurrence_v1(old.driver_id, 'driver');
    insert into public.passenger_wait_suspensions(suspended_role, passenger_id, trip_id, driver_id, environment,
        zone_id, distance_km, eta_minutes, elapsed_minutes, cancel_reason, occurrence, suspended_until, requires_admin,
        passenger_cancelled)
    values ('driver', old.passenger_id, old.id, old.driver_id, v_rule->>'environment', (v_rule->>'zone_id')::uuid,
        (v_rule->>'distance_km')::numeric, (v_rule->>'eta_minutes')::integer,
        (v_rule->>'elapsed_minutes')::numeric, new.cancellation_reason, v_n,
        case when v_n < 3 then now() + interval '1 day' end, v_n >= 3,
        auth.uid() is distinct from old.driver_id)
    on conflict (trip_id) do nothing;
  exception when others then
    raise warning 'Inactividad por viaje lejano no registrada (viaje %): %', old.id, sqlerrm;
  end;
  return null;
end;
$function$;
revoke all on function public.driver_far_cancel_v1() from public, anon, authenticated;

drop trigger if exists driver_far_cancel on public.trips;
create trigger driver_far_cancel after update of status on public.trips
  for each row when (new.status = 'cancelled' and old.status is distinct from 'cancelled')
  execute function public.driver_far_cancel_v1();

-- Como `block_suspended_driver_online`: al soltar el viaje queda fuera de línea sin romper la cancelación.
create or replace function public.driver_far_online_guard_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare b record;
begin
  if new.online_status is distinct from 'online' or old.online_status is not distinct from 'online' then
    return new;
  end if;
  select * into b from public.wait_block_v1(new.id, 'driver');
  if not found then return new; end if;
  if old.online_status = 'busy' then
    new.online_status := 'offline';
    return new;
  end if;
  if b.requires_admin then
    raise exception 'Tu cuenta está suspendida: se cancelaron varios viajes lejanos que aceptaste. Un administrador va a revisarla.';
  end if;
  raise exception 'Estás inactivo por 1 día: se canceló un viaje lejano que aceptaste.';
end;
$function$;
revoke all on function public.driver_far_online_guard_v1() from public, anon, authenticated;

drop trigger if exists block_far_suspended_driver_online on public.driver_profiles;
create trigger block_far_suspended_driver_online before update of online_status on public.driver_profiles
  for each row execute function public.driver_far_online_guard_v1();

-- Panel: la misma lista trae a pasajeros y conductores.
create or replace function public.admin_wait_suspensions_v1(p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare v_channel text := public.admin_assert_environment(p_channel);
begin
  return (
    select coalesce(jsonb_agg(to_jsonb(x) order by x.active desc, x.created_at desc), '[]'::jsonb)
    from (
      select s.id, s.suspended_role, s.passenger_cancelled, s.passenger_id, p.full_name as passenger_name, p.phone as passenger_phone,
             s.driver_id, d.full_name as driver_name, d.phone as driver_phone,
             s.trip_id, z.name as zone_name, s.distance_km, s.eta_minutes,
             s.elapsed_minutes, s.cancel_reason, s.occurrence, s.created_at, s.suspended_until,
             s.requires_admin,
             (s.lifted_at is null and (s.requires_admin or s.suspended_until > now())
              and public.feature_switch_enabled_v1(
                    'far_driver_warning_enabled', w.id, s.zone_id, s.environment)) as active,
             s.lifted_at, l.full_name as lifted_by_name
        from public.passenger_wait_suspensions s
        cross join lateral (select case s.suspended_role when 'driver' then s.driver_id else s.passenger_id end as id) w
        left join public.users p on p.id = s.passenger_id
        left join public.users d on d.id = s.driver_id
        left join public.users l on l.id = s.lifted_by
        left join public.service_zones z on z.id = s.zone_id
       where s.environment = v_channel
         and (s.created_at > now() - interval '60 days'
              or (s.requires_admin and s.lifted_at is null))
         and public.admin_can('users.view', coalesce(s.zone_id, public.admin_zone_of_user(w.id)))
    ) x
  );
end;
$function$;

create or replace function public.admin_lift_wait_suspension_v1(p_id uuid, p_note text, p_channel text)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_channel text := public.admin_assert_environment(p_channel);
  s public.passenger_wait_suspensions%rowtype;
  v_user uuid;
begin
  select * into s from public.passenger_wait_suspensions where id = p_id and environment = v_channel;
  if not found then raise exception 'Suspensión no encontrada'; end if;
  v_user := case s.suspended_role when 'driver' then s.driver_id else s.passenger_id end;
  perform public.admin_assert_target_environment(v_user, v_channel);
  if not coalesce(public.admin_can('users.suspend',
       coalesce(s.zone_id, public.admin_zone_of_user(v_user))), false) then
    raise exception 'No tienes permiso para esta acción. Pídeselo al administrador.';
  end if;
  update public.passenger_wait_suspensions
     set lifted_at = now(), lifted_by = auth.uid(), lift_note = left(nullif(trim(coalesce(p_note, '')), ''), 500)
   where suspended_role = s.suspended_role
     and case s.suspended_role when 'driver' then driver_id else passenger_id end = v_user
     and environment = v_channel and lifted_at is null
     and (requires_admin or suspended_until > now());
  perform public.admin_log_action('wait_suspension_lifted', 'user', v_user::text,
    jsonb_build_object('environment', v_channel, 'suspension_id', s.id, 'role', s.suspended_role));
end;
$function$;
