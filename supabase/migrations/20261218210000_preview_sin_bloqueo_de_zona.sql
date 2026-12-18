-- Prueba (preview) sin bloqueo de zona.
--
-- Pedido del propietario (2026-12-18): en Prueba cualquier conductor de prueba
-- debe poder ver, recibir la notificación, ofertar y aceptar solicitudes de
-- cualquier zona y a cualquier distancia, para poder probar desde cualquier
-- ciudad. Producción queda exactamente igual.
--
-- Cada cambio se limita al entorno de Prueba: por el canal de la solicitud
-- (ride_requests.channel = 'preview') o por el entorno de la cuenta del
-- conductor (admin_user_runtime_environment = 'preview'). El aislamiento entre
-- entornos y entre grupos de prueba (same_operational_scope) no cambia.
--
-- Se modifican las funciones vigentes con un reemplazo exacto de texto; si el
-- texto esperado no aparece exactamente una vez, la migración falla y no
-- aplica nada.

do $migration$
declare
  v_edit record;
  v_def text;
  v_count integer;
begin
  for v_edit in
    select * from (values
      -- 1) Lista del conductor (base): sin zona ni distancia en Prueba.
      (1, 'public.available_ride_requests_for_driver()'::regprocedure,
       $o$  v_exempt boolean := false;$o$,
       $n$  v_exempt boolean := false;
  v_preview boolean := false;$n$),
      (2, 'public.available_ride_requests_for_driver()'::regprocedure,
       $o$  select exists(select 1 from public.driver_distance_exemptions x where x.user_id=v_uid) into v_exempt;$o$,
       $n$  select exists(select 1 from public.driver_distance_exemptions x where x.user_id=v_uid) into v_exempt;
  v_preview := public.admin_user_runtime_environment(v_uid) = 'preview';$n$),
      (3, 'public.available_ride_requests_for_driver()'::regprocedure,
       $o$and r.zone_id = v_zone_id$o$,
       $n$and (v_preview or r.zone_id = v_zone_id)$n$),
      (4, 'public.available_ride_requests_for_driver()'::regprocedure,
       $o$where zs.zone_id=v_zone_id and zs.service_key=r.category$o$,
       $n$where zs.zone_id=case when v_preview then r.zone_id else v_zone_id end and zs.service_key=r.category$n$),
      (5, 'public.available_ride_requests_for_driver()'::regprocedure,
       $o$public.express_parcel_zone_available(v_zone_id,r.channel,'driver')$o$,
       $n$public.express_parcel_zone_available(case when v_preview then r.zone_id else v_zone_id end,r.channel,'driver')$n$),
      (6, 'public.available_ride_requests_for_driver()'::regprocedure,
       $o$and (v_exempt or public.geo_distance_km($o$,
       $n$and (v_exempt or v_preview or public.geo_distance_km($n$),

      -- 2) Lista v3: el GPS no tiene que estar dentro de la zona en Prueba.
      (7, 'public.available_ride_requests_for_driver_v3(text)'::regprocedure,
       $o$or exists (select 1 from public.driver_zone_lock_exemptions e where e.user_id=d.id)$o$,
       $n$or exists (select 1 from public.driver_zone_lock_exemptions e where e.user_id=d.id)
        or public.admin_user_runtime_environment(d.id)='preview'$n$),

      -- 3) Oferta: sin límite de radio en Prueba.
      (8, 'public.guard_driver_offer_within_ring()'::regprocedure,
       $o$if not found or v_req.dispatch_ring_km is null then$o$,
       $n$if not found or v_req.dispatch_ring_km is null or v_req.channel = 'preview' then$n$),

      -- 4) Oferta: sin exigir la misma zona en Prueba.
      (9, 'public.notify_ride_offer()'::regprocedure,
       $o$  if v_ride_zone is null
     or v_driver_zone is null
     or v_driver_zone <> v_ride_zone then$o$,
       $n$  if public.admin_user_runtime_environment(new.driver_id) <> 'preview'
     and (v_ride_zone is null
     or v_driver_zone is null
     or v_driver_zone <> v_ride_zone) then$n$),

      -- 5) Aceptar precio fijo (cupón) y despacho de precio fijo: sin misma zona en Prueba.
      (11, 'public.driver_accept_fixed_price_ride_v1(uuid,text)'::regprocedure,
       $o$and dp.zone_id = v_ride.zone_id$o$,
       $n$and (dp.zone_id = v_ride.zone_id or v_channel = 'preview')$n$),
      (12, 'public.driver_accept_fixed_dispatch_v1(uuid,text)'::regprocedure,
       $o$and dp.zone_id = v_ride.zone_id$o$,
       $n$and (dp.zone_id = v_ride.zone_id or v_channel = 'preview')$n$),

      -- 6) Candidatos para notificaciones push y despacho de precio fijo:
      --    cualquier zona y cualquier distancia en Prueba (solo en el primer
      --    aviso, igual que los conductores exentos de distancia).
      (13, 'public.ride_dispatch_candidates(public.ride_requests,numeric,numeric)'::regprocedure,
       $o$and dp.zone_id = p_request.zone_id$o$,
       $n$and (dp.zone_id = p_request.zone_id or p_request.channel = 'preview')$n$),
      (14, 'public.ride_dispatch_candidates(public.ride_requests,numeric,numeric)'::regprocedure,
       $o$(p_min_km <= 0 and exists (select 1 from public.driver_distance_exemptions x where x.user_id = dp.id))$o$,
       $n$(p_min_km <= 0 and (p_request.channel = 'preview' or exists (select 1 from public.driver_distance_exemptions x where x.user_id = dp.id)))$n$),

      -- 7) Candidatos en cola (conductor terminando un viaje): sin misma zona en Prueba.
      (15, 'public.queued_dispatch_candidates_v1(public.ride_requests)'::regprocedure,
       $o$and dp.zone_id = p_ride.zone_id$o$,
       $n$and (v_preview or dp.zone_id = p_ride.zone_id)$n$)
    ) as t(ord, fn, old_text, new_text)
    order by ord
  loop
    v_def := pg_get_functiondef(v_edit.fn);
    v_count := (length(v_def) - length(replace(v_def, v_edit.old_text, ''))) / length(v_edit.old_text);
    if v_count <> 1 then
      raise exception 'Cambio % en %: se esperaba el texto una vez y aparece % veces', v_edit.ord, v_edit.fn, v_count;
    end if;
    execute replace(v_def, v_edit.old_text, v_edit.new_text);
  end loop;
end
$migration$;
