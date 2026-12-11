-- El conductor ve, antes de aceptar, cuánto del viaje paga el pasajero con su billetera (pago mixto).
-- Solo agrega el campo wallet_apply_amount a los viajes del listado; no cambia qué viajes se ven.
create or replace function public.available_ride_requests_for_driver_v3(p_channel text default 'production'::text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid:=auth.uid();
  v_base jsonb;
  v_accepted text[];
  v_result jsonb;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;

  if not exists(
    select 1
    from public.driver_profiles d
    join public.service_zones z on z.id=d.zone_id and z.active=true
    join public.service_countries c
      on c.country_code=upper(coalesce(z.country_code,''))
     and c.active=true
    where d.id=v_uid
      and d.approval_status='approved'
      and d.online_status='online'
      and d.latitude is not null
      and d.longitude is not null
      and (
        public.service_zone_id_for_point(
          d.latitude::numeric,d.longitude::numeric
        )=d.zone_id
        or exists (select 1 from public.driver_zone_lock_exemptions e where e.user_id=d.id)
      )
  ) then
    return '[]'::jsonb;
  end if;

  v_base:=public.available_ride_requests_for_driver_v2(p_channel);

  select d.accepted_payment_methods
  into v_accepted
  from public.driver_profiles d
  where d.id=v_uid;

  if v_accepted is null or cardinality(v_accepted)=0 then
    v_result:=coalesce(v_base,'[]'::jsonb);
  else
    -- Los viajes pagados con billetera (y los adicionales) los paga Express: el conductor cobra de
    -- la billetera del pasajero, así que el filtro de efectivo / QR del conductor no los oculta.
    select coalesce(jsonb_agg(x.item order by x.ord),'[]'::jsonb)
    into v_result
    from jsonb_array_elements(coalesce(v_base,'[]'::jsonb))
         with ordinality as x(item,ord)
    where x.item->>'payment_method'=any(v_accepted)
       or x.item->>'payment_method'='wallet'
       or exists (
         select 1 from public.ride_requests r
         where r.id=nullif(x.item->>'id','')::uuid and r.extra_trip
       );
  end if;

  select coalesce(jsonb_agg(
           case when r.wallet_apply_amount>0
                then x.item||jsonb_build_object('wallet_apply_amount',r.wallet_apply_amount)
                else x.item end
           order by x.ord),'[]'::jsonb)
  into v_result
  from jsonb_array_elements(coalesce(v_result,'[]'::jsonb))
       with ordinality as x(item,ord)
  left join public.ride_requests r on r.id=nullif(x.item->>'id','')::uuid;

  return coalesce(v_result,'[]'::jsonb);
end;
$function$;
