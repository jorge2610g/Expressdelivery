-- Servicios activos en la zona y el entorno, para no nombrar en el panel los que están apagados.
create or replace function public.admin_zone_services_v1(p_channel text, p_zone_id uuid) returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare v_channel text := public.admin_assert_environment(p_channel); v_zone uuid := public.admin_effective_zone_id(p_zone_id); v_order jsonb;
begin
  select coalesce(case when v_channel = 'preview' then z.passenger_landing_order_preview end, z.passenger_landing_order, '[]'::jsonb) into v_order
  from public.service_zones z where z.id = v_zone;
  return (select coalesce(jsonb_agg(s.k order by s.n), '[]'::jsonb) from (values
      ('viaje', 1, v_order ? 'ride'), ('envio', 2, v_order ? 'delivery'),
      ('rest', 3, v_order ? 'market' and exists (select 1 from public.marketplace_categories c where c.category_key = 'restaurants' and c.active and case v_channel when 'preview' then c.preview_visible else c.production_visible end)),
      ('super', 4, v_order ? 'market' and exists (select 1 from public.marketplace_categories c where c.category_key = 'markets' and c.active and case v_channel when 'preview' then c.preview_visible else c.production_visible end))) s(k, n, activo)
    where s.activo);
end $$;
revoke all on function public.admin_zone_services_v1(text,uuid) from public, anon;
grant execute on function public.admin_zone_services_v1(text,uuid) to authenticated;
