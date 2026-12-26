-- Bolivia: sin plan se puede deber hasta Bs 5, antes 10 (propietario, 2026-12-26).
-- Es el valor de fábrica; el panel lo puede cambiar por ciudad. Chile sigue en CLP 1400.
create or replace function public.driver_work_settings_v1(p_zone_id uuid, p_channel text)
returns table(percent numeric, debt_limit numeric, min_commission numeric, parcels boolean,
              version integer, currency text, country_code text)
language sql stable security definer set search_path to 'public' as $function$
  select coalesce(s.commission_percent, 10),
         coalesce(s.debt_limit, case when upper(z.currency_code) = 'CLP' then 1400 else 5 end),
         -- La comisión más chica posible en la ciudad; sin tarifa fija, 0.
         coalesce(round(
           (select min(f.minimum_fare) from public.fare_rules f
             where f.active and f.scope_type = 'zone_service' and f.zone_id = z.id
               and f.price_mode = 'fixed' and f.service_key not like 'parcel%' and f.minimum_fare > 0)
           * coalesce(s.commission_percent, 10) / 100,
           case when upper(z.currency_code) = 'CLP' then 0 else 2 end), 0),
         coalesce(s.parcels_commission, false), coalesce(s.version, 0),
         upper(z.currency_code), z.country_code
    from public.service_zones z
    left join public.driver_work_settings s on s.zone_id = z.id and s.channel = p_channel
   where z.id = p_zone_id
$function$;
