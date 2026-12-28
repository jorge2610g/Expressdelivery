-- Orden del propietario: quitar la tarifa nocturna en Prueba. Las tarifas por
-- horario son una sola fila para los dos entornos; `applies_in_preview` permite
-- que una no cuente para las cuentas de Prueba. Producción no cambia.
alter table public.fare_time_rules
  add column if not exists applies_in_preview boolean not null default true;

comment on column public.fare_time_rules.applies_in_preview is
  'false = las cuentas de Prueba pagan la tarifa normal en este horario. No afecta a Producción.';

create or replace function public.effective_fare_rule_at(p_service_key text, p_zone_id uuid, p_at timestamptz, p_price_mode text default 'offer')
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare
  v_base jsonb; v_time public.fare_time_rules%rowtype; v_local timestamp;
  v_service text := nullif(btrim(coalesce(p_service_key, '')), '');
  v_mode text := case when p_price_mode = 'fixed' then 'fixed' else 'offer' end;
begin
  select to_jsonb(x) into v_base from (
    select f.id, f.scope_type, f.service_key, f.zone_id, f.base_fare, f.per_km, f.per_minute,
      f.minimum_fare, f.surge_multiplier, f.commission_percent, f.price_mode
    from public.fare_rules f
    where f.active = true
      and f.price_mode in ('offer', v_mode)
      and ((p_zone_id is not null and f.scope_type = 'zone_service' and f.zone_id = p_zone_id and f.service_key = p_service_key)
        or (f.scope_type = 'service' and f.service_key = p_service_key)
        or f.scope_type = 'global')
    order by case when f.scope_type = 'zone_service' then 3 when f.scope_type = 'service' then 2 else 1 end desc,
             (f.price_mode = v_mode) desc
    limit 1
  ) x;
  if p_zone_id is null or v_service is null then return v_base; end if;
  select p_at at time zone coalesce(z.timezone, 'America/La_Paz') into v_local from public.service_zones z where z.id = p_zone_id;
  if v_local is null then return v_base; end if;
  select t.* into v_time from public.fare_time_rules t
  where t.active and t.zone_id = p_zone_id and t.service_key = v_service
    and public.fare_time_rule_matches(t.start_time, t.end_time, t.days_of_week, v_local) and t.price_mode in ('both', v_mode)
    and (t.applies_in_preview or not public.caller_is_preview_account_v1())
  order by (t.price_mode = v_mode) desc, t.created_at desc, t.id limit 1;
  if not found then return v_base; end if;
  return coalesce(v_base, jsonb_build_object('scope_type','zone_service','service_key',v_service,'zone_id',p_zone_id,'surge_multiplier',1,'commission_percent',0))
    || jsonb_build_object('base_fare',v_time.base_fare,'per_km',v_time.per_km,'per_minute',v_time.per_minute,
       'minimum_fare',v_time.minimum_fare,'time_rule_id',v_time.id,'time_rule_name',v_time.name);
end; $function$;

update public.fare_time_rules set applies_in_preview = false
where name ilike 'Tarifa Nocturna%';
