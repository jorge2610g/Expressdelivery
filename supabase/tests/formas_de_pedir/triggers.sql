-- Los mismos nombres y momentos que en la base: el orden es alfabético.
create trigger a0_moto before insert on public.ride_requests for each row execute function public.moto_plus_request_becomes_express();
create trigger zy_apply_service_fixed_price before insert on public.ride_requests for each row execute function public.apply_service_fixed_price();
create trigger zzz_ride_recommended_fare_floor before insert or update of category,pickup_latitude,pickup_longitude,
  route_distance_km,route_duration_minutes,proposed_fare,channel on public.ride_requests
  for each row execute function public.enforce_ride_recommended_fare_floor();
create trigger zzzz_guard_extra_moto_trip before insert on public.ride_requests for each row execute function public.guard_extra_moto_trip();
create trigger zzzzz_apply_rain_surcharge before insert on public.ride_requests for each row execute function public.apply_rain_surcharge();
