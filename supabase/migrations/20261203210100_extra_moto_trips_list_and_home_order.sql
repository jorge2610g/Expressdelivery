-- Viajes adicionales: lista de viajes activos y orden del inicio.
-- El inicio sigue mostrando el viaje original; el adicional no lo tapa.
-- Sin viajes adicionales el orden es idéntico al de antes.

create or replace function public.passenger_extra_trips_v1()
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_channel text;
begin
  if v_uid is null then raise exception 'Inicia sesión'; end if;
  v_channel := coalesce((select b.environment from public.account_runtime_bindings b where b.user_id = v_uid), 'production');
  return coalesce((
    select jsonb_agg(to_jsonb(x) order by x.created_at asc) from (
      select r.id as request_id, t.id as trip_id,
             coalesce(t.status, r.status) as status,
             r.category, r.proposed_fare as fare, r.currency,
             r.pickup_address, r.destination_address,
             r.extra_trip, r.created_at, r.expires_at,
             nullif(trim(du.full_name),'') as driver_name, du.phone as driver_phone,
             dp.vehicle_summary
      from public.ride_requests r
      left join public.trips t on t.ride_request_id = r.id and t.status not in ('completed','cancelled')
      left join public.users du on du.id = t.driver_id
      left join public.driver_profiles dp on dp.id = t.driver_id
      where r.passenger_id = v_uid
        and r.channel = v_channel
        and coalesce(r.service_mode,'taxi') <> 'parcel'
        and not coalesce(r.merchant_courier, false)
        and (t.id is not null
             or (r.status in ('searching','offers_received')
                 and r.expires_at > now() - interval '30 seconds'))
    ) x), '[]'::jsonb);
end;
$$;
revoke all on function public.passenger_extra_trips_v1() from public, anon;
grant execute on function public.passenger_extra_trips_v1() to authenticated;

do $$
declare
  v_def text;
  v_new text;
begin
  select pg_get_functiondef(p.oid) into v_def
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'passenger_home_state_v2';
  if v_def is null then raise exception 'passenger_home_state_v2 no existe'; end if;

  v_new := replace(v_def,
    E'and status not in (''completed'',''cancelled'')\n  order by created_at desc limit 1;',
    E'and status not in (''completed'',''cancelled'')\n  order by coalesce((select r2.extra_trip from public.ride_requests r2 where r2.id=ride_request_id),false) asc,\n    created_at desc limit 1;');
  if v_new = v_def then raise exception 'No se encontró el orden de viajes activos'; end if;

  v_def := v_new;
  v_new := replace(v_def,
    E'and expires_at>now()-interval ''30 seconds''\n    order by created_at desc limit 1;',
    E'and expires_at>now()-interval ''30 seconds''\n    order by extra_trip asc, created_at desc limit 1;');
  if v_new = v_def then raise exception 'No se encontró el orden de solicitudes abiertas'; end if;

  execute v_new;
end $$;
