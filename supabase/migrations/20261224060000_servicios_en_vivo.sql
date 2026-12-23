-- Los servicios se encienden y se apagan al momento en la app abierta.
-- Una fila por ciudad y entorno: solo dice «algo cambió»; la app vuelve a leer.
create table if not exists public.zone_services_live (
  zone_id uuid not null references public.service_zones(id) on delete cascade,
  channel text not null check (channel in ('preview','production')),
  updated_at timestamptz not null default now(),
  primary key (zone_id, channel)
);
alter table public.zone_services_live enable row level security;
revoke all on public.zone_services_live from public, anon, authenticated;
grant select on public.zone_services_live to authenticated;
drop policy if exists zone_services_live_read on public.zone_services_live;
create policy zone_services_live_read on public.zone_services_live
  for select to authenticated using (true);

insert into public.zone_services_live(zone_id,channel)
select z.id,c.channel from public.service_zones z
cross join (values ('preview'),('production')) c(channel)
on conflict do nothing;

-- Argumentos: columnas que importan. Sin cambios en ellas, no avisa.
create or replace function public.zone_services_live_touch_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_row jsonb := case when tg_op='DELETE' then to_jsonb(old) else to_jsonb(new) end;
  v_old jsonb := case when tg_op='UPDATE' then to_jsonb(old) else null end;
  v_zone uuid;
begin
  begin
    if v_old is not null and tg_nargs>0 and not exists(
      select 1 from unnest(tg_argv) k where v_old->k is distinct from v_row->k
    ) then
      return null;
    end if;
    v_zone := nullif(case when tg_table_name='service_zones' then v_row->>'id'
                          else v_row->>'zone_id' end,'')::uuid;
    insert into public.zone_services_live as l(zone_id,channel,updated_at)
    select z.id,c.channel,now()
    from public.service_zones z
    cross join (values ('preview'),('production')) c(channel)
    where (v_zone is null or z.id=v_zone)
      and (v_row->>'channel' is null or c.channel=v_row->>'channel')
    on conflict (zone_id,channel) do update set updated_at=excluded.updated_at
      where l.updated_at is distinct from excluded.updated_at;
  exception when others then
    -- Avisar nunca impide guardar el cambio del panel.
    raise warning 'zone_services_live_touch_v1: %', sqlerrm;
  end;
  return null;
end;
$function$;
revoke all on function public.zone_services_live_touch_v1() from public, anon, authenticated;

create or replace trigger zz_zone_services_live
after insert or update or delete on public.zone_service_catalog_base
for each row execute function public.zone_services_live_touch_v1(
  'enabled','passenger_visible','driver_visible','allow_bidding','allow_fixed_price',
  'scheduled_enabled','sort_order','price_mode','preview_only','coming_soon');
create or replace trigger zz_zone_services_live
after insert or update or delete on public.zone_market_module_env
for each row execute function public.zone_services_live_touch_v1('state');
create or replace trigger zz_zone_services_live
after insert or update or delete on public.zone_service_bar_order
for each row execute function public.zone_services_live_touch_v1('service_order');
create or replace trigger zz_zone_services_live
after insert or update on public.service_zones
for each row execute function public.zone_services_live_touch_v1(
  'active','passenger_landing_order','passenger_landing_order_preview');
create or replace trigger zz_zone_services_live
after insert or update or delete on public.marketplace_zone_settings
for each row execute function public.zone_services_live_touch_v1(
  'preview_enabled','production_enabled');
create or replace trigger zz_zone_services_live
after insert or update on public.marketplace_settings
for each row execute function public.zone_services_live_touch_v1(
  'preview_enabled','production_enabled');
create or replace trigger zz_zone_services_live
after insert or update or delete on public.marketplace_merchants
for each row execute function public.zone_services_live_touch_v1(
  'active','preview_visible','production_visible','category_key','zone_id');
create or replace trigger zz_zone_services_live
after insert or update or delete on public.marketplace_categories
for each row execute function public.zone_services_live_touch_v1(
  'active','preview_visible','production_visible');
create or replace trigger zz_zone_services_live
after insert or update or delete on public.service_catalog
for each row execute function public.zone_services_live_touch_v1(
  'enabled','passenger_visible','driver_visible');

do $pub$
begin
  if not exists(select 1 from pg_publication_tables
                where pubname='supabase_realtime' and schemaname='public'
                  and tablename='zone_services_live') then
    alter publication supabase_realtime add table public.zone_services_live;
  end if;
end;
$pub$;

-- Freno en el servidor (Producción): una pantalla que quedó abierta o una app
-- vieja no pide un servicio que ya se apagó en su ciudad. Los viajes en curso y
-- los repartidores que pide un local no pasan por aquí.
create or replace function public.ride_request_service_active_guard_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_key text; v_order jsonb;
begin
  if new.channel is distinct from 'production' or new.zone_id is null
     or coalesce(new.merchant_courier,false)
     or auth.uid() is distinct from new.passenger_id then
    return new;
  end if;
  v_key := case when new.service_mode='parcel' then 'delivery' else 'ride' end;
  select passenger_landing_order into v_order from public.service_zones where id=new.zone_id;
  if v_order is not null and not (v_order ? v_key) then
    raise exception '%', case v_key when 'delivery'
      then 'Los envíos no están disponibles en tu ciudad por ahora.'
      else 'Los viajes no están disponibles en tu ciudad por ahora.' end
      using errcode='P0001';
  end if;
  return new;
end;
$function$;
revoke all on function public.ride_request_service_active_guard_v1() from public, anon, authenticated;
-- Después de trg_ride_zone_from_pickup, que calcula la ciudad.
create or replace trigger trg_zz_service_active
before insert on public.ride_requests
for each row execute function public.ride_request_service_active_guard_v1();

create or replace function public.marketplace_order_module_active_guard_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
declare v_zone uuid; v_key text; v_order jsonb; v_state text;
begin
  if new.channel is distinct from 'production' then return new; end if;
  select m.zone_id,m.category_key into v_zone,v_key
  from public.marketplace_merchants m where m.id=new.merchant_id;
  v_zone := coalesce(v_zone,new.zone_id);
  if v_zone is null then return new; end if;
  select passenger_landing_order into v_order from public.service_zones where id=v_zone;
  v_state := public.zone_market_modules_state_v1(v_zone,'production')->>v_key;
  if (v_order is not null and not (v_order ? 'market'))
     or (v_state is not null and v_state<>'active') then
    raise exception 'Este servicio no está disponible en tu ciudad por ahora.'
      using errcode='P0001';
  end if;
  return new;
end;
$function$;
revoke all on function public.marketplace_order_module_active_guard_v1() from public, anon, authenticated;
create or replace trigger a3_marketplace_order_module_active
before insert on public.marketplace_orders
for each row execute function public.marketplace_order_module_active_guard_v1();
