-- Los cupones disponibles ahora dicen de dónde vienen (regalo, ganado, código) y cuándo vencen,
-- para que la ventana de cupones del pasajero los muestre con su origen.
-- Solo agrega dos campos a la respuesta; las reglas de validación no cambian.
create or replace function public.available_coupons_v1(
  p_channel text, p_lat numeric, p_lng numeric, p_category text, p_fare numeric, p_payment_method text
) returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid := auth.uid();
  v_zone uuid;
  r record;
  v jsonb;
  out jsonb := '[]'::jsonb;
begin
  if v_uid is null or not public.is_account_active() then return '[]'::jsonb; end if;
  if not public.feature_switch_enabled_v1('passenger_available_coupons_enabled', auth.uid()) then
    return '[]'::jsonb;
  end if;
  v_zone := public.service_zone_id_for_point(p_lat, p_lng);
  if v_zone is null then return '[]'::jsonb; end if;

  for r in
    select upper(trim(p.config->>'code')) as code, p.config->>'discount_type' as discount_type,
           nullif(p.config->>'value','')::numeric as value, 'program'::text as kind,
           'code'::text as source, p.ends_at as expires_at
      from public.benefit_programs p
     where p.channel = p_channel and p.zone_id = v_zone
       and p.program_type = 'coupon' and p.state = 'active'
       and coalesce(p.config->>'auto_apply', 'false') = 'true'
       and coalesce(trim(p.config->>'code'), '') <> ''
       and (p.starts_at is null or p.starts_at <= now())
       and (p.ends_at is null or p.ends_at > now())
    union all
    select upper(c.code), c.discount_type, c.value, 'user', c.source_type, c.expires_at
      from public.benefit_user_coupons c
     where c.user_id = v_uid and c.zone_id = v_zone and c.channel = p_channel
       and c.state = 'available' and c.expires_at > now()
  loop
    begin
      v := public.validate_benefit_coupon(r.code, p_channel, p_lat, p_lng, p_category, p_fare, p_payment_method);
    exception when others then
      continue;
    end;
    if coalesce((v->>'valid')::boolean, false) and coalesce((v->>'discount')::numeric, 0) > 0 then
      out := out || jsonb_build_array(jsonb_build_object(
        'code', r.code, 'kind', r.kind, 'source', r.source, 'expires_at', r.expires_at,
        'discount_type', r.discount_type, 'value', r.value,
        'discount', (v->>'discount')::numeric, 'name', v->>'name', 'currency', v->>'currency'));
    end if;
  end loop;
  return out;
end;
$function$;
