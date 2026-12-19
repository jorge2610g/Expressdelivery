-- Cupón personal de primer viaje en automático (pedido del propietario, 2026-12-19).
-- Antes solo se aplicaban solos los cupones de programa con auto_apply (MIPRIMERVIAJE),
-- que exigen que sea el primer viaje. Ahora también se aplica solo un cupón personal
-- (benefit_user_coupons) que el panel o soporte le asignó al pasajero desde un programa
-- de primer viaje (config.trigger_type = 'first_trip'), en su zona y entorno.
-- Se valida con validate_benefit_coupon, igual que un código escrito a mano; se elige el
-- de mayor descuento. El pasajero puede quitarlo en el botón de cupón.

CREATE OR REPLACE FUNCTION public.auto_first_trip_coupon_v1(p_channel text, p_lat numeric, p_lng numeric, p_category text, p_fare numeric, p_payment_method text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
      and coalesce(p.config->>'auto_apply', 'false') = 'true'
      and coalesce(trim(p.config->>'code'), '') <> ''
      and (p.starts_at is null or p.starts_at <= now())
      and (p.ends_at is null or p.ends_at > now())
    union all
    select c.code
    from public.benefit_user_coupons c
    join public.benefit_programs p on p.id = c.program_id
    where c.user_id = v_uid and c.channel = p_channel and c.zone_id = v_zone
      and c.state = 'available' and c.expires_at > now()
      and p.config->>'trigger_type' = 'first_trip'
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
$function$;
