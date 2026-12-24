-- Inicio con los 4 servicios (propietario, 2026-12-24): secciones debajo del mapa, editables en el
-- panel, «Restaurantes y Súper › Portada y categorías › General». ESPECIFICACION.md 4.1.0a.
--
-- Tabla propia, por zona y entorno. No se tocan marketplace_home_sections ni marketplace_banners:
-- los siguen leyendo las apps instaladas. La app muestra esto solo con Viajes, Envíos, Restaurante
-- y Súper activos; el servidor exige además que las dos portadas estén disponibles.

create table if not exists public.passenger_home_sections (
  id uuid primary key default gen_random_uuid(),
  zone_id uuid not null references public.service_zones(id) on delete cascade,
  environment text not null check (environment in ('preview','production')),
  kind text not null check (kind in ('banners','categories','merchants','products')),
  service_key text check (service_key in ('restaurants','markets')),
  rule text not null default 'all',
  title text not null,
  subtitle text,
  item_ids uuid[] not null default '{}',
  banners jsonb not null default '[]'::jsonb check (jsonb_typeof(banners)='array'),
  sort_order integer not null default 100,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint passenger_home_sections_regla check (
    (kind='banners' and service_key is null and rule='all')
    or (kind='categories' and service_key is not null and rule='all')
    or (kind='merchants' and service_key is not null and rule in ('rating','nearest','popular','manual'))
    or (kind='products' and service_key is not null and rule in ('deals','popular','lowest_price','manual'))
  )
);
create index if not exists passenger_home_sections_zona_idx
  on public.passenger_home_sections(zone_id,environment,sort_order);
alter table public.passenger_home_sections enable row level security;
revoke all on public.passenger_home_sections from anon,authenticated;

-- Las 8 secciones de fábrica, para las zonas de hoy y las que se creen.
create or replace function public.passenger_home_sections_seed(p_zone_id uuid)
returns void
language sql
security definer
set search_path to 'public'
as $function$
  insert into public.passenger_home_sections(zone_id,environment,kind,service_key,rule,title,subtitle,sort_order)
  select p_zone_id,e.environment,s.kind,s.service_key,s.rule,s.title,s.subtitle,s.sort_order
  from (values ('preview'),('production')) e(environment)
  cross join (values
    ('banners',null,'all','Banners principales',null,10),
    ('categories','restaurants','all','¿Qué se te antoja?',null,20),
    ('merchants','restaurants','rating','Restaurantes destacados','Mejor calificados por los clientes',30),
    ('products','restaurants','deals','Descuentos en restaurantes','Platos con precio rebajado',40),
    ('banners',null,'all','Banner publicitario',null,50),
    ('products','markets','deals','Ofertas del súper','Precios rebajados por tiempo limitado',60),
    ('categories','markets','all','Pasillos del súper',null,70),
    ('merchants','markets','nearest','Supermercados cerca de ti',null,80)
  ) s(kind,service_key,rule,title,subtitle,sort_order)
  where not exists(
    select 1 from public.passenger_home_sections h
    where h.zone_id=p_zone_id and h.environment=e.environment
  );
$function$;
revoke all on function public.passenger_home_sections_seed(uuid) from public,anon,authenticated;

create or replace function public.passenger_home_sections_new_zone()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  perform public.passenger_home_sections_seed(new.id);
  return new;
end;
$function$;
revoke all on function public.passenger_home_sections_new_zone() from public,anon,authenticated;
drop trigger if exists passenger_home_sections_new_zone on public.service_zones;
create trigger passenger_home_sections_new_zone
  after insert on public.service_zones
  for each row execute function public.passenger_home_sections_new_zone();

select public.passenger_home_sections_seed(z.id) from public.service_zones z;

-- En Prueba se copian los anuncios que ya tienen las portadas, para verlo con contenido.
update public.passenger_home_sections h
set banners=coalesce((
  select jsonb_agg(jsonb_build_object(
      'title',b.title,'cta_label',b.cta_label,'image_url',b.image_url,'merchant_id',b.merchant_id)
    order by b.merchant_category_key desc,b.sort_order)
  from public.marketplace_banners b
  join public.marketplace_merchants m on m.id=b.merchant_id and m.zone_id=h.zone_id
  where b.active and b.preview_visible
),'[]'::jsonb)
where h.environment='preview' and h.kind='banners' and h.sort_order=10;

create or replace function public.passenger_home_feed_v1(
  p_channel text default 'production',
  p_zone_id uuid default null,
  p_lat numeric default null,
  p_lng numeric default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_env text := case when lower(coalesce(p_channel,'production'))='preview' then 'preview' else 'production' end;
  v_cover jsonb;
  v_covers jsonb;
  v_items jsonb;
  v_out jsonb := '[]'::jsonb;
  v_zone uuid;
  s public.passenger_home_sections%rowtype;
begin
  -- Cada portada valida la sesión, la zona y si el servicio está disponible.
  v_cover := public.marketplace_service_cover_v1('restaurants',v_env,p_zone_id);
  if coalesce((v_cover->>'enabled')::boolean,false) is not true then
    return jsonb_build_object('enabled',false,'sections','[]'::jsonb);
  end if;
  v_zone := (v_cover->>'zone_id')::uuid;
  v_covers := jsonb_build_object('restaurants',v_cover);
  v_cover := public.marketplace_service_cover_v1('markets',v_env,v_zone);
  if coalesce((v_cover->>'enabled')::boolean,false) is not true then
    return jsonb_build_object('enabled',false,'sections','[]'::jsonb);
  end if;
  v_covers := v_covers || jsonb_build_object('markets',v_cover);

  for s in
    select * from public.passenger_home_sections h
    where h.zone_id=v_zone and h.environment=v_env and h.active
    order by h.sort_order,h.created_at
  loop
    v_items := '[]'::jsonb;
    if s.kind='banners' then
      select coalesce(jsonb_agg(jsonb_build_object(
          'title',b.value->>'title','cta_label',b.value->>'cta_label',
          'merchant_id',m.id,'merchant_name',m.name,'category_key',m.category_key,
          'image_url',coalesce(nullif(b.value->>'image_url',''),nullif(m.cover_image_url,''),nullif(m.image_url,'')))
        order by b.ordinality),'[]'::jsonb)
      into v_items
      from jsonb_array_elements(s.banners) with ordinality b
      left join public.marketplace_merchants m
        on m.id=nullif(b.value->>'merchant_id','')::uuid
       and m.active and m.zone_id=v_zone and m.category_key in ('restaurants','markets')
       and case when v_env='preview' then m.preview_visible else m.production_visible end
      where (nullif(b.value->>'merchant_id','') is null or m.id is not null)
        and coalesce(nullif(b.value->>'starts_at','')::timestamptz,now())<=now()
        and coalesce(nullif(b.value->>'ends_at','')::timestamptz,'infinity')>now();
    else
      v_cover := v_covers->s.service_key;
      if s.kind='categories' then
        v_items := v_cover->'categories';
      elsif s.kind='products' then
        select coalesce(jsonb_agg(x.p order by x.n),'[]'::jsonb) into v_items from (
          select p.value as p,row_number() over (order by
            case when s.rule='manual' then array_position(s.item_ids,(p.value->>'id')::uuid) end,
            case when s.rule='deals' then -(p.value->>'discount_percent')::numeric end,
            case when s.rule='lowest_price' then (p.value->>'effective_price')::numeric end,
            p.ordinality) as n
          from jsonb_array_elements(v_cover->'featured_products') with ordinality p
          where case s.rule
            when 'manual' then (p.value->>'id')::uuid=any(s.item_ids)
            when 'deals' then (p.value->>'discount_percent')::numeric>0
            when 'popular' then (p.value->>'sold_recent')::numeric>0
            else true end
          order by n limit 12
        ) x;
      else
        select coalesce(jsonb_agg(x.m order by x.n),'[]'::jsonb) into v_items from (
          select (m.value-'search_terms')||jsonb_build_object('top_discount',coalesce(d.off,0)) as m,
            row_number() over (order by
              case when s.rule='manual' then array_position(s.item_ids,(m.value->>'id')::uuid) end,
              case when s.rule='rating' then -coalesce((m.value->>'rating')::numeric,0) end,
              case when s.rule='popular' then -coalesce(d.sold,0) end,
              case when s.rule='nearest' and p_lat is not null and p_lng is not null then
                (g.latitude-p_lat)^2+((g.longitude-p_lng)*cos(radians(p_lat)))^2 end nulls last,
              (m.value->>'eta_max_minutes')::numeric nulls last,
              m.ordinality) as n
          from jsonb_array_elements(v_cover->'merchants') with ordinality m
          join public.marketplace_merchants g on g.id=(m.value->>'id')::uuid
          left join (
            select p.value->>'merchant_id' as id,max((p.value->>'discount_percent')::numeric) as off,
                   sum((p.value->>'sold_recent')::numeric) as sold
            from jsonb_array_elements(v_cover->'featured_products') p group by 1
          ) d on d.id=m.value->>'id'
          where s.rule<>'manual' or (m.value->>'id')::uuid=any(s.item_ids)
          order by n limit 12
        ) x;
      end if;
    end if;
    -- Una sección sin datos no se muestra.
    if jsonb_array_length(coalesce(v_items,'[]'::jsonb))>0 then
      v_out := v_out || jsonb_build_array(jsonb_build_object(
        'id',s.id,'kind',s.kind,'service_key',s.service_key,'rule',s.rule,
        'title',s.title,'subtitle',s.subtitle,'items',v_items));
    end if;
  end loop;
  return jsonb_build_object('enabled',true,'zone_id',v_zone,'sections',v_out);
end;
$function$;
revoke all on function public.passenger_home_feed_v1(text,uuid,numeric,numeric) from public,anon;
grant execute on function public.passenger_home_feed_v1(text,uuid,numeric,numeric) to authenticated;

-- Panel ----------------------------------------------------------------------------------------

create or replace function public.admin_home_sections_list(p_channel text,p_zone_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_env text := public.admin_assert_environment(p_channel);
  v_zone uuid := public.admin_scope_zone(p_zone_id);
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  return coalesce((
    select jsonb_agg(to_jsonb(h) order by h.sort_order,h.created_at)
    from public.passenger_home_sections h
    where h.zone_id=v_zone and h.environment=v_env
  ),'[]'::jsonb);
end;
$function$;

create or replace function public.admin_home_section_save(
  p_id uuid,
  p_channel text,
  p_zone_id uuid,
  p_kind text,
  p_service_key text,
  p_rule text,
  p_title text,
  p_subtitle text default null,
  p_item_ids uuid[] default '{}',
  p_banners jsonb default '[]'::jsonb,
  p_active boolean default true
)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_env text := public.admin_assert_environment(p_channel);
  v_zone uuid := public.admin_scope_zone(p_zone_id);
  v_banners jsonb := case when p_kind='banners' then coalesce(p_banners,'[]'::jsonb) else '[]'::jsonb end;
  v_items uuid[] := case when p_rule='manual' then coalesce(p_item_ids,'{}') else '{}'::uuid[] end;
  v_id uuid;
  b jsonb;
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  if v_zone is null then raise exception 'Elige una ciudad'; end if;
  if nullif(trim(coalesce(p_title,'')),'') is null then raise exception 'Escribe el título'; end if;
  if jsonb_typeof(v_banners)<>'array' or jsonb_array_length(v_banners)>10 then
    raise exception 'Puedes poner hasta 10 banners';
  end if;
  for b in select value from jsonb_array_elements(v_banners) loop
    if nullif(trim(coalesce(b->>'title','')),'') is null then
      raise exception 'Escribe la frase del banner';
    end if;
    if nullif(b->>'merchant_id','') is not null and not exists(
      select 1 from public.marketplace_merchants m
      where m.id=(b->>'merchant_id')::uuid and m.zone_id=v_zone
        and m.category_key in ('restaurants','markets')
    ) then raise exception 'El local del banner no es de esta ciudad'; end if;
    if nullif(b->>'starts_at','') is not null and nullif(b->>'ends_at','') is not null
       and (b->>'ends_at')::timestamptz<=(b->>'starts_at')::timestamptz then
      raise exception 'La fecha final debe ser posterior a la inicial';
    end if;
  end loop;

  if p_id is null then
    insert into public.passenger_home_sections(
      zone_id,environment,kind,service_key,rule,title,subtitle,item_ids,banners,active,sort_order)
    select v_zone,v_env,p_kind,case when p_kind='banners' then null else p_service_key end,
      case when p_kind in ('banners','categories') then 'all' else p_rule end,
      trim(p_title),nullif(trim(coalesce(p_subtitle,'')),''),v_items,v_banners,coalesce(p_active,true),
      coalesce(max(h.sort_order),0)+10
    from public.passenger_home_sections h
    where h.zone_id=v_zone and h.environment=v_env
    returning id into v_id;
  else
    update public.passenger_home_sections
    set kind=p_kind,
        service_key=case when p_kind='banners' then null else p_service_key end,
        rule=case when p_kind in ('banners','categories') then 'all' else p_rule end,
        title=trim(p_title),subtitle=nullif(trim(coalesce(p_subtitle,'')),''),
        item_ids=v_items,banners=v_banners,active=coalesce(p_active,true),updated_at=now()
    where id=p_id and zone_id=v_zone and environment=v_env
    returning id into v_id;
    if v_id is null then raise exception 'Sección no encontrada'; end if;
  end if;
  return v_id;
end;
$function$;

create or replace function public.admin_home_sections_order(p_channel text,p_zone_id uuid,p_ids uuid[])
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_env text := public.admin_assert_environment(p_channel);
  v_zone uuid := public.admin_scope_zone(p_zone_id);
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  update public.passenger_home_sections h
  set sort_order=o.n*10,updated_at=now()
  from unnest(p_ids) with ordinality o(id,n)
  where h.id=o.id and h.zone_id=v_zone and h.environment=v_env;
end;
$function$;

create or replace function public.admin_home_section_delete(p_channel text,p_zone_id uuid,p_id uuid)
returns void
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_env text := public.admin_assert_environment(p_channel);
  v_zone uuid := public.admin_scope_zone(p_zone_id);
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  delete from public.passenger_home_sections
  where id=p_id and zone_id=v_zone and environment=v_env;
  if not found then raise exception 'Sección no encontrada'; end if;
end;
$function$;

revoke all on function public.admin_home_sections_list(text,uuid) from public,anon;
revoke all on function public.admin_home_section_save(uuid,text,uuid,text,text,text,text,text,uuid[],jsonb,boolean) from public,anon;
revoke all on function public.admin_home_sections_order(text,uuid,uuid[]) from public,anon;
revoke all on function public.admin_home_section_delete(text,uuid,uuid) from public,anon;
grant execute on function public.admin_home_sections_list(text,uuid) to authenticated;
grant execute on function public.admin_home_section_save(uuid,text,uuid,text,text,text,text,text,uuid[],jsonb,boolean) to authenticated;
grant execute on function public.admin_home_sections_order(text,uuid,uuid[]) to authenticated;
grant execute on function public.admin_home_section_delete(text,uuid,uuid) to authenticated;
