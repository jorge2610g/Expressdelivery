-- «Mapa del viaje» en la ficha de viajes terminados y cancelados del panel.
-- 1) La ubicación del teléfono del pasajero al pedir (ya se mandaba solo para comprobar la
--    distancia y se borraba) se guarda 90 días en una tabla aparte. No va en `ride_requests`
--    porque los conductores pueden leer esa fila. Ningún usuario de la app lee esta tabla.
-- 2) `admin_service_track_v1` entrega al panel el recorrido del conductor y ese punto.

create table if not exists public.ride_request_device_points (
  ride_request_id uuid primary key,
  passenger_id uuid not null references public.users(id) on delete cascade,
  latitude numeric not null check (latitude between -90 and 90),
  longitude numeric not null check (longitude between -180 and 180),
  created_at timestamptz not null default now()
);
create index if not exists ride_request_device_points_created_idx on public.ride_request_device_points (created_at);
create index if not exists ride_request_device_points_passenger_idx on public.ride_request_device_points (passenger_id);
alter table public.ride_request_device_points enable row level security;
revoke all on table public.ride_request_device_points from public, anon, authenticated;
grant select, insert, delete on table public.ride_request_device_points to service_role;

create or replace function public.ride_pickup_near_guard_v1()
returns trigger language plpgsql security definer set search_path=public as $f$
begin
  if new.pickup_point_kind in ('corner','mid_block','manual')
     and new.scheduled_for is null
     and coalesce(new.service_mode,'taxi')<>'parcel'
     and public.geo_distance_km(
       new.pickup_device_latitude::numeric, new.pickup_device_longitude::numeric,
       new.pickup_latitude::numeric, new.pickup_longitude::numeric) > 0.25 then
    raise exception 'El punto de recogida está muy lejos de ti. Elige uno más cerca.';
  end if;
  if new.pickup_device_latitude is not null and new.pickup_device_longitude is not null then
    -- Guardar el punto nunca puede impedir un pedido.
    begin
      insert into public.ride_request_device_points (ride_request_id, passenger_id, latitude, longitude)
      values (new.id, new.passenger_id, new.pickup_device_latitude, new.pickup_device_longitude)
      on conflict (ride_request_id) do nothing;
    exception when others then null;
    end;
  end if;
  new.pickup_device_latitude:=null;
  new.pickup_device_longitude:=null;
  return new;
end $f$;
revoke all on function public.ride_pickup_near_guard_v1() from public, anon, authenticated;

select cron.schedule('ride-request-device-points-retention', '23 3 * * *',
  $$delete from public.ride_request_device_points where created_at < now() - interval '90 days'$$)
where not exists (select 1 from cron.job where jobname = 'ride-request-device-points-retention');

-- Mismos permisos que la ficha (`admin_service_detail_v1`): entorno, ciudad y fila visible.
create or replace function public.admin_service_track_v1(p_channel text, p_id uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $f$
declare
  v_channel text := public.admin_assert_environment(p_channel);
  l record; r jsonb; t public.trips; v_path jsonb := '[]'; v_end timestamptz; v_by uuid; v_role text; v_device jsonb;
begin
  select * into l from public.admin_service_locate_v1(p_id);
  if l.channel is distinct from v_channel then raise exception 'Pertenece a otro entorno'; end if;
  perform public.admin_effective_zone_id(l.zone);
  select s.row_data into r from public.admin_service_rows_v1(v_channel, l.zone, now(), now(), l.id) s
   where s.row_data->>'kind' = l.kind;
  if r is null then raise exception 'No autorizado'; end if;
  if l.kind <> 'ride' then return jsonb_build_object('path', v_path); end if;

  select jsonb_build_object('lat', p.latitude, 'lng', p.longitude) into v_device
    from public.ride_request_device_points p where p.ride_request_id = l.id;
  select * into t from public.trips where id = (r->>'trip_id')::uuid;
  if t.id is null then return jsonb_build_object('path', v_path, 'device', v_device); end if;

  select h.created_at, h.changed_by into v_end, v_by from public.trip_status_history h
   where h.trip_id = t.id and h.status = t.status and t.status in ('completed','cancelled')
   order by h.created_at desc limit 1;
  v_role := case when v_by is null then null when v_by = t.driver_id then 'driver'
    when v_by = t.passenger_id then 'customer' else 'admin' end;
  -- Solo el conductor actual: si el viaje se reasignó, el recorrido del anterior no se mezcla.
  select coalesce(jsonb_agg(jsonb_build_array(p.latitude, p.longitude,
      case when p.trip_status in ('driver_assigned','driver_arriving','driver_waiting','passenger_on_way') then 0 else 1 end,
      extract(epoch from p.recorded_at)::bigint) order by p.recorded_at, p.id), '[]') into v_path
    from public.trip_location_points p where p.trip_id = t.id and p.driver_id = t.driver_id;
  return jsonb_build_object('path', v_path, 'device', v_device, 'ended_by', v_role, 'ended_at', v_end,
    'accepted_at', t.created_at,
    'started_at', (select min(h.created_at) from public.trip_status_history h where h.trip_id = t.id and h.status = 'in_progress'));
end $f$;
revoke all on function public.admin_service_track_v1(text, uuid) from public, anon;
grant execute on function public.admin_service_track_v1(text, uuid) to authenticated, service_role;
