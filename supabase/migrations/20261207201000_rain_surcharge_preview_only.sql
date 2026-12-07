-- Mientras se prueba, el adicional por lluvia solo se aplica a cuentas de Prueba (aunque el interruptor esté encendido).
create or replace function public.rain_surcharge_account_ok_v1(p_user uuid)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select p_user is not null and exists (
    select 1 from public.account_runtime_bindings b
    where b.user_id = p_user and b.environment = 'preview');
$$;
revoke all on function public.rain_surcharge_account_ok_v1(uuid) from public, anon, authenticated;
grant execute on function public.rain_surcharge_account_ok_v1(uuid) to service_role;

create or replace function public.rain_surcharge_quote_v1(p_lat numeric, p_lng numeric, p_km numeric)
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $$
  select jsonb_build_object('amount',
    case when public.rain_surcharge_account_ok_v1(auth.uid())
         then public.rain_surcharge_amount_v1(p_lat, p_lng, p_km) else 0 end);
$$;
revoke all on function public.rain_surcharge_quote_v1(numeric, numeric, numeric) from public, anon;
grant execute on function public.rain_surcharge_quote_v1(numeric, numeric, numeric) to authenticated, service_role;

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
  if not public.rain_surcharge_account_ok_v1(new.passenger_id) then return new; end if;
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
