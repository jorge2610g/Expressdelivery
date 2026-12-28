-- Orden del propietario: los cobros de Prueba y Producción van siempre separados,
-- con la misma información de partida. Hasta hoy tarifas, tarifas por horario,
-- zonas especiales y tramos eran una sola fila para los dos entornos.
-- Producción conserva sus filas; Prueba recibe una copia propia.

alter table public.fare_rules add column channel text not null default 'production' check (channel in ('preview','production'));
alter table public.fare_time_rules add column channel text not null default 'production' check (channel in ('preview','production'));
alter table public.fare_special_zones add column channel text not null default 'production' check (channel in ('preview','production'));
alter table public.zone_distance_fare_steps add column channel text not null default 'production' check (channel in ('preview','production'));

drop index public.fare_rules_global_unique;
drop index public.fare_rules_zone_service_unique;
drop index public.fare_rules_service_unique;
create unique index fare_rules_global_unique on public.fare_rules (channel) where scope_type = 'global';
create unique index fare_rules_zone_service_unique on public.fare_rules (channel, zone_id, service_key, price_mode) where scope_type = 'zone_service';
create unique index fare_rules_service_unique on public.fare_rules (channel, service_key, price_mode) where scope_type = 'service';
alter table public.zone_distance_fare_steps drop constraint zone_distance_fare_steps_pkey;
alter table public.zone_distance_fare_steps add primary key (channel, zone_id, service_key, up_to_km);
drop index public.zone_distance_fare_steps_lookup;

insert into public.fare_rules(channel,scope_type,service_key,zone_id,base_fare,per_km,per_minute,minimum_fare,surge_multiplier,commission_percent,active,price_mode)
select 'preview',scope_type,service_key,zone_id,base_fare,per_km,per_minute,minimum_fare,surge_multiplier,commission_percent,active,price_mode from public.fare_rules;
-- La nocturna queda copiada pero apagada en Prueba, como pidió el propietario.
insert into public.fare_time_rules(channel,zone_id,service_key,name,start_time,end_time,days_of_week,base_fare,per_km,per_minute,minimum_fare,active,price_mode)
select 'preview',zone_id,service_key,name,start_time,end_time,days_of_week,base_fare,per_km,per_minute,minimum_fare,active and applies_in_preview,price_mode from public.fare_time_rules;
insert into public.fare_special_zones(channel,zone_id,name,zone_type,service_key,polygon,fixed_fare,priority,active,per_km,price_mode)
select 'preview',zone_id,name,zone_type,service_key,polygon,fixed_fare,priority,active,per_km,price_mode from public.fare_special_zones;
insert into public.zone_distance_fare_steps(channel,zone_id,service_key,up_to_km,fare)
select 'preview',zone_id,service_key,up_to_km,fare from public.zone_distance_fare_steps;

-- De qué entorno son los precios: el del pedido si se fijó, o el de la cuenta.
create or replace function public.fare_channel_v1()
returns text language sql stable security definer set search_path to 'public' as $function$
  select public.normalize_runtime_channel(coalesce(
    nullif(current_setting('app.fare_channel', true), ''), public.feature_switch_env_v1(auth.uid())));
$function$;
revoke all on function public.fare_channel_v1() from public, anon;
grant execute on function public.fare_channel_v1() to authenticated, service_role;

-- Una ciudad o servicio nuevo en Producción llega también a Prueba si allí no tiene tarifa.
-- Cambiar después una tarifa no toca la del otro entorno.
create or replace function public.fare_rules_seed_preview_v1()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
begin
  insert into public.fare_rules(channel,scope_type,service_key,zone_id,base_fare,per_km,per_minute,minimum_fare,surge_multiplier,commission_percent,active,price_mode)
  values('preview',new.scope_type,new.service_key,new.zone_id,new.base_fare,new.per_km,new.per_minute,new.minimum_fare,new.surge_multiplier,new.commission_percent,new.active,new.price_mode)
  on conflict do nothing;
  return null;
end $function$;
revoke all on function public.fare_rules_seed_preview_v1() from public, anon, authenticated;
create trigger fare_rules_seed_preview after insert on public.fare_rules
for each row when (new.channel = 'production') execute function public.fare_rules_seed_preview_v1();

-- Cambia un trozo exacto de una función en uso. Si no está tal cual, falla todo.
create function pg_temp.parche(p_fn text, variadic p_pares text[]) returns void language plpgsql as $p$
declare f oid; d text; firma text; i int;
begin
  select oid, pg_get_functiondef(oid), oid::regprocedure::text into strict f, d, firma
    from pg_proc where pronamespace = 'public'::regnamespace and proname = p_fn;
  for i in 1..cardinality(p_pares) by 2 loop
    if position(p_pares[i] in d) = 0 then raise exception 'Parche % no encaja en %', (i + 1) / 2, p_fn; end if;
    d := replace(d, p_pares[i], p_pares[i + 1]);
  end loop;
  if split_part(d, 'RETURNS', 1) <> split_part(pg_get_functiondef(f), 'RETURNS', 1) then
    execute 'drop function ' || firma;
  end if;
  execute d;
  select oid::regprocedure::text into strict firma from pg_proc where pronamespace = 'public'::regnamespace and proname = p_fn;
  if p_fn like 'admin%' then
    execute format('revoke all on function %s from public, anon', firma);
    execute format('grant execute on function %s to authenticated, service_role', firma);
  end if;
end $p$;

-- Cotización: cada cuenta (o pedido) usa los precios de su entorno.
select pg_temp.parche('effective_fare_rule_at',
  $$  v_mode text := case$$, $$  v_channel text := public.fare_channel_v1();
  v_mode text := case$$,
  $$where f.active = true$$, $$where f.active = true and f.channel = v_channel$$,
  $$where t.active and$$, $$where t.active and t.channel = v_channel and$$,
  $$
    and (t.applies_in_preview or not public.caller_is_preview_account_v1())$$, '');
select pg_temp.parche('special_fare_for_route',
  $$where s.active=true and$$, $$where s.active=true and s.channel=public.fare_channel_v1() and$$);
select pg_temp.parche('quote_service_fare_for_location_base',
  $$where t.zone_id=v_zone_id$$, $$where t.channel=public.fare_channel_v1() and t.zone_id=v_zone_id$$);
select pg_temp.parche('dynamic_pricing_quote_internal',
  $$v_channel text:='production';$$, $$v_channel text:=public.normalize_runtime_channel(p_channel);
  v_prev text:=coalesce(current_setting('app.fare_channel',true),'');$$,
  $$  if p_pickup_lat is not null and p_pickup_lng is not null then$$, $$  -- Los precios salen del entorno del pedido, no del de quien llama.
  perform set_config('app.fare_channel',v_channel,true);
  if p_pickup_lat is not null and p_pickup_lng is not null then$$,
  $$  v_base_amount:=coalesce($$, $$  perform set_config('app.fare_channel',v_prev,true);
  v_base_amount:=coalesce($$);
select pg_temp.parche('quote_service_fare_for_location',
  $$v_channel text := 'production';$$, $$v_channel text := public.fare_channel_v1();$$);
select pg_temp.parche('dynamic_pricing_quote',
  $$v_channel text:=case when p_preview then 'preview' else 'production' end;$$, $$v_channel text:=public.fare_channel_v1();$$);
select pg_temp.parche('special_fare_for_my_route',
  $$ v_increment:=public.fare_rounding$$, $$ v_channel:=public.fare_channel_v1();
 v_increment:=public.fare_rounding$$);
select pg_temp.parche('apply_special_fixed_fare',
  $$v_special jsonb;$$, $$v_special jsonb; v_prev text:=coalesce(current_setting('app.fare_channel',true),'');$$,
  $$  v_special:=$$, $$  perform set_config('app.fare_channel',public.normalize_runtime_channel(new.channel),true);
  v_special:=$$,
  $$  if v_special is null$$, $$  perform set_config('app.fare_channel',v_prev,true);
  if v_special is null$$);
select pg_temp.parche(n, $$where f.scope_type = 'zone_service'$$,
  $$where f.channel = public.normalize_runtime_channel(p_channel) and f.scope_type = 'zone_service'$$)
from unnest(array['marketplace_shipment_fee_internal','marketplace_courier_fee_internal']) n;
select pg_temp.parche('enforce_ride_recommended_fare_floor',
  $$where f.scope_type='zone_service'$$, $$where f.channel=new.channel and f.scope_type='zone_service'$$);
select pg_temp.parche('apply_service_fixed_price',
  $$where f.scope_type = 'zone_service'$$, $$where f.channel = new.channel and f.scope_type = 'zone_service'$$);
select pg_temp.parche('driver_work_settings_v1',
  $$where f.active and$$, $$where f.active and f.channel = p_channel and$$);

-- Panel: cada entorno ve y guarda lo suyo. Sin entorno, Producción (panel anterior).
select pg_temp.parche('admin_fare_list',
  $$admin_fare_list()$$, $$admin_fare_list(p_channel text DEFAULT 'production'::text)$$,
  $$  return ($$, $$  perform public.admin_assert_environment(p_channel);
  return ($$,
  $$on z.id=f.zone_id$$, $$on z.id=f.zone_id
    where f.channel=p_channel$$);
select pg_temp.parche('admin_upsert_fare_rule',
  $$p_price_mode text DEFAULT 'offer'::text)$$, $$p_price_mode text DEFAULT 'offer'::text, p_channel text DEFAULT 'production'::text)$$,
  $$admin_assert_environment('production')$$, $$admin_assert_environment(p_channel)$$,
  $$commission_percent, active, price_mode)$$, $$commission_percent, active, price_mode, channel)$$,
  $$coalesce(p_active,true), v_mode)$$, $$coalesce(p_active,true), v_mode, p_channel)$$,
  $$where id=p_id returning$$, $$where id=p_id and channel=p_channel returning$$);
select pg_temp.parche('admin_special_fare_list',
  $$(p_zone_id uuid)$$, $$(p_zone_id uuid, p_channel text DEFAULT 'production'::text)$$,
  $$  return ($$, $$  perform public.admin_assert_environment(p_channel);
  return ($$,
  $$where s.zone_id=p_zone_id$$, $$where s.zone_id=p_zone_id and s.channel=p_channel$$);
select pg_temp.parche('admin_upsert_special_fare_zone',
  $$p_price_mode text DEFAULT NULL::text)$$, $$p_price_mode text DEFAULT NULL::text, p_channel text DEFAULT 'production'::text)$$,
  $$admin_assert_environment('production')$$, $$admin_assert_environment(p_channel)$$,
  $$fixed_fare,per_km,priority,active)$$, $$fixed_fare,per_km,priority,active,channel)$$,
  $$coalesce(p_priority,100),coalesce(p_active,true))$$, $$coalesce(p_priority,100),coalesce(p_active,true),p_channel)$$,
  $$where id=p_id$$, $$where id=p_id and channel=p_channel$$,
  $$jsonb_build_object('zone_id',v_row.zone_id,$$, $$jsonb_build_object('zone_id',v_row.zone_id,'channel',v_row.channel,$$);
select pg_temp.parche('admin_fare_time_rules_list',
  $$where t.zone_id = p_zone_id$$, $$where t.channel = p_channel and t.zone_id = p_zone_id$$);
select pg_temp.parche('admin_fare_time_rule_upsert',
  $$admin_assert_environment('production')$$, $$admin_assert_environment(p_channel)$$,
  $$  if p_channel is distinct from 'production' then
    raise exception 'Las tarifas por horario solo se guardan en Producción';
  end if;
$$, '',
  $$where t.zone_id = p_zone_id$$, $$where t.channel = p_channel and t.zone_id = p_zone_id$$,
  $$minimum_fare, active, price_mode)$$, $$minimum_fare, active, price_mode, channel)$$,
  $$v_minimum, v_active, v_mode)$$, $$v_minimum, v_active, v_mode, p_channel)$$,
  $$where id = p_id and zone_id$$, $$where channel = p_channel and id = p_id and zone_id$$,
  $$'zone_id', p_zone_id, 'service_key'$$, $$'zone_id', p_zone_id, 'channel', p_channel, 'service_key'$$,
  $$v_service, 'production')$$, $$v_service, p_channel)$$);
select pg_temp.parche('admin_fare_time_rule_delete',
  $$admin_assert_environment('production')$$, $$admin_assert_environment(p_channel)$$,
  $$  if p_channel is distinct from 'production' then
    raise exception 'Las tarifas por horario solo se borran en Producción';
  end if;
$$, '',
  $$where id = p_id$$, $$where channel = p_channel and id = p_id$$,
  $$'zone_id', v_row.zone_id,$$, $$'zone_id', v_row.zone_id, 'channel', v_row.channel,$$);
select pg_temp.parche('admin_distance_fare_steps_get',
  $$where zone_id=p_zone_id and service_key$$, $$where channel=p_channel and zone_id=p_zone_id and service_key$$);
select pg_temp.parche('admin_distance_fare_steps_replace',
  $$Shared business configuration: both Admin sites edit the same fare steps.$$, $$Cada entorno guarda sus propios tramos.$$,
  $$where zone_id=p_zone_id and service_key$$, $$where channel=p_channel and zone_id=p_zone_id and service_key$$,
  $$(zone_id,service_key,up_to_km,fare)$$, $$(channel,zone_id,service_key,up_to_km,fare)$$,
  $$values(p_zone_id,p_service_key,$$, $$values(p_channel,p_zone_id,p_service_key,$$);
select pg_temp.parche('admin_operator_fare_list',
  $$where f.scope_type='zone_service'$$, $$where f.channel='production' and f.scope_type='zone_service'$$);
select pg_temp.parche('admin_operator_upsert_fare_rule',
  $$where f.id=p_id and$$, $$where f.channel='production' and f.id=p_id and$$,
  $$where id=p_id and zone_id=v_zone$$, $$where channel='production' and id=p_id and zone_id=v_zone$$);

alter table public.fare_time_rules drop column applies_in_preview;
