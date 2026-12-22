-- Un solo aviso push por cada cambio importante de un pedido o viaje.
-- El aviso se sigue guardando y la app abierta se actualiza igual: solo se
-- deja de mandar al teléfono el repetido.

create or replace function public.push_is_redundant_v1(n public.notifications)
returns boolean
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
begin
  -- Quien cancela ya lo sabe: el aviso es para la otra persona.
  if n.user_id = auth.uid()
     and (n.type in ('trip_cancelled', 'ride_cancelled', 'delivery_cancelled')
          or (n.type = 'marketplace_order' and n.metadata ->> 'status' = 'cancelled')) then
    return true;
  end if;

  -- Pasos intermedios del pedido: quedan confirmado, preparando, repartidor
  -- asignado, en camino, entregado, cancelado y los del pago.
  if n.type = 'marketplace_order'
     and n.metadata ->> 'status' in ('ready', 'searching_driver', 'picked_up') then
    return true;
  end if;

  -- El reparto de un pedido repite el aviso que ya mandó el propio pedido en
  -- esta misma operación (now() es igual en toda la transacción).
  if n.type in ('delivery_status', 'delivery_assigned') and exists (
       select 1
         from public.delivery_requests d
         join public.marketplace_orders o on o.id = d.marketplace_order_id
        where d.customer_id = n.user_id and d.updated_at = now() and o.updated_at = now()) then
    return true;
  end if;

  -- Saludo automático del conductor: llega junto con «Conductor confirmado» o
  -- «Tu conductor llegó». Los mensajes escritos por personas siguen avisando.
  return n.type = 'service_message'
     and coalesce(current_setting('app.auto_trip_message', true), '') = '1';
exception when others then
  return false; -- ante la duda, se avisa
end;
$function$;

revoke all on function public.push_is_redundant_v1(public.notifications) from public, anon, authenticated;

-- Se cambia solo la línea necesaria de cada función y se conserva el resto.
do $do$
declare
  v_def text;
  v_new text;
  v_line text;
begin
  v_def := pg_get_functiondef('public.dispatch_push_notification()'::regprocedure);
  v_line := '  select webhook_secret into v_secret';
  v_new := replace(v_def, v_line,
    '  if public.push_is_redundant_v1(new) then return new; end if;' || E'\n' || v_line);
  if v_new = v_def then raise exception 'dispatch_push_notification cambió'; end if;
  execute v_new;

  v_def := pg_get_functiondef('public.trip_auto_chat_message_v1()'::regprocedure);
  v_line := '    insert into public.service_messages(trip_id, sender_id, body) values (new.id, new.driver_id, v_body);';
  v_new := replace(v_def, v_line,
    '    perform set_config(''app.auto_trip_message'', ''1'', true);' || E'\n' || v_line || E'\n' ||
    '    perform set_config(''app.auto_trip_message'', '''', true);');
  if v_new = v_def then raise exception 'trip_auto_chat_message_v1 cambió'; end if;
  execute v_new;

  -- Los avisos de pedidos de Prueba quedaban anotados como Producción.
  v_def := pg_get_functiondef('public.notification_runtime_channel()'::regprocedure);
  v_line := '  NEW.channel := coalesce(v_related, v_context, v_requested, v_existing, ''production'');';
  v_new := replace(v_def, v_line,
    '  IF TG_OP=''INSERT'' AND NEW.type=''marketplace_order'' AND NEW.metadata ? ''marketplace_order_id''' || E'\n' ||
    '     AND coalesce(v_related, v_context, v_requested) IS NULL' || E'\n' ||
    '     AND public.is_active_audit_user(NEW.user_id)' || E'\n' ||
    '     AND EXISTS (SELECT 1 FROM public.marketplace_orders o' || E'\n' ||
    '                  WHERE o.id::text=NEW.metadata->>''marketplace_order_id'' AND o.channel=''preview'') THEN' || E'\n' ||
    '    v_existing := ''preview'';' || E'\n' ||
    '  END IF;' || E'\n' || v_line);
  if v_new = v_def then raise exception 'notification_runtime_channel cambió'; end if;
  execute v_new;
end;
$do$;
