-- El cliente de un pedido o delivery solo puede llamar al repartidor cuando este ya lo
-- lleva (picked_up / in_transit). El repartidor llama siempre. Los viajes (trips) no cambian.
-- Misma funcion de 20261219190000 con esa unica condicion (para versiones ya instaladas).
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
  -- El cliente llama solo cuando el repartidor ya lleva su pedido; antes, chat.
  if v_uid = v_delivery.customer_id and v_delivery.status not in ('picked_up','in_transit') then
    raise exception 'Podrás llamar cuando el repartidor tenga tu pedido. Mientras tanto, escríbele por el chat.';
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
