-- Restaurante y súper: al tocar «Llegué con el cliente» se avisa al cliente.
-- Antes ese botón solo cambiaba la pantalla del repartidor. Un aviso por pedido.
create or replace function public.driver_delivery_arrival_v1(p_delivery_id uuid, p_step text)
returns jsonb
language plpgsql
volatile
security definer
set search_path to 'public'
as $function$
declare
  v_d public.delivery_requests%rowtype;
  v_zone uuid;
  v_block text;
begin
  if p_step not in ('pickup','dropoff') then raise exception 'Paso no válido'; end if;
  -- El bloqueo evita dos avisos si el botón se toca dos veces seguidas.
  select * into v_d from public.delivery_requests
   where id = p_delivery_id and courier_id = auth.uid() for update;
  if not found then raise exception 'No autorizado'; end if;
  select o.zone_id into v_zone from public.marketplace_orders o where o.id = v_d.marketplace_order_id;
  v_block := case p_step
    when 'pickup' then public.service_arrival_block_v1(
      v_d.courier_id, v_d.channel, v_zone, v_d.pickup_latitude, v_d.pickup_longitude, 'del local')
    else public.service_arrival_block_v1(
      v_d.courier_id, v_d.channel, v_zone, v_d.dropoff_latitude, v_d.dropoff_longitude, 'del cliente') end;

  if v_block is null and p_step = 'dropoff'
     and v_d.marketplace_order_id is not null
     and v_d.status in ('picked_up','in_transit')
     and not exists (
       select 1 from public.notifications n
        where n.user_id = v_d.customer_id and n.type = 'delivery_assigned'
          and n.created_at >= v_d.created_at
          and n.metadata ->> 'delivery_id' = v_d.id::text
          and n.metadata ->> 'event' = 'arrived') then
    begin
      -- Tipo «delivery_assigned»: el envío de avisos lo trata como urgente.
      insert into public.notifications(user_id, title, body, type, metadata)
      values (v_d.customer_id, 'Tu repartidor ya está afuera',
        'Sal a recibir tu pedido y ten a mano tu código de entrega.', 'delivery_assigned',
        jsonb_build_object('delivery_id', v_d.id, 'event', 'arrived'));
    exception when others then
      -- Un aviso nunca puede impedir la entrega.
      raise warning 'aviso de llegada: %', sqlerrm;
    end;
  end if;
  return jsonb_build_object('ok', v_block is null, 'message', v_block);
end;
$function$;
