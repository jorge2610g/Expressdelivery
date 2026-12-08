-- La app lee sus interruptores desde app_runtime_config. Ahora cada interruptor llega
-- ya resuelto para quien pregunta (entorno de su cuenta + su pais + su zona); sin sesion
-- se resuelve como produccion. Los valores de app_settings para esas claves se ignoran.
create or replace function public.app_runtime_config()
returns jsonb
language sql
security definer
set search_path to 'public'
as $function$
  select jsonb_build_object(
    'settings',(select to_jsonb(s) || public.feature_switches_for_me_v1() from public.app_settings s where s.id=true),
    'services',(select coalesce(jsonb_agg(to_jsonb(c) order by c.sort_order,c.name),'[]'::jsonb)
                from public.service_catalog c where c.enabled=true),
    'security_zones',(select coalesce(jsonb_agg(to_jsonb(z) order by z.severity desc),'[]'::jsonb)
                      from public.security_zones z where z.active=true)
  );
$function$;
