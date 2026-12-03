-- Fotos de los pasajeros con viaje activo, para el mapa del panel.
-- Solo lectura. Mismas protecciones que admin_driver_map_photos_v1.
create or replace function public.admin_trip_passenger_photos_v1(
  p_channel text default 'production',
  p_zone_id uuid default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public', 'auth'
as $function$
declare
  v_channel text := public.normalize_runtime_channel(p_channel);
  v_zone uuid := public.admin_effective_zone_id(p_zone_id);
begin
  perform public.admin_operator_assert_module('dashboard');
  perform public.admin_assert_environment(v_channel);

  return (
    select coalesce(
      jsonb_agg(
        jsonb_build_object('user_id', u.id, 'photo_url', u.avatar_url)
        order by u.id
      ),
      '[]'::jsonb
    )
    from public.users u
    where nullif(btrim(u.avatar_url), '') is not null
      and u.avatar_url ~* '^https://'
      and u.id in (
        select t.passenger_id
        from public.trips t
        join public.ride_requests rr on rr.id = t.ride_request_id
        where t.channel = v_channel
          and rr.channel = v_channel
          and rr.zone_id = v_zone
          and t.status not in ('completed', 'cancelled')
      )
  );
end;
$function$;

revoke all on function public.admin_trip_passenger_photos_v1(text, uuid) from public, anon;
grant execute on function public.admin_trip_passenger_photos_v1(text, uuid) to authenticated;
