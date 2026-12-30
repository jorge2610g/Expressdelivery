-- Aviso de «conductor lejos» (3 km o más) y suspensión del pasajero que acepta esperar y luego
-- cancela. Aprobado por el propietario; maqueta flujo-pasajero/ESPECIFICACION.md.
--  * Interruptor por alcance far_driver_warning_enabled: Prueba encendido, Producción apagado.
--  * 1.ª y 2.ª vez: 1 día. 3.ª o más (en 30 días): hasta que un administrador la levante.
--  * Los minutos salen de viajes reales (3,3 + 2 por km). Nunca de driver_offers.eta_minutes.
--  * En la duda (sin aceptación guardada, sin ubicación fresca del conductor) no se suspende.

-- 1. Interruptor ---------------------------------------------------------------------------------

do $do$
declare
  f text := pg_get_functiondef('public.feature_switch_scoped_keys_v1()'::regprocedure);
  a text := $a$'driver_photo_quality_enabled',$a$;
begin
  if position('far_driver_warning_enabled' in f) > 0 then return; end if;
  if length(f) - length(replace(f, a, '')) <> length(a) then raise exception 'feature_switch_scoped_keys_v1 cambió'; end if;
  execute replace(f, a, a || $n$
    'far_driver_warning_enabled',$n$);
end $do$;

insert into public.feature_switch_scopes(switch_key, environment, enabled)
values ('far_driver_warning_enabled', 'preview', true), ('far_driver_warning_enabled', 'production', false)
on conflict do nothing;

-- 2. Constantes ----------------------------------------------------------------------------------

create or replace function public.far_driver_threshold_km_v1() returns numeric
language sql immutable as $$ select 3::numeric $$;

create or replace function public.far_driver_eta_minutes_v1(p_km numeric) returns integer
language sql immutable as $$ select round(3.3 + 2 * p_km)::integer $$;

-- 3. Tablas (solo se leen y escriben por RPC) ----------------------------------------------------

create table if not exists public.passenger_wait_acks (
  ride_request_id uuid not null,
  driver_id uuid not null,
  offer_id uuid not null,
  passenger_id uuid not null,
  zone_id uuid,
  environment text not null check (environment in ('preview','production')),
  distance_km numeric(8,3) not null,
  eta_minutes integer not null,
  created_at timestamptz not null default now(),
  unique (ride_request_id, driver_id)
);
alter table public.passenger_wait_acks enable row level security;
revoke all on public.passenger_wait_acks from public, anon, authenticated;

create table if not exists public.passenger_wait_suspensions (
  id uuid primary key default gen_random_uuid(),
  passenger_id uuid not null,
  trip_id uuid not null unique,
  driver_id uuid not null,
  environment text not null check (environment in ('preview','production')),
  zone_id uuid,
  distance_km numeric(8,3) not null,
  eta_minutes integer not null,
  elapsed_minutes numeric(8,1) not null,
  cancel_reason text,
  occurrence integer not null,
  created_at timestamptz not null default now(),
  suspended_until timestamptz,
  requires_admin boolean not null default false,
  lifted_at timestamptz,
  lifted_by uuid,
  lift_note text
);
create index if not exists passenger_wait_suspensions_passenger_idx
  on public.passenger_wait_suspensions (passenger_id, created_at desc);
alter table public.passenger_wait_suspensions enable row level security;
revoke all on public.passenger_wait_suspensions from public, anon, authenticated;

-- 4. Regla única: la usan el aviso antes de cancelar y el disparador ------------------------------

-- p_status es el estado del viaje ANTES de cancelar (en el disparador, OLD).
create or replace function public.far_driver_cancel_rule_v1(p_trip_id uuid, p_status text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  t public.trips%rowtype;
  r public.ride_requests%rowtype;
  a public.passenger_wait_acks%rowtype;
  v_zone uuid;
  v_elapsed numeric;
  v_km numeric;
  v_seen timestamptz;
  v_no jsonb := jsonb_build_object('suspends', false);
begin
  if p_status is null or p_status not in ('driver_assigned', 'driver_arriving') then return v_no; end if;
  select * into t from public.trips where id = p_trip_id;
  if not found then return v_no; end if;
  select * into r from public.ride_requests where id = t.ride_request_id;
  if not found then return v_no; end if;
  -- La aceptación es la de justo antes de este viaje, no una de una búsqueda anterior.
  select * into a from public.passenger_wait_acks k
   where k.ride_request_id = t.ride_request_id and k.driver_id = t.driver_id
     and k.passenger_id = t.passenger_id
     and k.created_at between t.created_at - interval '2 minutes' and t.created_at + interval '1 minute';
  if not found then return v_no; end if;
  v_zone := coalesce(a.zone_id, r.zone_id);
  if not coalesce(public.feature_switch_enabled_v1(
       'far_driver_warning_enabled', t.passenger_id, v_zone, a.environment), false) then
    return v_no;
  end if;
  v_elapsed := extract(epoch from (now() - t.created_at)) / 60.0;
  if v_elapsed > a.eta_minutes + 3 then return v_no; end if;
  if v_elapsed >= 4 then
    select public.geo_distance_km(r.pickup_latitude::numeric, r.pickup_longitude::numeric,
             d.latitude::numeric, d.longitude::numeric), d.location_updated_at
      into v_km, v_seen
      from public.driver_profiles d where d.id = t.driver_id;
    if v_km is null or v_seen is null or v_seen <= now() - interval '3 minutes'
       or a.distance_km - v_km < 0.3 then
      return v_no;
    end if;
  end if;
  return jsonb_build_object('suspends', true, 'driver_id', t.driver_id, 'passenger_id', t.passenger_id,
    'environment', a.environment, 'zone_id', v_zone, 'distance_km', a.distance_km,
    'eta_minutes', a.eta_minutes, 'elapsed_minutes', round(v_elapsed, 1));
end;
$function$;
revoke all on function public.far_driver_cancel_rule_v1(uuid, text) from public, anon, authenticated;

-- Suspensión vigente. Con el interruptor apagado no queda ninguna.
create or replace function public.passenger_wait_occurrence_v1(p_user uuid)
returns integer
language sql
stable
security definer
set search_path to 'public'
as $function$
  select count(*)::integer + 1 from public.passenger_wait_suspensions s
   where s.passenger_id = p_user
     and s.created_at > greatest(now() - interval '30 days',
       coalesce((select max(l.lifted_at) from public.passenger_wait_suspensions l where l.passenger_id = p_user),
         '-infinity'::timestamptz))
$function$;
revoke all on function public.passenger_wait_occurrence_v1(uuid) from public, anon, authenticated;

create or replace function public.passenger_wait_block_v1(p_user uuid)
returns table(suspended_until timestamptz, requires_admin boolean, environment text)
language sql
stable
security definer
set search_path to 'public'
as $function$
  select s.suspended_until, s.requires_admin, s.environment
    from public.passenger_wait_suspensions s
   where s.passenger_id = p_user and s.lifted_at is null
     and (s.requires_admin or s.suspended_until > now())
     and public.feature_switch_enabled_v1('far_driver_warning_enabled', s.passenger_id, s.zone_id, s.environment)
   order by s.requires_admin desc, s.suspended_until desc nulls last
   limit 1
$function$;
revoke all on function public.passenger_wait_block_v1(uuid) from public, anon, authenticated;

-- 5. RPC del pasajero ----------------------------------------------------------------------------

create or replace function public.far_driver_offer_ack_v1(p_offer_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  o public.driver_offers%rowtype;
  r public.ride_requests%rowtype;
  v_km numeric;
  v_zone uuid;
  v_far boolean;
begin
  if v_uid is null then raise exception 'No autorizado'; end if;
  select * into o from public.driver_offers where id = p_offer_id;
  if not found then raise exception 'La oferta ya no está disponible'; end if;
  select * into r from public.ride_requests where id = o.ride_request_id and passenger_id = v_uid;
  if not found then raise exception 'No autorizado'; end if;
  if o.status <> 'pending' or coalesce(o.expires_at, now() + interval '1 second') <= now()
     or r.status not in ('searching', 'offers_received') then
    raise exception 'La oferta ya no está disponible';
  end if;
  select public.geo_distance_km(r.pickup_latitude::numeric, r.pickup_longitude::numeric,
           d.latitude::numeric, d.longitude::numeric)
    into v_km from public.driver_profiles d where d.id = o.driver_id;
  if v_km is null then
    return jsonb_build_object('far', false, 'distance_km', null, 'eta_minutes', null);
  end if;
  -- Mismo redondeo que la distancia que ve el pasajero en la oferta.
  v_far := round(v_km, 1) >= public.far_driver_threshold_km_v1();
  v_zone := coalesce(r.zone_id,
    public.service_zone_id_for_point(r.pickup_latitude::numeric, r.pickup_longitude::numeric));
  if v_far and coalesce(public.feature_switch_enabled_v1(
       'far_driver_warning_enabled', v_uid, v_zone, r.channel), false) then
    insert into public.passenger_wait_acks(ride_request_id, driver_id, offer_id, passenger_id,
        zone_id, environment, distance_km, eta_minutes, created_at)
    values (r.id, o.driver_id, o.id, v_uid, v_zone, r.channel, v_km,
        public.far_driver_eta_minutes_v1(round(v_km, 1)), now())
    on conflict (ride_request_id, driver_id) do update
      set offer_id = excluded.offer_id, zone_id = excluded.zone_id, distance_km = excluded.distance_km,
          eta_minutes = excluded.eta_minutes, created_at = excluded.created_at;
  end if;
  return jsonb_build_object('far', v_far, 'distance_km', round(v_km, 1),
    'eta_minutes', public.far_driver_eta_minutes_v1(round(v_km, 1)));
end;
$function$;
revoke all on function public.far_driver_offer_ack_v1(uuid) from public, anon;
grant execute on function public.far_driver_offer_ack_v1(uuid) to authenticated;

create or replace function public.far_driver_cancel_notice_v1(p_trip_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  t public.trips%rowtype;
  v_rule jsonb;
begin
  select * into t from public.trips where id = p_trip_id and passenger_id = auth.uid();
  if not found then return jsonb_build_object('suspends', false); end if;
  v_rule := public.far_driver_cancel_rule_v1(t.id, t.status);
  return jsonb_build_object(
    'suspends', (v_rule->>'suspends')::boolean,
    'driver_name', (select u.full_name from public.users u where u.id = t.driver_id),
    'eta_minutes', (v_rule->>'eta_minutes')::integer,
    -- Falso cuando ya no sería de 1 día: la ventana no promete una duración que no se cumplirá.
    'one_day', public.passenger_wait_occurrence_v1(t.passenger_id) < 3);
end;
$function$;
revoke all on function public.far_driver_cancel_notice_v1(uuid) from public, anon;
grant execute on function public.far_driver_cancel_notice_v1(uuid) to authenticated;

-- «busy»: hay un viaje, envío o pedido abierto y la app no debe taparlo.
create or replace function public.my_wait_suspension_v1()
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  b record;
begin
  if v_uid is null then raise exception 'No autorizado'; end if;
  select * into b from public.passenger_wait_block_v1(v_uid);
  if not found then
    return jsonb_build_object('suspended', false, 'until', null, 'requires_admin', false);
  end if;
  return jsonb_build_object('suspended', true,
    'until', case when b.requires_admin then null else b.suspended_until end,
    'requires_admin', b.requires_admin,
    'busy',
      exists(select 1 from public.trips t where t.passenger_id = v_uid
              and t.status in ('driver_assigned', 'driver_arriving', 'driver_waiting', 'in_progress'))
      or exists(select 1 from public.ride_requests r where r.passenger_id = v_uid
              and r.status in ('searching', 'offers_received', 'driver_selected')
              and (r.expires_at > now() or r.scheduled_for > now()))
      or exists(select 1 from public.delivery_requests d where d.customer_id = v_uid
              and d.status not in ('delivered', 'cancelled'))
      or exists(select 1 from public.marketplace_orders m where m.customer_id = v_uid
              and m.status not in ('delivered', 'cancelled') and m.created_at > now() - interval '2 days'));
end;
$function$;
revoke all on function public.my_wait_suspension_v1() from public, anon;
grant execute on function public.my_wait_suspension_v1() to authenticated;

-- 6. Disparador al cancelar ----------------------------------------------------------------------

create or replace function public.passenger_wait_cancel_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_rule jsonb;
  v_n integer;
begin
  -- Solo si cancela el propio pasajero: ni soporte, ni el conductor, ni tareas automáticas.
  if auth.uid() is distinct from old.passenger_id then return null; end if;
  begin
    v_rule := public.far_driver_cancel_rule_v1(old.id, old.status);
    if not coalesce((v_rule->>'suspends')::boolean, false) then return null; end if;
    perform pg_advisory_xact_lock(hashtext('wait_suspension:' || old.passenger_id::text));
    v_n := public.passenger_wait_occurrence_v1(old.passenger_id);
    insert into public.passenger_wait_suspensions(passenger_id, trip_id, driver_id, environment, zone_id,
        distance_km, eta_minutes, elapsed_minutes, cancel_reason, occurrence, suspended_until, requires_admin)
    values (old.passenger_id, old.id, old.driver_id, v_rule->>'environment', (v_rule->>'zone_id')::uuid,
        (v_rule->>'distance_km')::numeric, (v_rule->>'eta_minutes')::integer,
        (v_rule->>'elapsed_minutes')::numeric, new.cancellation_reason, v_n,
        case when v_n < 3 then now() + interval '1 day' end, v_n >= 3)
    on conflict (trip_id) do nothing;
  exception when others then
    raise warning 'Suspensión por espera no registrada (viaje %): %', old.id, sqlerrm;
  end;
  return null;
end;
$function$;
revoke all on function public.passenger_wait_cancel_v1() from public, anon, authenticated;

drop trigger if exists passenger_wait_cancel on public.trips;
create trigger passenger_wait_cancel after update of status on public.trips
  for each row when (new.status = 'cancelled' and old.status is distinct from 'cancelled')
  execute function public.passenger_wait_cancel_v1();

-- 7. Guardas: suspendido no puede pedir ----------------------------------------------------------

create or replace function public.passenger_wait_guard_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_row jsonb := to_jsonb(new);
  v_user uuid := coalesce(v_row->>'passenger_id', v_row->>'customer_id')::uuid;
  b record;
begin
  -- Copias canceladas de soporte, envíos de un local y lo que registra otra persona no se tocan.
  if v_row->>'status' = 'cancelled' or coalesce((v_row->>'merchant_courier')::boolean, false)
     or (auth.uid() is not null and auth.uid() <> v_user) then
    return new;
  end if;
  select * into b from public.passenger_wait_block_v1(v_user);
  if not found then return new; end if;
  if b.requires_admin then
    raise exception 'Tu cuenta está suspendida: cancelaste varios viajes después de aceptar esperar al conductor. Un administrador va a revisarla.';
  end if;
  raise exception 'Tu cuenta está suspendida por 1 día: cancelaste un viaje después de aceptar esperar al conductor.';
end;
$function$;
revoke all on function public.passenger_wait_guard_v1() from public, anon, authenticated;

drop trigger if exists a0_passenger_wait_guard on public.ride_requests;
create trigger a0_passenger_wait_guard before insert on public.ride_requests
  for each row execute function public.passenger_wait_guard_v1();
drop trigger if exists a0_passenger_wait_guard on public.marketplace_orders;
create trigger a0_passenger_wait_guard before insert on public.marketplace_orders
  for each row execute function public.passenger_wait_guard_v1();

-- 8. RPC del panel -------------------------------------------------------------------------------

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
      select s.id, s.passenger_id, p.full_name as passenger_name, p.phone as passenger_phone,
             d.full_name as driver_name, s.trip_id, z.name as zone_name, s.distance_km, s.eta_minutes,
             s.elapsed_minutes, s.cancel_reason, s.occurrence, s.created_at, s.suspended_until,
             s.requires_admin,
             (s.lifted_at is null and (s.requires_admin or s.suspended_until > now())
              and public.feature_switch_enabled_v1(
                    'far_driver_warning_enabled', s.passenger_id, s.zone_id, s.environment)) as active,
             s.lifted_at, l.full_name as lifted_by_name
        from public.passenger_wait_suspensions s
        left join public.users p on p.id = s.passenger_id
        left join public.users d on d.id = s.driver_id
        left join public.users l on l.id = s.lifted_by
        left join public.service_zones z on z.id = s.zone_id
       where s.environment = v_channel
         and (s.created_at > now() - interval '60 days'
              or (s.requires_admin and s.lifted_at is null))
         and public.admin_can('users.view', coalesce(s.zone_id, public.admin_zone_of_user(s.passenger_id)))
    ) x
  );
end;
$function$;
revoke all on function public.admin_wait_suspensions_v1(text) from public, anon;
grant execute on function public.admin_wait_suspensions_v1(text) to authenticated;

create or replace function public.admin_lift_wait_suspension_v1(p_id uuid, p_note text, p_channel text)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_channel text := public.admin_assert_environment(p_channel);
  s public.passenger_wait_suspensions%rowtype;
begin
  select * into s from public.passenger_wait_suspensions where id = p_id and environment = v_channel;
  if not found then raise exception 'Suspensión no encontrada'; end if;
  perform public.admin_assert_target_environment(s.passenger_id, v_channel);
  if not coalesce(public.admin_can('users.suspend',
       coalesce(s.zone_id, public.admin_zone_of_user(s.passenger_id))), false) then
    raise exception 'No tienes permiso para esta acción. Pídeselo al administrador.';
  end if;
  update public.passenger_wait_suspensions
     set lifted_at = now(), lifted_by = auth.uid(), lift_note = left(nullif(trim(coalesce(p_note, '')), ''), 500)
   where passenger_id = s.passenger_id and environment = v_channel and lifted_at is null
     and (requires_admin or suspended_until > now());
  perform public.admin_log_action('wait_suspension_lifted', 'user', s.passenger_id::text,
    jsonb_build_object('environment', v_channel, 'suspension_id', s.id));
end;
$function$;
revoke all on function public.admin_lift_wait_suspension_v1(uuid, text, text) from public, anon;
grant execute on function public.admin_lift_wait_suspension_v1(uuid, text, text) to authenticated;
