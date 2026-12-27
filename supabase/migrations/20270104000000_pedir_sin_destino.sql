-- Formas de pedir, fase B: «Pedir sin destino» (propietario, 27-12-2026). Maqueta: ESPECIFICACION.md §4.31.
--  * pricing_mode 'agreed': Express solo conecta. Sin destino, precio, PIN, pago, comisión ni ganancia.
--  * El primer conductor que acepta queda asignado (driver_accept_agreed_ride_v1) y necesita el plan
--    vigente, igual que para un viaje ofertado.
--  * El conductor finaliza el viaje al recoger o al llegar. No cuenta para metas, retos, referidos ni
--    campeonato: no tiene precio ni distancia.
--  * Mismo interruptor que la fase A (ride_request_modes_enabled). Apagado, todo responde como antes.
-- Requiere 20270103000000_formas_de_pedir.

-- El mismo pg_temp.patch_fn de 20270103000000; p_veces es para un fragmento que aparece repetido.
create or replace function pg_temp.patch_fn(p_fn text, p_old text, p_new text)
returns void language plpgsql as $patch$
declare v_def text := pg_get_functiondef(('public.' || p_fn)::regprocedure);
begin
  if length(v_def) - length(replace(v_def, p_old, '')) <> length(p_old) then
    raise exception 'No se encontró una sola vez el fragmento esperado en %', p_fn;
  end if;
  execute replace(v_def, p_old, p_new);
end $patch$;
create or replace function pg_temp.patch_fn_veces(p_fn text, p_old text, p_new text, p_veces int)
returns void language plpgsql as $patch$
declare v_def text := pg_get_functiondef(('public.' || p_fn)::regprocedure);
begin
  if length(v_def) - length(replace(v_def, p_old, '')) <> length(p_old) * p_veces then
    raise exception 'No se encontró % veces el fragmento esperado en %', p_veces, p_fn;
  end if;
  execute replace(v_def, p_old, p_new);
end $patch$;

-- 1. Solicitud sin destino ni precio --------------------------------------------------------------

do $do$
begin
  -- Las coordenadas siguen siendo obligatorias en las demás formas de pedir, si hoy lo son.
  if (select count(*) from information_schema.columns
       where table_schema = 'public' and table_name = 'ride_requests'
         and column_name in ('destination_latitude', 'destination_longitude') and is_nullable = 'NO') = 2 then
    alter table public.ride_requests drop constraint if exists ride_requests_destino_punto_check;
    alter table public.ride_requests add constraint ride_requests_destino_punto_check check (
      coalesce(pricing_mode, '') = 'agreed'
      or (destination_latitude is not null and destination_longitude is not null));
  end if;
end $do$;

alter table public.ride_requests
  alter column destination_address drop not null,
  alter column destination_latitude drop not null,
  alter column destination_longitude drop not null,
  alter column route_distance_km drop not null,
  alter column route_duration_minutes drop not null,
  alter column base_fare drop not null;
alter table public.trips
  alter column final_fare drop not null,
  alter column boarding_pin drop not null;

alter table public.ride_requests drop constraint if exists ride_requests_pricing_mode_check;
alter table public.ride_requests add constraint ride_requests_pricing_mode_check
  check (pricing_mode = any (array['fixed'::text, 'offer'::text, 'driver_offer'::text, 'agreed'::text]));

alter table public.ride_requests drop constraint if exists ride_requests_destino_check;
alter table public.ride_requests add constraint ride_requests_destino_check check (
  case when coalesce(pricing_mode, '') = 'agreed'
    then destination_address is null and destination_latitude is null and destination_longitude is null
    else destination_address is not null end);

alter table public.ride_requests drop constraint if exists ride_requests_precio_check;
alter table public.ride_requests add constraint ride_requests_precio_check check (
  case when coalesce(pricing_mode, '') = 'agreed' then proposed_fare is null
    else proposed_fare is not null
      or (coalesce(pricing_mode, '') = 'driver_offer'
          and status in ('searching', 'offers_received', 'cancelled', 'expired')) end);

-- La guarda de la fase A, ahora también con 'agreed'.
create or replace function public.ride_request_modes_guard_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_zone uuid;
  v_sin_precio constant text[] := array['driver_offer', 'agreed'];
begin
  if tg_op = 'UPDATE' then
    if coalesce(new.pricing_mode, '') <> all (v_sin_precio)
       and coalesce(old.pricing_mode, '') <> all (v_sin_precio) then
      return new;
    end if;
    if new.pricing_mode is distinct from old.pricing_mode then
      raise exception 'No se puede cambiar la forma de pedir de una solicitud';
    end if;
    if new.pricing_mode = 'agreed' then
      if new.proposed_fare is not null or new.destination_address is not null
         or new.destination_latitude is not null or new.destination_longitude is not null then
        raise exception 'Este viaje no lleva destino ni precio';
      end if;
      return new;
    end if;
    if new.status in ('searching', 'offers_received') then
      if old.status not in ('searching', 'offers_received') then
        new.proposed_fare := null;  -- vuelve a buscar: el precio lo pone el próximo conductor
      elsif new.proposed_fare is not null then
        raise exception 'El precio de este viaje lo pone el conductor';
      end if;
    elsif new.status = 'driver_selected' and coalesce(new.proposed_fare, 0) <= 0 then
      raise exception 'Este viaje todavía no tiene precio: el conductor debe enviar su oferta.';
    end if;
    return new;
  end if;

  -- La copia cancelada que hace soporte al liberar un viaje conserva lo que tenía.
  if coalesce(new.pricing_mode, '') <> all (v_sin_precio) or new.status = 'cancelled' then
    return new;
  end if;
  v_zone := coalesce(new.zone_id,
    public.service_zone_id_for_point(new.pickup_latitude::numeric, new.pickup_longitude::numeric));
  if not public.ride_request_modes_on_v1(new.passenger_id, v_zone, new.channel) then
    raise exception 'Esta forma de pedir no está disponible';
  end if;
  if new.status is distinct from 'searching' or new.proposed_fare is not null then
    raise exception 'El precio de este viaje lo pone el conductor';
  end if;
  if coalesce(new.service_mode, 'taxi') = 'parcel' or coalesce(new.merchant_courier, false) then
    raise exception '%', case when new.pricing_mode = 'agreed' then 'Esta forma de pedir es solo para viajes'
      else 'Esta forma de pedir es solo para viajes con destino' end;
  end if;
  if new.benefit_coupon_code is not null or new.benefit_user_coupon_id is not null
     or coalesce(new.benefit_discount_amount, 0) > 0
     or coalesce(new.payment_method, '') = 'wallet' or coalesce(new.wallet_apply_requested, false)
     or coalesce(new.wallet_apply_amount, 0) > 0 then
    raise exception 'Este viaje no usa cupón ni billetera';
  end if;
  if new.pricing_mode = 'agreed' then
    if new.destination_address is not null or new.destination_latitude is not null
       or new.destination_longitude is not null then
      raise exception 'Este viaje no lleva destino ni precio';
    end if;
    if new.scheduled_for is not null or new.whatsapp_preview_confirmed_fare is not null then
      raise exception 'Este viaje solo se puede pedir para ahora';
    end if;
    new.base_fare := null;
  else
    if new.destination_latitude is null or new.destination_longitude is null then
      raise exception 'Esta forma de pedir es solo para viajes con destino';
    end if;
    if new.whatsapp_preview_confirmed_fare is not null
       or exists (select 1 from public.zone_service_catalog zs
                   where zs.zone_id = v_zone and zs.service_key = new.category and zs.price_mode = 'fixed')
       or (new.scheduled_for is not null and public.feature_switch_enabled_v1(
             'scheduled_fixed_price_enabled', new.passenger_id, v_zone, new.channel)) then
      raise exception 'Este viaje es solo con precio fijo';
    end if;
  end if;
  new.dispatch_style := 'bidding';
  return new;
end;
$function$;
revoke all on function public.ride_request_modes_guard_v1() from public, anon, authenticated;

-- Un viaje sin destino se acepta directo: nadie puede mandarle una oferta con precio.
create or replace function public.ride_agreed_no_offers_v1()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
begin
  if exists (select 1 from public.ride_requests r
              where r.id = new.ride_request_id and r.pricing_mode = 'agreed') then
    raise exception 'Este viaje no lleva precio: solo se puede aceptar';
  end if;
  return new;
end;
$function$;
revoke all on function public.ride_agreed_no_offers_v1() from public, anon, authenticated;
drop trigger if exists a0_ride_agreed_no_offers on public.driver_offers;
create trigger a0_ride_agreed_no_offers before insert on public.driver_offers
  for each row execute function public.ride_agreed_no_offers_v1();

-- 2. Precio, pago y adicionales: no aplican ------------------------------------------------------

select pg_temp.patch_fn('apply_service_fixed_price()',
  $a$coalesce(new.pricing_mode, '') = 'driver_offer' then$a$,
  $b$coalesce(new.pricing_mode, '') in ('driver_offer', 'agreed') then$b$);
select pg_temp.patch_fn('apply_rain_surcharge()',
  $a$if coalesce(new.pricing_mode, '') = 'driver_offer' then return new; end if;$a$,
  $b$if coalesce(new.pricing_mode, '') in ('driver_offer', 'agreed') then return new; end if;$b$);
select pg_temp.patch_fn('enforce_ride_recommended_fare_floor()',
  $a$if coalesce(new.pricing_mode,'')='driver_offer' then$a$,
  $b$if coalesce(new.pricing_mode,'') in ('driver_offer','agreed') then$b$);
select pg_temp.patch_fn('guard_extra_moto_trip()',
  $a$if coalesce(new.pricing_mode, '') = 'driver_offer' then$a$,
  $b$if coalesce(new.pricing_mode, '') in ('driver_offer', 'agreed') then$b$);

-- La zona no exige una forma de pago a un viaje que no la tiene.
select pg_temp.patch_fn('validate_ride_payment_method()',
  $a$if v_zone_id is null then return new; end if;$a$,
  $b$if v_zone_id is null or coalesce(new.pricing_mode, '') = 'agreed' then return new; end if;$b$);
-- Ni se filtra a los conductores por la forma de pago que aceptan.
select pg_temp.patch_fn('driver_accepts_ride_payment_v1(uuid,public.ride_requests)',
  $a$or p_request.payment_method is null$a$,
  $b$or p_request.payment_method is null
      or coalesce(p_request.pricing_mode, '') = 'agreed'$b$);
-- Sin adicionales de barrio ni de demanda: sería ganancia en un viaje sin ganancia registrada.
select pg_temp.patch_fn('driver_zone_extra_quote_v1(uuid,uuid,boolean)',
  $a$  if not public.feature_switch_enabled_v1('driver_zone_extras_enabled', p_driver, q.zone_id, q.channel) then$a$,
  $b$  if coalesce(q.pricing_mode, '') = 'agreed' then return; end if;
  if not public.feature_switch_enabled_v1('driver_zone_extras_enabled', p_driver, q.zone_id, q.channel) then$b$);

-- 3. El primer conductor que acepta queda asignado ------------------------------------------------

create or replace function public.driver_accept_agreed_ride_v1(
  p_ride_request_id uuid, p_channel text default 'production')
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_channel text := public.normalize_runtime_channel(p_channel);
  v_ride public.ride_requests%rowtype;
  v_trip_id uuid;
  v_block text;
  v_driver_name text;
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  -- El mismo bloqueo de las demás formas de aceptar: la fila de la solicitud y luego el conductor.
  select * into v_ride from public.ride_requests where id = p_ride_request_id for update;
  if not found then raise exception 'Solicitud no disponible'; end if;
  if v_ride.channel is distinct from v_channel then raise exception 'Solicitud fuera del entorno seleccionado'; end if;
  if v_ride.pricing_mode is distinct from 'agreed' then raise exception 'Solicitud no disponible'; end if;
  if v_ride.status not in ('searching', 'offers_received')
     or v_ride.expires_at is null or v_ride.expires_at <= now() then
    raise exception 'Solicitud vencida o no disponible';
  end if;
  if v_ride.passenger_id = v_uid then raise exception 'No puedes asignarte tu propia solicitud'; end if;
  if not exists (select 1 from public.driver_profiles dp
                  where dp.id = v_uid and dp.online_status = 'online'
                    and dp.approval_status = 'approved' and dp.zone_id = v_ride.zone_id)
     or not public.driver_vehicle_supports_ride(v_uid, v_ride.id)
     or not public.driver_work_permission_allowed(v_uid, 'ride', public.admin_user_runtime_environment(v_uid)) then
    raise exception 'Solicitud no disponible para tu estado en línea o tu zona';
  end if;
  v_block := public.driver_ride_block_v1(v_uid, v_ride);
  if v_block is not null then raise exception '%', v_block; end if;
  perform pg_advisory_xact_lock(hashtext('driver_trip:' || v_uid::text));
  if public.driver_has_active_trip(v_uid) then
    raise exception 'Tienes un viaje activo. Termínalo antes de aceptar otro.';
  end if;
  if not public.same_operational_scope(v_ride.passenger_id, v_uid) then
    raise exception 'Oferta fuera de tu entorno operativo';
  end if;
  perform set_config('app.runtime_channel', v_channel, true);

  update public.ride_requests set status = 'driver_selected', updated_at = now() where id = v_ride.id;
  insert into public.trips(ride_request_id, passenger_id, driver_id, status, final_fare, payment_status, boarding_pin)
  values (v_ride.id, v_ride.passenger_id, v_uid, 'driver_arriving', null, 'pending', null)
  returning id into v_trip_id;
  insert into public.trip_status_history(trip_id, status, changed_by) values (v_trip_id, 'driver_arriving', v_uid);
  update public.driver_profiles set online_status = 'busy', updated_at = now() where id = v_uid;

  select nullif(trim(u.full_name), '') into v_driver_name from public.users u where u.id = v_uid;
  insert into public.notifications(user_id, title, body, type)
  values
    (v_uid, '¡Viaje confirmado!', 'Ya estás en camino al punto de recogida.', 'ride_assigned'),
    (v_ride.passenger_id, 'Conductor confirmado',
     coalesce(v_driver_name, 'Tu conductor') || ' fue asignado y ya va en camino. Sigue su llegada en el mapa.',
     'ride_assigned');
  return v_trip_id;
end;
$function$;
revoke all on function public.driver_accept_agreed_ride_v1(uuid, text) from public, anon;
grant execute on function public.driver_accept_agreed_ride_v1(uuid, text) to authenticated;

-- 4. Seguimiento del viaje ------------------------------------------------------------------------

-- Sin PIN: cuando el pasajero avisa «Ya voy», el viaje queda en curso.
select pg_temp.patch_fn('acknowledge_driver_waiting(uuid)',
  $a$  values (p_trip_id, 'passenger_on_way', v_uid);$a$,
  $b$  values (p_trip_id, 'passenger_on_way', v_uid);

  if exists (select 1 from public.trips t join public.ride_requests r on r.id = t.ride_request_id
              where t.id = p_trip_id and r.pricing_mode = 'agreed') then
    update public.trips set status = 'in_progress' where id = p_trip_id;
    insert into public.trip_status_history (trip_id, status, changed_by) values (p_trip_id, 'in_progress', v_uid);
  end if;$b$);

-- El conductor finaliza al recoger o al llegar; no se registra ningún cobro.
select pg_temp.patch_fn('advance_trip(uuid,text)',
  $a$  if v_driver is distinct from auth.uid() then raise exception 'No autorizado'; end if;$a$,
  $b$  if v_driver is distinct from auth.uid() then raise exception 'No autorizado'; end if;
  if p_status='completed' and v_current in ('driver_waiting','in_progress')
     and exists(select 1 from public.trips t join public.ride_requests q on q.id=t.ride_request_id
                 where t.id=p_trip_id and q.pricing_mode='agreed') then
    update public.trips set status='completed', completed_at=now() where id=p_trip_id;
    insert into public.trip_status_history(trip_id,status,changed_by) values(p_trip_id,'completed',auth.uid());
    update public.driver_profiles set completed_trips=completed_trips+1, updated_at=now(),
           online_status=case when public.driver_has_active_trip(v_driver) then 'busy' else 'online' end
     where id=v_driver;
    insert into public.notifications(user_id,title,body,type) values
      (v_passenger,'Viaje finalizado','Ya puedes calificar al conductor.','trip_status'),
      (v_driver,'Viaje completado','El viaje quedó registrado correctamente.','trip_completed');
    return;
  end if;$b$);

-- Notificación fija: sin destino, monto ni forma de pago.
select pg_temp.patch_fn('trip_tracking_payload(uuid)',
  $a$  v_dest := coalesce(nullif(trim(v_ride.destination_address), ''), '');$a$,
  $b$  if v_ride.pricing_mode = 'agreed' then v_pay := ''; v_fare_label := ''; end if;
  v_dest := coalesce(nullif(trim(v_ride.destination_address), ''), '');$b$);
select pg_temp.patch_fn('trip_tracking_payload(uuid)',
  $a$v_text := coalesce(nullif(v_dest, ''), 'Hacia tu destino');$a$,
  $b$v_text := coalesce(nullif(v_dest, ''), case when v_ride.pricing_mode = 'agreed'
      then 'Ya están conectados. Acuerden el destino y el precio.' else 'Hacia tu destino' end);$b$);
select pg_temp.patch_fn('trip_tracking_payload(uuid)',
  $a$v_title := trim(concat_ws(' · ', 'Llegaste', nullif(v_fare_label, '')));$a$,
  $b$v_title := trim(concat_ws(' · ', case when v_ride.pricing_mode = 'agreed' then 'Viaje finalizado' else 'Llegaste' end,
      nullif(v_fare_label, '')));$b$);

-- Sin destino ni distancia no hay nada que revisar.
select pg_temp.patch_fn('trip_integrity_on_complete()',
  $a$perform public.trip_integrity_evaluate(new.id);$a$,
  $b$if not exists (select 1 from public.ride_requests r
                    where r.id = new.ride_request_id and r.pricing_mode = 'agreed') then
      perform public.trip_integrity_evaluate(new.id);
    end if;$b$);

-- Asignación a mano: un viaje sin destino solo lo toma el conductor que acepta.
select pg_temp.patch_fn('admin_assign_ride(uuid,uuid,numeric)',
  $a$  if v_fare is null then$a$,
  $b$  if exists (select 1 from public.ride_requests where id = p_ride_request_id and pricing_mode = 'agreed') then
    raise exception 'Este viaje no lleva precio: solo se puede aceptar';
  end if;

  if v_fare is null then$b$);

-- 5. Ganancias, metas y campeonato: un viaje sin precio ni distancia no cuenta --------------------

create or replace function public.driver_ride_counts_v1(r public.ride_requests)
returns boolean language sql stable security definer set search_path to 'public' as $function$
  select coalesce(r.pricing_mode, 'offer') <> 'agreed'
     and (coalesce(r.pricing_mode, 'offer') = 'fixed'
          or not public.driver_work_modes_on_v1(r.zone_id, r.channel))
$function$;

select pg_temp.patch_fn('my_driver_daily_income(text,timestamptz,timestamptz)',
  $a$where t.driver_id=v_uid and t.status='completed'$a$,
  $b$where t.driver_id=v_uid and t.status='completed' and rr.pricing_mode is distinct from 'agreed'$b$);
select pg_temp.patch_fn('championship_standings_v1(uuid,timestamptz)',
  $a$and (v_champ.service_key = '*' or public.championship_service_matches(v_champ.service_key, r.category)))$a$,
  $b$and (v_champ.service_key = '*' or public.championship_service_matches(v_champ.service_key, r.category))
          and r.pricing_mode is distinct from 'agreed')$b$);
select pg_temp.patch_fn('admin_driver_championship_ranking(uuid,text)',
  $a$and (v_service = '*' or public.championship_service_matches(v_service, r.category)))$a$,
  $b$and (v_service = '*' or public.championship_service_matches(v_service, r.category))
          and r.pricing_mode is distinct from 'agreed')$b$);
select pg_temp.patch_fn_veces('admin_driver_championship_driver_trips(uuid,uuid,text)',
  $a$and (v_service = '*' or public.championship_service_matches(v_service, r.category))$a$,
  $b$and (v_service = '*' or public.championship_service_matches(v_service, r.category)) and r.pricing_mode is distinct from 'agreed'$b$, 2);

-- Nivel del conductor: tampoco suma viajes. Y como se acepta sin ofertar, avisarle de uno de estos
-- viajes no cuenta en su «Respuesta a solicitudes»: aceptarlo le bajaría el porcentaje.
select pg_temp.patch_fn('driver_level_compute(uuid,text)',
  $a$and t.status = 'completed' and t.channel = v_channel and coalesce(t.completed_at, t.created_at) >= v_ws;$a$,
  $b$and t.status = 'completed' and t.channel = v_channel and coalesce(t.completed_at, t.created_at) >= v_ws
     and not exists (select 1 from public.ride_requests q where q.id = t.ride_request_id and q.pricing_mode = 'agreed');$b$);
select pg_temp.patch_fn('driver_level_compute(uuid,text)',
  $a$and n.metadata->>'ride_request_id' ~* '^[0-9a-f-]{36}$'$a$,
  $b$and n.metadata->>'ride_request_id' ~* '^[0-9a-f-]{36}$'
       and not exists (select 1 from public.ride_requests q
                        where q.id::text = lower(n.metadata->>'ride_request_id') and q.pricing_mode = 'agreed')$b$);
