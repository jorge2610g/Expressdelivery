-- Viaje en espera: solo se ofrece al conductor que está DENTRO de la app,
-- viendo su viaje en curso. Sin notificación (push) y, si no está viendo,
-- la solicitud pasa a otro conductor.
--  * La app avisa que el conductor está viendo (driver_queued_offer_v1(true))
--    cada pocos segundos, solo con la app en primer plano y la pantalla visible.
--  * Un conductor es candidato al viaje en espera solo si lo avisó hace <= 10 s.
--  * La oferta del viaje en espera ya no crea notificación.

create table if not exists public.driver_trip_view_presence (
  driver_id uuid primary key references public.users(id) on delete cascade,
  viewed_at timestamptz not null default now()
);
alter table public.driver_trip_view_presence enable row level security;
revoke all on public.driver_trip_view_presence from anon, authenticated;

drop function if exists public.driver_queued_offer_v1();
create or replace function public.driver_queued_offer_v1(p_viewing boolean default false)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid(); v_offer jsonb; v_queued jsonb;
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  if p_viewing then
    insert into public.driver_trip_view_presence(driver_id, viewed_at) values (v_uid, now())
    on conflict (driver_id) do update set viewed_at = excluded.viewed_at;
  end if;
  select jsonb_build_object(
           'id', r.id, 'ride_request_id', r.id, 'passenger_id', r.passenger_id,
           'category', r.category, 'service_mode', r.service_mode, 'channel', r.channel, 'zone_id', r.zone_id,
           'proposed_fare', r.proposed_fare, 'currency', r.currency, 'payment_method', r.payment_method,
           'pricing_mode', r.pricing_mode, 'dispatch_style', 'sequential',
           'pickup_address', r.pickup_address, 'pickup_latitude', r.pickup_latitude, 'pickup_longitude', r.pickup_longitude,
           'destination_address', r.destination_address, 'destination_latitude', r.destination_latitude,
           'destination_longitude', r.destination_longitude,
           'route_distance_km', r.route_distance_km, 'route_duration_minutes', r.route_duration_minutes,
           'expires_at', r.expires_at, 'created_at', r.created_at,
           'fixed_attempt_expires_at', a.expires_at,
           'pickup_km_from_destination', round(a.distance_km::numeric, 2),
           'passenger_first_name', nullif(split_part(btrim(coalesce(pu.full_name, '')), ' ', 1), ''),
           'passenger_avatar_url', nullif(btrim(coalesce(pu.avatar_url, '')), ''),
           'passenger_rating', pr.rating, 'passenger_rating_count', coalesce(pr.rating_count, 0),
           'seconds_left', greatest(0, ceil(extract(epoch from (a.expires_at - now())))))
    into v_offer
  from public.ride_dispatch_attempts a
  join public.ride_requests r on r.id = a.ride_request_id
  left join public.users pu on pu.id = r.passenger_id
  left join lateral (
    select round(avg(x.score)::numeric, 2) as rating, count(*)::int as rating_count
    from public.ratings x where x.to_user_id = r.passenger_id and x.rated_role = 'passenger'
  ) pr on true
  where a.driver_id = v_uid and a.status = 'pending' and a.queued = true and a.expires_at > now()
    and r.status in ('searching','offers_received') and r.queued_driver_id is null
  order by a.offered_at desc limit 1;
  select jsonb_build_object(
           'ride_request_id', r.id, 'proposed_fare', r.proposed_fare, 'currency', r.currency,
           'pickup_address', r.pickup_address,
           'passenger_first_name', nullif(split_part(btrim(coalesce(pu.full_name, '')), ' ', 1), ''),
           'queued_trip_id', r.queued_trip_id)
    into v_queued
  from public.ride_requests r
  left join public.users pu on pu.id = r.passenger_id
  where r.queued_driver_id = v_uid and r.status in ('searching','offers_received')
  order by r.queued_at desc limit 1;
  return jsonb_build_object('offer', v_offer, 'queued', v_queued, 'server_now', now());
end; $$;
revoke execute on function public.driver_queued_offer_v1(boolean) from anon, public;
grant execute on function public.driver_queued_offer_v1(boolean) to authenticated;

-- Candidatos: ahora exige que el conductor esté viendo la app (<= 10 s).
do $migration$
declare
  v_sql text;
  v_anchor text := '    and dp.latitude is not null and dp.longitude is not null' || chr(10);
  v_new text := v_anchor ||
    '    and exists (select 1 from public.driver_trip_view_presence vp' || chr(10) ||
    '                where vp.driver_id = dp.id and vp.viewed_at > now() - interval ''10 seconds'')' || chr(10);
begin
  select pg_get_functiondef('public.queued_dispatch_candidates_v1(public.ride_requests)'::regprocedure) into v_sql;
  if strpos(v_sql, 'driver_trip_view_presence') > 0 then return; end if;
  if (length(v_sql) - length(replace(v_sql, v_anchor, ''))) / length(v_anchor) <> 1 then
    raise exception 'queued_dispatch_candidates_v1 changed: review before applying';
  end if;
  execute replace(v_sql, v_anchor, v_new);
end
$migration$;

-- Sin notificación para la oferta del viaje en espera.
do $migration$
declare
  v_sql text;
  v_anchor text := '  insert into public.notifications(user_id, title, body, type, metadata)' || chr(10) || '  values (v_next.driver_id,';
  v_new text := '  if not v_next.is_queued then' || chr(10) || v_anchor;
  v_tail_anchor text := '''queued'', v_next.is_queued));' || chr(10);
  v_tail_new text := '''queued'', v_next.is_queued));' || chr(10) || '  end if;' || chr(10);
begin
  select pg_get_functiondef('public.fixed_dispatch_advance_v1(uuid)'::regprocedure) into v_sql;
  if strpos(v_sql, 'if not v_next.is_queued then') > 0 then return; end if;
  if (length(v_sql) - length(replace(v_sql, v_anchor, ''))) / length(v_anchor) <> 1
     or (length(v_sql) - length(replace(v_sql, v_tail_anchor, ''))) / length(v_tail_anchor) <> 1 then
    raise exception 'fixed_dispatch_advance_v1 changed: review before applying';
  end if;
  execute replace(replace(v_sql, v_anchor, v_new), v_tail_anchor, v_tail_new);
end
$migration$;
