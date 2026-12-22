-- La calificación pendiente depende del papel: en modo conductor, solo lo que la
-- cuenta hizo como conductor; en modo pasajero, solo lo que pidió. Antes se
-- mezclaban y se pedía calificar a la persona equivocada. La función anterior
-- queda para las versiones instaladas.
create or replace function public.pending_rating_service_v2(p_as_driver boolean)
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $function$
  select x.payload
  from (
    select coalesce(t.completed_at, t.created_at) as ts,
      jsonb_build_object(
        'kind', 'trip',
        'id', t.id,
        'to_user_id', case when p_as_driver then t.passenger_id else t.driver_id end,
        'amount', t.final_fare,
        'completed_at', coalesce(t.completed_at, t.created_at),
        'pickup_address', rr.pickup_address,
        'destination_address', rr.destination_address,
        'service_mode', coalesce(rr.service_mode, 'ride')
      ) as payload
    from public.trips t
    left join public.ride_requests rr on rr.id = t.ride_request_id
    where t.status = 'completed'
      and not coalesce(rr.merchant_courier, false)
      and case when p_as_driver then t.driver_id else t.passenger_id end = auth.uid()
      and t.passenger_id <> t.driver_id
      and not exists (select 1 from public.ratings r
                      where r.trip_id = t.id and r.from_user_id = auth.uid())
    union all
    select coalesce(d.completed_at, d.created_at),
      jsonb_build_object(
        'kind', 'delivery',
        'id', d.id,
        'to_user_id', case when p_as_driver then d.customer_id else d.courier_id end,
        'amount', d.proposed_fare,
        'completed_at', coalesce(d.completed_at, d.created_at),
        'pickup_address', d.pickup_address,
        'destination_address', d.dropoff_address
      )
    from public.delivery_requests d
    where d.status = 'delivered'
      and d.courier_id is not null
      and d.customer_id <> d.courier_id
      and case when p_as_driver then d.courier_id else d.customer_id end = auth.uid()
      and not exists (select 1 from public.ratings r
                      where r.delivery_id = d.id and r.from_user_id = auth.uid())
  ) x
  where (x.payload->>'to_user_id') is not null
  order by x.ts desc
  limit 1;
$function$;

revoke all on function public.pending_rating_service_v2(boolean) from public, anon;
grant execute on function public.pending_rating_service_v2(boolean) to authenticated;
