-- Logo del local para el conductor que ya tomó un envío pedido por un local.
-- La oferta ya lo trae (`available_ride_requests_for_driver_v4`); la fila del viaje no.
-- Solo lo ve el conductor asignado a ese viaje.
create or replace function public.driver_ride_merchant_logo_v1(p_ride_id uuid)
returns text
language sql
stable
security definer
set search_path to 'public'
as $function$
  select nullif(btrim(coalesce(m.image_url, '')), '')::text
    from public.trips t
    join public.marketplace_courier_requests cr on cr.ride_request_id = t.ride_request_id
    join public.marketplace_merchants m on m.id = cr.merchant_id
   where t.ride_request_id = p_ride_id
     and t.driver_id = auth.uid()
     and public.is_account_active()
   order by t.created_at desc
   limit 1;
$function$;

revoke all on function public.driver_ride_merchant_logo_v1(uuid) from public, anon;
grant execute on function public.driver_ride_merchant_logo_v1(uuid) to authenticated;
