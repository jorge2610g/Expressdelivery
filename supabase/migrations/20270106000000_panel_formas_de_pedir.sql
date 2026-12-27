-- Formas de pedir en el panel (propietario, 27-12-2026).
-- Las funciones del panel entienden 'driver_offer' (sin precio hasta aceptar una oferta) y 'agreed'
-- (sin destino ni precio, nunca). Los demás viajes responden igual que antes.
-- Los fragmentos salen de las definiciones de la base real.
-- Requiere 20270103000000_formas_de_pedir y 20270104000000_pedir_sin_destino.

-- El mismo pg_temp.patch_fn de 20270103000000.
create or replace function pg_temp.patch_fn(p_fn text, p_old text, p_new text)
returns void language plpgsql as $patch$
declare v_def text := pg_get_functiondef(('public.' || p_fn)::regprocedure);
begin
  if length(v_def) - length(replace(v_def, p_old, '')) <> length(p_old) then
    raise exception 'No se encontró una sola vez el fragmento esperado en %', p_fn;
  end if;
  execute replace(v_def, p_old, p_new);
end $patch$;

-- 1. Acciones sobre un viaje ----------------------------------------------------------------------

-- Liberar: la copia que vuelve a buscar no lleva el precio de la oferta anterior. La de un viaje
-- 'agreed' ya sale sin precio ni destino.
select pg_temp.patch_fn('admin_trip_action_v1(uuid,text,text,uuid,text)',
  $a$'expires_at', now() + interval '3 minutes'))).*$a$,
  $b$'expires_at', now() + interval '3 minutes')
      || case when v_ride.pricing_mode = 'driver_offer' then jsonb_build_object('proposed_fare', null)
              else '{}'::jsonb end)).*$b$);

-- Iniciar sin destino.
select pg_temp.patch_fn('admin_trip_action_v1(uuid,text,text,uuid,text)',
  $a$'Un administrador inició el viaje. Continúa hacia el destino.'$a$,
  $b$case when v_ride.pricing_mode = 'agreed' then 'Un administrador inició el viaje.'
         else 'Un administrador inició el viaje. Continúa hacia el destino.' end$b$);

-- Completar un viaje sin precio: ni pago ni ganancias.
select pg_temp.patch_fn('admin_trip_action_v1(uuid,text,text,uuid,text)',
  $a$v_direct := v_ride.payment_method in ('cash', 'driver_qr');$a$,
  $b$v_direct := v_ride.pricing_mode is distinct from 'agreed' and v_ride.payment_method in ('cash', 'driver_qr');$b$);
select pg_temp.patch_fn('admin_trip_action_v1(uuid,text,text,uuid,text)',
  $a$insert into public.payment_transactions (payer_id, payee_id, trip_id, method, amount, currency, status, paid_at) values (v_trip.passenger_id, v_trip.driver_id, p_trip_id, v_ride.payment_method, coalesce(v_trip.final_fare, v_ride.proposed_fare, 0), coalesce(v_ride.currency, 'BOB'), case when v_direct then 'paid' else 'pending' end, case when v_direct then now() else null end) on conflict (trip_id) where trip_id is not null do nothing;$a$,
  $b$if v_ride.pricing_mode is distinct from 'agreed' then
    insert into public.payment_transactions (payer_id, payee_id, trip_id, method, amount, currency, status, paid_at) values (v_trip.passenger_id, v_trip.driver_id, p_trip_id, v_ride.payment_method, coalesce(v_trip.final_fare, v_ride.proposed_fare, 0), coalesce(v_ride.currency, 'BOB'), case when v_direct then 'paid' else 'pending' end, case when v_direct then now() else null end) on conflict (trip_id) where trip_id is not null do nothing;
    end if;$b$);
select pg_temp.patch_fn('admin_trip_action_v1(uuid,text,text,uuid,text)',
  $a$'Llegaste a destino', 'Tu viaje finalizó. Ya puedes calificar al conductor.'$a$,
  $b$case when v_ride.pricing_mode = 'agreed' then 'Viaje finalizado' else 'Llegaste a destino' end,
      case when v_ride.pricing_mode = 'agreed' then 'Ya puedes calificar al conductor.'
           else 'Tu viaje finalizó. Ya puedes calificar al conductor.' end$b$);
select pg_temp.patch_fn('admin_trip_action_v1(uuid,text,text,uuid,text)',
  $a$'El viaje quedó registrado en tus ganancias.'$a$,
  $b$case when v_ride.pricing_mode = 'agreed' then 'El viaje quedó registrado correctamente.'
         else 'El viaje quedó registrado en tus ganancias.' end$b$);

-- 2. Lista de «Pedidos y viajes» ------------------------------------------------------------------

select pg_temp.patch_fn(
  'admin_service_rows_v1(text,uuid,timestamp with time zone,timestamp with time zone,uuid)',
  $a$'driver_name', du.full_name, 'driver_phone', du.phone)$a$,
  $b$'driver_name', du.full_name, 'driver_phone', du.phone,
      'pricing_mode', (select m.pricing_mode from public.ride_requests m where x.kind = 'ride' and m.id = x.id))$b$);

-- Un viaje sin destino solo lo toma el conductor que lo acepta.
select pg_temp.patch_fn('admin_service_can_v1(jsonb,uuid)',
  $a$where r->>'raw_status' <> 'emergency' and case$a$,
  $b$where r->>'raw_status' <> 'emergency' and not (a = 'assign' and coalesce(r->>'pricing_mode', '') = 'agreed') and case$b$);

-- 3. Acciones de «Pedidos y viajes» ---------------------------------------------------------------

select pg_temp.patch_fn('admin_service_action_v1(text,uuid,text,uuid,text,boolean,text)',
  $a$  v_state := r->>'state'; v_old := (r->>'driver_id')::uuid;$a$,
  $b$  if p_fare is not null then
    if not (p_action = 'assign' and l.kind = 'ride' and coalesce(q.pricing_mode, '') = 'driver_offer') then
      raise exception 'La tarifa solo se escribe al asignar un viaje con precio propuesto por el conductor';
    end if;
    if p_fare <= 0 then raise exception 'La tarifa debe ser mayor que cero'; end if;
  end if;
  v_state := r->>'state'; v_old := (r->>'driver_id')::uuid;$b$);
select pg_temp.patch_fn('admin_service_action_v1(text,uuid,text,uuid,text,boolean,text)',
  $a$perform public.admin_assign_ride_v2(q.id, p_driver_id, null, v_channel);$a$,
  $b$perform public.admin_assign_ride_v2(q.id, p_driver_id, p_fare, v_channel);$b$);
select pg_temp.patch_fn('admin_service_action_v1(text,uuid,text,uuid,text,boolean,text)',
  $a$'Tu ' || v_what || ' sigue activo y conserva su precio.'$a$,
  $b$'Tu ' || v_what || case coalesce(q.pricing_mode, '')
        when 'driver_offer' then ' sigue activo. El próximo conductor enviará su precio.'
        when 'agreed' then ' sigue activo.'
        else ' sigue activo y conserva su precio.' end$b$);
select pg_temp.patch_fn('admin_service_action_v1(text,uuid,text,uuid,text,boolean,text)',
  $a$'previous_driver_id', v_old, 'new_driver_id', p_driver_id,$a$,
  $b$'previous_driver_id', v_old, 'new_driver_id', p_driver_id, 'fare', p_fare,$b$);

-- La tarifa es un parámetro opcional al final: las llamadas de hoy siguen sirviendo. Se quita la firma
-- anterior para que no queden dos funciones entre las que no se pueda elegir, y se dejan sus permisos.
select pg_temp.patch_fn('admin_service_action_v1(text,uuid,text,uuid,text,boolean,text)',
  $a$p_refund text DEFAULT NULL::text)$a$,
  $b$p_refund text DEFAULT NULL::text, p_fare numeric DEFAULT NULL::numeric)$b$);
drop function public.admin_service_action_v1(text, uuid, text, uuid, text, boolean, text);
revoke all on function public.admin_service_action_v1(text, uuid, text, uuid, text, boolean, text, numeric)
  from public, anon;
grant execute on function public.admin_service_action_v1(text, uuid, text, uuid, text, boolean, text, numeric)
  to authenticated, service_role;

-- 4. Solicitudes sin conductor --------------------------------------------------------------------

select pg_temp.patch_fn(
  'admin_dispatch_unserved_v1(text,uuid,timestamp with time zone,timestamp with time zone,integer)',
  $a$r.currency, r.route_distance_km, r.dispatch_round,$a$,
  $b$r.currency, r.route_distance_km, r.dispatch_round, r.pricing_mode, r.destination_address,$b$);
select pg_temp.patch_fn('admin_dispatch_request_drivers_v1(text,uuid)',
  $a$'route_distance_km', r.route_distance_km),$a$,
  $b$'route_distance_km', r.route_distance_km,
      'pricing_mode', r.pricing_mode, 'destination_address', r.destination_address),$b$);

-- 5. Tablero --------------------------------------------------------------------------------------

select pg_temp.patch_fn('admin_dashboard_state_v2(text,uuid)',
  $a$coalesce(rr.destination_address,'Destino')$a$,
  $b$coalesce(rr.destination_address,'Sin destino')$b$);
