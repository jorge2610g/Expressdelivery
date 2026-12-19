-- Pedidos de restaurante: mismo flujo de contacto que un viaje de taxi, con otros datos.
-- (1) Llamada por internet (ZEGO) y llamada normal entre cliente y repartidor de un
--     delivery_requests activo (accepted / picked_up / in_transit con repartidor asignado).
-- (2) Nombre del repartidor (full_name) en driver_profile_for_viewer, solo para quien tiene
--     un envío o viaje activo con ese conductor.
-- La ubicacion en vivo ya la cubre can_read_driver_profile (cliente de un delivery_requests
-- no entregado ni cancelado): no se amplia.

-- 1) Registro de llamadas: una llamada puede ser de un viaje o de un envio/pedido.
alter table public.private_voice_calls alter column trip_id drop not null;
alter table public.private_voice_calls
  add column if not exists delivery_id uuid references public.delivery_requests(id) on delete cascade;
do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'private_voice_calls_trip_or_delivery_check'
  ) then
    alter table public.private_voice_calls
      add constraint private_voice_calls_trip_or_delivery_check
      check (trip_id is not null or delivery_id is not null);
  end if;
end $$;
create index if not exists private_voice_calls_delivery_id_idx
  on public.private_voice_calls(delivery_id, initiated_at desc)
  where delivery_id is not null;

-- 2) Ruta de la llamada: acepta tambien un envio/pedido activo entre cliente y repartidor.
create or replace function public.call_route_for_counterpart(p_counterpart_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_me public.user_call_preferences%rowtype;
  v_other public.user_call_preferences%rowtype;
  v_has_trip boolean;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;

  select exists (
    select 1 from public.trips t
    where t.status not in ('completed','cancelled')
      and (
        (t.passenger_id = v_uid and t.driver_id = p_counterpart_id)
        or (t.driver_id = v_uid and t.passenger_id = p_counterpart_id)
      )
  ) or exists (
    select 1 from public.delivery_requests d
    where d.status not in ('delivered','cancelled')
      and d.courier_id is not null
      and (
        (d.customer_id = v_uid and d.courier_id = p_counterpart_id)
        or (d.courier_id = v_uid and d.customer_id = p_counterpart_id)
      )
  ) into v_has_trip;
  if not v_has_trip then
    raise exception 'No hay un viaje activo con esta persona';
  end if;

  -- Interruptor por alcance de llamadas por internet (ZEGO). Apagado: solo el telefono normal.
  if not public.feature_switch_enabled_v1('zego_calls_enabled', v_uid) then
    return jsonb_build_object('route', 'phone', 'reason', 'internet_calls_disabled');
  end if;

  select * into v_me from public.user_call_preferences where user_id = v_uid;
  select * into v_other from public.user_call_preferences where user_id = p_counterpart_id;

  if coalesce(v_other.app_foreground, false)
     and v_other.app_seen_at > now() - interval '90 seconds' then
    return jsonb_build_object('route', 'internet');
  end if;

  if coalesce(v_me.overlay_enabled, false) and coalesce(v_other.overlay_enabled, false) then
    return jsonb_build_object('route', 'internet', 'background', true);
  end if;

  return jsonb_build_object('route', 'unavailable', 'reason', 'counterpart_away');
end;
$function$;

-- 3) Numero del otro participante de un envio/pedido activo (cliente <-> repartidor).
-- Solo lo recibe un participante y solo mientras el servicio esta activo.
create or replace function public.delivery_counterpart_phone(p_delivery_id uuid)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_delivery public.delivery_requests%rowtype;
  v_other uuid;
  v_name text;
  v_phone text;
begin
  if v_uid is null then raise exception 'No autorizado'; end if;
  select * into v_delivery from public.delivery_requests where id = p_delivery_id;
  if not found then raise exception 'Envío no encontrado'; end if;
  if v_uid = v_delivery.customer_id then
    v_other := v_delivery.courier_id;
  elsif v_uid = v_delivery.courier_id then
    v_other := v_delivery.customer_id;
  else
    raise exception 'No eres participante de este envío';
  end if;
  if v_other is null or v_delivery.status in ('delivered','cancelled','pending') then
    raise exception 'El envío no está activo';
  end if;
  select u.full_name, u.phone into v_name, v_phone from public.users u where u.id = v_other;
  return jsonb_build_object(
    'name', coalesce(v_name, ''),
    'phone', nullif(trim(coalesce(v_phone, '')), '')
  );
end;
$$;

revoke all on function public.delivery_counterpart_phone(uuid) from public, anon;
grant execute on function public.delivery_counterpart_phone(uuid) to authenticated;

-- 4) driver_profile_for_viewer: agrega full_name solo con un envio o viaje activo con ese conductor.
CREATE OR REPLACE FUNCTION public.driver_profile_for_viewer(p_driver_id uuid) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public' AS $function$
declare v_uid uuid:=auth.uid(); v_allowed boolean:=false; v_live boolean:=false; v_row public.driver_profiles%rowtype; v_name boolean:=false;
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  v_live:=public.can_read_driver_profile(v_uid,p_driver_id);
  v_allowed:=v_live
    or exists(select 1 from public.trips t where t.driver_id=p_driver_id and t.passenger_id=v_uid)
    or exists(select 1 from public.delivery_requests d where d.courier_id=p_driver_id and d.customer_id=v_uid)
    or exists(select 1 from public.driver_offers o join public.ride_requests r on r.id=o.ride_request_id where o.driver_id=p_driver_id and r.passenger_id=v_uid);
  if not v_allowed then return null; end if;
  v_name:=exists(select 1 from public.trips t where t.driver_id=p_driver_id and t.passenger_id=v_uid and t.status not in ('completed','cancelled'))
    or exists(select 1 from public.delivery_requests d where d.courier_id=p_driver_id and d.customer_id=v_uid and d.status not in ('delivered','cancelled'));
  select * into v_row from public.driver_profiles where id=p_driver_id limit 1;
  if not found then return null; end if;
  return jsonb_build_object(
    'driver_level', (select case when s.enabled and s.passenger_badge_enabled then nullif(public.driver_level_for_list(v_row.id, coalesce((select b.environment from public.account_runtime_bindings b where b.user_id = v_row.id limit 1), 'production')), 'inicio') else null end from public.driver_level_settings s where s.id), 'id',v_row.id,'rating',v_row.rating,
    'full_name',case when v_name then (select nullif(trim(coalesce(u.full_name,'')),'') from public.users u where u.id=v_row.id) else null end,
    'completed_trips',v_row.completed_trips,'vehicle_summary',v_row.vehicle_summary,'city',v_row.city,'approval_status',v_row.approval_status,
    'profile_photo_path',case when public.can_view_driver_profile_photo(v_row.id,v_row.profile_photo_path) then v_row.profile_photo_path else null end,
    'online_status',case when v_live then v_row.online_status else null end,
    'latitude',case when v_live then v_row.latitude else null end,
    'longitude',case when v_live then v_row.longitude else null end,
    'heading_degrees',case when v_live then v_row.heading_degrees else null end,
    'location_updated_at',case when v_live then v_row.location_updated_at else null end);
end; $function$;
