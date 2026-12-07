-- Adicional por lluvia (Trinidad, Beni): interruptor del panel, APAGADO por defecto.
-- Cuando está encendido y llueve (weather_status, <= 30 min) cerca de Trinidad, cada viaje nuevo suma
-- Bs 0,50 por km (tope Bs 5) al precio que paga el pasajero. Se guarda en ride_requests.rain_surcharge.
-- No lo paga Express: el recargo va dentro del precio del viaje que el pasajero paga al conductor.
alter table public.app_settings
  add column if not exists rain_surcharge_enabled boolean not null default false,
  add column if not exists rain_surcharge_per_km numeric not null default 0.5 check (rain_surcharge_per_km >= 0),
  add column if not exists rain_surcharge_max numeric not null default 5 check (rain_surcharge_max >= 0);

alter table public.ride_requests
  add column if not exists rain_surcharge numeric not null default 0 check (rain_surcharge >= 0);

do $$
declare v_keys text[]; v_sql text;
begin
  v_keys := public.app_feature_switch_keys_v1();
  select array(select distinct k from unnest(v_keys || array['rain_surcharge_enabled']) k order by k)
    into v_keys;
  v_sql := 'create or replace function public.app_feature_switch_keys_v1() returns text[] '
        || 'language sql immutable as $f$ select ' || quote_literal(v_keys::text) || '::text[] $f$';
  execute v_sql;
end $$;

-- Monto del adicional para un viaje (0 si el interruptor está apagado, no llueve o no es Trinidad).
create or replace function public.rain_surcharge_amount_v1(p_lat numeric, p_lng numeric, p_km numeric)
returns numeric
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  s record;
  w record;
  v_dist_m double precision;
begin
  if p_lat is null or p_lng is null or coalesce(p_km, 0) <= 0 then return 0; end if;
  select rain_surcharge_enabled, rain_surcharge_per_km, rain_surcharge_max
    into s from public.app_settings where id = true;
  if not found or s.rain_surcharge_enabled is not true then return 0; end if;
  select raining_now, checked_at into w from public.weather_status where id = true;
  if not found or w.raining_now is not true or w.checked_at < now() - interval '30 minutes' then return 0; end if;
  -- Trinidad, Beni: radio de 40 km (fórmula haversine, sin extensiones).
  v_dist_m := 6371000 * 2 * asin(sqrt(
      power(sin(radians((p_lat - (-14.8333)) / 2)), 2)
    + cos(radians(-14.8333)) * cos(radians(p_lat::double precision))
      * power(sin(radians((p_lng - (-64.9)) / 2)), 2)));
  if v_dist_m > 40000 then return 0; end if;
  return round(least(s.rain_surcharge_per_km * p_km, s.rain_surcharge_max), 2);
end;
$function$;
revoke all on function public.rain_surcharge_amount_v1(numeric, numeric, numeric) from public, anon;
grant execute on function public.rain_surcharge_amount_v1(numeric, numeric, numeric) to authenticated, service_role;

-- Para mostrar el adicional antes de confirmar el viaje.
create or replace function public.rain_surcharge_quote_v1(p_lat numeric, p_lng numeric, p_km numeric)
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $$
  select jsonb_build_object('amount', public.rain_surcharge_amount_v1(p_lat, p_lng, p_km));
$$;
revoke all on function public.rain_surcharge_quote_v1(numeric, numeric, numeric) from public, anon;
grant execute on function public.rain_surcharge_quote_v1(numeric, numeric, numeric) to authenticated, service_role;

-- Suma el adicional al precio del viaje nuevo. Corre al final (nombre zzzzz_) para ir sobre el precio ya
-- calculado por las demás reglas. Sin recargo en paquetes, pedidos de restaurantes ni cupones de 100 %.
create or replace function public.apply_rain_surcharge()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_amount numeric;
begin
  if new.service_mode = 'parcel' or coalesce(new.merchant_courier, false) then return new; end if;
  if new.benefit_coupon_code is not null and new.benefit_original_fare is null then return new; end if;
  v_amount := public.rain_surcharge_amount_v1(new.pickup_latitude, new.pickup_longitude, new.route_distance_km);
  if coalesce(v_amount, 0) <= 0 then
    new.rain_surcharge := 0;
    return new;
  end if;
  new.rain_surcharge := v_amount;
  new.proposed_fare := round(coalesce(new.proposed_fare, 0) + v_amount, 2);
  return new;
end;
$function$;

drop trigger if exists zzzzz_apply_rain_surcharge on public.ride_requests;
create trigger zzzzz_apply_rain_surcharge
  before insert on public.ride_requests
  for each row execute function public.apply_rain_surcharge();

-- El conductor ve el adicional en la oferta.
create or replace function public.available_ride_requests_for_driver_v4(
  p_channel text default 'production'::text
)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_raw jsonb;
  v_result jsonb;
begin
  if auth.uid() is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;
  v_raw := public.available_ride_requests_for_driver_v3(p_channel);
  if v_raw is null or jsonb_typeof(v_raw) <> 'array' then
    return '[]'::jsonb;
  end if;
  select coalesce(jsonb_agg(
    e
    || jsonb_build_object('quick_offer_steps',
         public.driver_quick_offer_steps(
           coalesce(
             nullif(e->>'zone_id','')::uuid,
             public.service_zone_id_for_point(
               nullif(e->>'pickup_latitude','')::numeric,
               nullif(e->>'pickup_longitude','')::numeric
             )
           ),
           e->>'category', e->>'channel', e->>'currency'
         ))
    || jsonb_build_object(
         'passenger_first_name', pu.first_name,
         'passenger_avatar_url', pu.avatar_url,
         'passenger_rating', pr.rating,
         'passenger_rating_count', coalesce(pr.rating_count, 0),
         'passenger_verified', coalesce(pv.verified, false),
         'passenger_profile_photo_path', case when coalesce(pv.verified, false) then pu.profile_photo_path else null end
       )
    || jsonb_build_object('rain_surcharge', coalesce(
         (select r.rain_surcharge from public.ride_requests r where r.id = nullif(e->>'id','')::uuid), 0))
    order by ord), '[]'::jsonb)
  into v_result
  from jsonb_array_elements(v_raw) with ordinality as data(e, ord)
  left join lateral (
    select
      nullif(split_part(btrim(coalesce(u.full_name, '')), ' ', 1), '') as first_name,
      nullif(btrim(coalesce(u.avatar_url, '')), '') as avatar_url,
      nullif(btrim(coalesce(u.profile_photo_path, '')), '') as profile_photo_path
    from public.users u
    where u.id = nullif(data.e->>'passenger_id', '')::uuid
  ) pu on true
  left join lateral (
    select
      round(avg(x.score)::numeric, 2) as rating,
      count(*)::int as rating_count
    from public.ratings x
    where x.to_user_id = nullif(data.e->>'passenger_id', '')::uuid
      and x.rated_role = 'passenger'
  ) pr on true
  left join lateral (
    select (i.status = 'approved'
            and (i.expiry_date is null or i.expiry_date >= public.passenger_identity_today_v1())) as verified
    from public.passenger_identity i
    where i.user_id = nullif(data.e->>'passenger_id', '')::uuid
      and public.passenger_identity_enabled_v1()
  ) pv on true;
  return v_result;
end
$function$;
