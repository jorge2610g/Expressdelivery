-- Lista: puntos de retiro y entrega de lo que está en curso, para dibujarlo en «Operación en vivo».
create or replace function public.admin_services_list_v1(p_channel text, p_zone_id uuid, p_from timestamptz default null, p_to timestamptz default null)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare v_channel text := public.admin_assert_environment(p_channel); v_zone uuid := public.admin_effective_zone_id(p_zone_id);
begin
  return (select coalesce(jsonb_agg(q.row_data || jsonb_build_object('can', public.admin_service_can_v1(q.row_data, v_zone))
      || case when q.row_data->>'state' not in ('busca','asig','curso') then '{}'::jsonb
        when q.row_data->>'kind' = 'ride' then coalesce((select jsonb_build_object('pickup_latitude', r.pickup_latitude, 'pickup_longitude', r.pickup_longitude,
          'destination_latitude', r.destination_latitude, 'destination_longitude', r.destination_longitude) from public.ride_requests r where r.id = (q.row_data->>'id')::uuid), '{}')
        else coalesce((select jsonb_build_object('pickup_latitude', d.pickup_latitude, 'pickup_longitude', d.pickup_longitude,
          'destination_latitude', d.dropoff_latitude, 'destination_longitude', d.dropoff_longitude) from public.delivery_requests d where d.id = (q.row_data->>'delivery_id')::uuid), '{}') end), '[]'::jsonb)
    from (select s.row_data from public.admin_service_rows_v1(v_channel, v_zone, coalesce(p_from, date_trunc('day', now())), coalesce(p_to, now() + interval '1 day')) s limit 600) q);
end $$;

-- Comprobante de transferencia: el administrador principal lo aprueba o lo rechaza en cualquiera de los dos entornos.
create or replace function public.admin_order_receipt_v1(p_channel text, p_order_id uuid, p_approve boolean)
returns void language plpgsql security definer set search_path to 'public' as $$
declare v_channel text := public.admin_assert_environment(p_channel); o public.marketplace_orders%rowtype; v_text text;
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  if p_approve is null then raise exception 'Acción inválida'; end if;
  select * into o from public.marketplace_orders where id = p_order_id for update;
  if o.id is null or o.channel is distinct from v_channel then raise exception 'Pedido no encontrado'; end if;
  if o.payment_method <> 'transfer' or o.status <> 'payment_review' or o.payment_status <> 'under_review' or o.transfer_submitted_at is null then
    raise exception 'No hay un comprobante pendiente de revisión'; end if;
  perform set_config('app.runtime_channel', v_channel, true);
  update public.marketplace_orders set payment_status = case when p_approve then 'paid' else 'rejected' end, status = case when p_approve then 'preparing' else 'awaiting_transfer' end,
    transfer_reviewed_at = now(), transfer_reviewed_by = auth.uid(), updated_at = now() where id = o.id;
  insert into public.marketplace_order_messages(order_id, sender_id, sender_role, message_type, body) values (o.id, auth.uid(), 'admin', 'text',
    case when p_approve then 'Transferencia aprobada por el comercio/administración.' else 'Comprobante rechazado. Envía uno nuevo.' end);
  v_text := case when p_approve then 'Aprobó el comprobante de transferencia' else 'Rechazó el comprobante' end;
  perform public.admin_log_action('service_receipt', 'service', o.id::text, jsonb_build_object('text', v_text, 'approve', p_approve));
end $$;
revoke all on function public.admin_order_receipt_v1(text,uuid,boolean) from public, anon;
grant execute on function public.admin_order_receipt_v1(text,uuid,boolean) to authenticated;

create or replace function public.admin_order_file_access_v1(p_path text) returns boolean
language sql stable security definer set search_path to 'public' as $$
  select public.is_admin() and exists (select 1 from public.marketplace_orders o where o.id::text = split_part(p_path, '/', 1) and public.admin_environment_allowed(o.channel));
$$;
revoke all on function public.admin_order_file_access_v1(text) from public, anon;
grant execute on function public.admin_order_file_access_v1(text) to authenticated;
drop policy if exists marketplace_chat_admin_read on storage.objects;
create policy marketplace_chat_admin_read on storage.objects for select to authenticated
  using (bucket_id = 'marketplace-order-chat' and public.admin_order_file_access_v1(name));
