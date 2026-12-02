-- Cupón de primer viaje automático: devuelve el mejor cupón de «solo primer viaje» que el pasajero
-- puede usar ahora, validado con las mismas reglas de validate_benefit_coupon.
create or replace function public.auto_first_trip_coupon_v1(
  p_channel text, p_lat numeric, p_lng numeric, p_category text, p_fare numeric, p_payment_method text)
returns jsonb
language plpgsql stable security definer set search_path to 'public'
as $$
declare
  v_uid uuid := auth.uid();
  v_zone uuid;
  r record;
  v jsonb;
  best jsonb;
begin
  if v_uid is null or not public.is_account_active() then
    return jsonb_build_object('valid', false);
  end if;
  v_zone := public.service_zone_id_for_point(p_lat, p_lng);
  if v_zone is null then return jsonb_build_object('valid', false); end if;

  for r in
    select upper(trim(p.config->>'code')) as code
    from public.benefit_programs p
    where p.channel = p_channel and p.zone_id = v_zone
      and p.program_type = 'coupon' and p.state = 'active'
      and coalesce(p.config->>'first_ride_only', 'false') = 'true'
      and coalesce(trim(p.config->>'code'), '') <> ''
      and (p.starts_at is null or p.starts_at <= now())
      and (p.ends_at is null or p.ends_at > now())
  loop
    begin
      v := public.validate_benefit_coupon(r.code, p_channel, p_lat, p_lng, p_category, p_fare, p_payment_method);
    exception when others then
      continue;
    end;
    if coalesce((v->>'valid')::boolean, false) and coalesce((v->>'discount')::numeric, 0) > 0 then
      if best is null or (v->>'discount')::numeric > (best->>'discount')::numeric then
        best := v;
      end if;
    end if;
  end loop;

  return coalesce(best, jsonb_build_object('valid', false));
end;
$$;
revoke all on function public.auto_first_trip_coupon_v1(text, numeric, numeric, text, numeric, text) from public, anon;
grant execute on function public.auto_first_trip_coupon_v1(text, numeric, numeric, text, numeric, text) to authenticated;
