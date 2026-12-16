-- «Pedido listo · buscar repartidor» fallaba en pedidos de Prueba: marketplace_order_set_status
-- insertaba delivery_requests sin channel (por defecto 'production') y el guard
-- guard_request_runtime_channel lo rechazaba («Una cuenta QA/Preview no puede crear datos de
-- Producción»). La solicitud de reparto hereda ahora el entorno del pedido.
-- Se parchea la definición viva (no se copia un cuerpo antiguo). Idempotente; falla si no coincide.
do $patch$
declare d text; patched text;
begin
  d := pg_get_functiondef('public.marketplace_order_set_status'::regproc);
  if position('route_distance_km,marketplace_order_id,channel' in d) > 0 then return; end if;
  patched := replace(d, 'route_distance_km,marketplace_order_id', 'route_distance_km,marketplace_order_id,channel');
  if patched = d then raise exception 'No se encontró la lista de columnas'; end if;
  d := patched;
  patched := regexp_replace(d, 'v_order\.distance_km,(\s*)v_order\.id(\s*)\)', 'v_order.distance_km,\1v_order.id,\1v_order.channel\2)');
  if patched = d then raise exception 'No se encontró la lista de valores'; end if;
  execute patched;
end $patch$;
