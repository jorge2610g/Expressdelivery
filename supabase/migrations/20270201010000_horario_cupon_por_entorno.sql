-- El horario de un cupón salía del primer programa con ese código, sin mirar el
-- entorno: MIPRIMERVIAJE de Producción usaba el de Prueba, que no tiene horas.
create or replace function public.coupon_window_settings_v1(p_zone_id uuid, p_code text)
returns jsonb
language sql
stable security definer
set search_path to 'public'
as $function$
  select coalesce(
    (select p.config from public.benefit_programs p
      where p.zone_id = p_zone_id and p.program_type = 'coupon' and p.state = 'active'
        and p.channel = public.feature_switch_env_v1(auth.uid())
        and upper(coalesce(p.config->>'code', '')) = upper(coalesce(p_code, ''))
      order by (p.ends_at is null or p.ends_at > now()) desc, p.created_at desc
      limit 1),
    (select bp.config from public.benefit_user_coupons c
      join public.benefit_programs bp on bp.id = c.program_id
      where c.zone_id = p_zone_id and upper(c.code) = upper(coalesce(p_code, ''))
      limit 1),
    '{}'::jsonb);
$function$;
