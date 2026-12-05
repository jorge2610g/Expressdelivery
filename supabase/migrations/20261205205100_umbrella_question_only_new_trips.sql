-- La pregunta «¿tenía sombrilla?» solo aparece para viajes terminados desde que
-- Moto Express es único: los viajes de prueba anteriores (con oferta «con sombrilla»)
-- ya no generan avisos acumulados.
create or replace function public.passenger_pending_umbrella_trip_v1()
returns jsonb language sql stable security definer set search_path to 'public' as $$
  select coalesce((select jsonb_build_object('trip_id',t.id,'driver_name',coalesce(nullif(split_part(trim(u.full_name),' ',1),''),'el conductor'))
    from public.trips t join public.ride_requests r on r.id=t.ride_request_id
    left join public.users u on u.id=t.driver_id
    where t.passenger_id=auth.uid() and t.status='completed'
      and public.moto_trip_promised_umbrella_v1(t.id)
      and t.completed_at > greatest(now() - interval '2 days', timestamptz '2026-12-05 20:51:00+00')
      and not exists(select 1 from public.moto_umbrella_reports m where m.trip_id=t.id)
    order by t.completed_at desc limit 1), '{}'::jsonb);
$$;
