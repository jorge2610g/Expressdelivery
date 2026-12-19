-- Market (pedido del propietario, 2026-12-19): un pedido de restaurante tiene
-- su propio seguimiento en Express Delivery. Su delivery_request no debe
-- aparecer en el inicio del pasajero como «envío activo» (al recargar, la app
-- llevaba al cliente al mapa de taxi). Se excluyen los delivery_requests con
-- marketplace_order_id en passenger_home_state_v2 (ambas firmas).
do $$
declare
  v_sig text;
  v_def text;
  v_old text := E'where customer_id=v_uid\n    and channel=v_channel\n    and status not in (''delivered'',''cancelled'')';
  v_new text := E'where customer_id=v_uid\n    and channel=v_channel\n    and marketplace_order_id is null\n    and status not in (''delivered'',''cancelled'')';
begin
  foreach v_sig in array array[
    'public.passenger_home_state_v2(text)',
    'public.passenger_home_state_v2(text,uuid)'
  ] loop
    v_def := pg_get_functiondef(v_sig::regprocedure);
    if position('marketplace_order_id is null' in v_def) > 0 then
      continue;
    end if;
    if position(v_old in v_def) = 0 then
      raise exception 'No se encontró la consulta de active_delivery en %', v_sig;
    end if;
    execute replace(v_def, v_old, v_new);
  end loop;
end $$;
