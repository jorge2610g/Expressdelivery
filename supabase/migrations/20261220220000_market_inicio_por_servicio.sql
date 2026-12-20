-- Market: inicio propio para Restaurantes y Supermercado (2026-12-20).
-- Migración nueva, SIN aplicar (la aplica quien coordina).
--
-- Banners, secciones del inicio y categorías pasan a poder configurarse por
-- servicio (marketplace_categories.category_key: restaurants, markets, ...).
-- Los banners y secciones sin servicio (merchant_category_key null) siguen
-- saliendo solo en el inicio general. Cambio de diseño/contenido, sin interruptor.
--
-- Definiciones vigentes copiadas (todas SIN cambio salvo lo indicado):
--  * marketplace_home_v2(text,uuid,numeric,numeric,uuid): sale de
--    086_express_delivery_v2_customer_functions.sql + 20261220165546_market_portada_local.sql
--    (m.cover_image_url). Cambio nuevo: solo banners y secciones con
--    merchant_category_key null; el banner devuelve image_url.
--  * marketplace_category_feed_v2(text,text,uuid,text,boolean,boolean,integer): sale de 086 +
--    20261220020000_market_local_cerrado.sql (m.open_override) +
--    20261220165546_market_portada_local.sql (m.cover_image_url). Cambio nuevo: m.tag_keys.
--  * admin_marketplace_list_home_sections(): sale de 20261210060000_admin_home_sections_editor.sql.
--    Cambio nuevo: devuelve merchant_category_key.
--  * admin_marketplace_upsert_banner_v2: lógica de admin_marketplace_upsert_banner
--    (065_marketplace_and_driver_priority.sql) + merchant_category_key e image_url.
--  * admin_marketplace_upsert_home_section_v2: lógica de la versión de 15 parámetros de
--    087_express_delivery_v2_admin_functions.sql + merchant_category_key.
--  * admin_marketplace_state y admin_marketplace_v2_state devuelven to_jsonb(fila) / hs.*: las
--    columnas nuevas salen solas, no se redefinen. admin_marketplace_state_scoped no existe en
--    ninguna migración: no se toca.

-- 1. Columnas nuevas.
alter table public.marketplace_banners
  add column if not exists merchant_category_key text
    references public.marketplace_categories(category_key) on update cascade on delete cascade,
  add column if not exists image_url text;

alter table public.marketplace_home_sections
  add column if not exists merchant_category_key text
    references public.marketplace_categories(category_key) on update cascade on delete cascade;

alter table public.marketplace_merchants
  add column if not exists tag_keys text[] not null default '{}'::text[];

create index if not exists marketplace_banners_service_idx
  on public.marketplace_banners(merchant_category_key);
create index if not exists marketplace_home_sections_service_idx
  on public.marketplace_home_sections(merchant_category_key);

-- El índice único de secciones ahora distingue el servicio.
drop index if exists public.marketplace_home_sections_scope_key_idx;
create unique index marketplace_home_sections_scope_key_idx
  on public.marketplace_home_sections(
    coalesce(zone_id,'00000000-0000-0000-0000-000000000000'::uuid),
    coalesce(country_code,''),
    coalesce(merchant_category_key,''),
    section_key
  );

-- 2. Categorías dentro de un servicio (Pizza, Sushi, Lácteos, ...).
create table if not exists public.marketplace_service_categories (
  id uuid primary key default gen_random_uuid(),
  merchant_category_key text not null
    references public.marketplace_categories(category_key) on update cascade on delete cascade,
  zone_id uuid references public.service_zones(id) on delete cascade,
  tag_key text not null,
  name text not null,
  image_url text,
  sort_order integer not null default 100,
  active boolean not null default true,
  preview_visible boolean not null default true,
  production_visible boolean not null default false,
  updated_at timestamptz not null default now()
);

create unique index if not exists marketplace_service_categories_scope_idx
  on public.marketplace_service_categories(
    merchant_category_key,
    coalesce(zone_id,'00000000-0000-0000-0000-000000000000'::uuid),
    tag_key
  );

-- Sin políticas: se lee y escribe solo por RPC security definer.
alter table public.marketplace_service_categories enable row level security;
revoke all on table public.marketplace_service_categories from public, anon, authenticated;
grant all on table public.marketplace_service_categories to service_role;

-- 3. Inicio general: solo banners y secciones sin servicio.
create or replace function public.marketplace_home_v2(
  p_channel text default 'production',
  p_zone_id uuid default null,
  p_lat numeric default null,
  p_lng numeric default null,
  p_address_id uuid default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path='public'
as $$
declare
  v_uid uuid:=auth.uid();
  v_preview boolean:=lower(coalesce(p_channel,'production'))='preview';
  v_zone_id uuid:=p_zone_id;
  v_country text;
  v_zone jsonb;
  v_settings jsonb;
  v_enabled boolean:=false;
  v_categories jsonb:='[]'::jsonb;
  v_banners jsonb:='[]'::jsonb;
  v_merchants jsonb:='[]'::jsonb;
  v_products jsonb:='[]'::jsonb;
  v_sections jsonb:='[]'::jsonb;
  v_addresses jsonb:='[]'::jsonb;
  v_selected_address jsonb;
  v_unread integer:=0;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;

  if p_address_id is not null then
    select a.zone_id into v_zone_id
    from public.saved_addresses a
    where a.id=p_address_id and a.user_id=v_uid;
  end if;

  if v_zone_id is null and p_lat is not null and p_lng is not null then
    v_zone_id:=public.service_zone_id_for_point(p_lat,p_lng);
  end if;

  if v_zone_id is null then
    select u.last_zone_id into v_zone_id
    from public.users u where u.id=v_uid;
  end if;

  select z.country_code,
         jsonb_build_object(
           'id',z.id,'zone_key',z.zone_key,'name',z.name,'city',z.city,
           'country',z.country,'country_code',z.country_code,
           'currency_code',z.currency_code,'payment_provider',z.payment_provider
         )
  into v_country,v_zone
  from public.service_zones z
  join public.marketplace_zone_settings mz on mz.zone_id=z.id
  where z.id=v_zone_id
    and z.active=true
    and case when v_preview then mz.preview_enabled else mz.production_enabled end;

  if v_zone is null then
    return jsonb_build_object(
      'enabled',false,
      'channel',case when v_preview then 'preview' else 'production' end,
      'reason','zone_unavailable',
      'zone',null,
      'settings','{}'::jsonb,
      'categories','[]'::jsonb,
      'banners','[]'::jsonb,
      'merchants','[]'::jsonb,
      'featured_products','[]'::jsonb,
      'home_sections','[]'::jsonb,
      'addresses','[]'::jsonb,
      'unread_notifications',0
    );
  end if;

  select case when v_preview then s.preview_enabled else s.production_enabled end,
         jsonb_build_object(
           'module_name',s.module_name,
           'search_placeholder',s.search_placeholder,
           'hero_title',s.hero_title,
           'hero_subtitle',s.hero_subtitle,
           'preview_enabled',s.preview_enabled,
           'production_enabled',s.production_enabled
         )
  into v_enabled,v_settings
  from public.marketplace_settings s
  where s.id=true;

  if not coalesce(v_enabled,false) then
    return jsonb_build_object(
      'enabled',false,
      'channel',case when v_preview then 'preview' else 'production' end,
      'reason','module_disabled',
      'zone',v_zone,
      'settings',coalesce(v_settings,'{}'::jsonb),
      'categories','[]'::jsonb,
      'banners','[]'::jsonb,
      'merchants','[]'::jsonb,
      'featured_products','[]'::jsonb,
      'home_sections','[]'::jsonb,
      'addresses','[]'::jsonb,
      'unread_notifications',0
    );
  end if;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.sort_order,x.name),'[]'::jsonb)
  into v_categories
  from (
    select c.id,c.category_key,c.name,c.icon_key,c.sort_order
    from public.marketplace_categories c
    where c.active=true
      and case when v_preview then c.preview_visible else c.production_visible end
  ) x;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.sort_order),'[]'::jsonb)
  into v_banners
  from (
    select b.id,b.title,b.subtitle,b.cta_label,b.style_key,b.image_url,b.sort_order
    from public.marketplace_banners b
    where b.active=true
      and b.merchant_category_key is null
      and (b.zone_id is null or b.zone_id=v_zone_id)
      and (b.country_code is null or b.country_code=v_country)
      and case when v_preview then b.preview_visible else b.production_visible end
  ) x;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.sort_order,x.name),'[]'::jsonb)
  into v_merchants
  from (
    select
      m.id,m.category_key,m.name,m.description,m.image_url,m.cover_image_url,m.rating,
      m.eta_min_minutes,m.eta_max_minutes,m.delivery_fee,m.sort_order,
      m.address,m.minimum_order,m.is_sponsored,m.tags,m.business_hours,m.open_override,
      z.currency_code,z.country_code,z.zone_key,c.name as category_name,
      coalesce(pb.enabled,false) as plus_enabled,
      coalesce(pb.discount_percent,0) as plus_discount_percent,
      coalesce(pb.free_delivery,false) as plus_free_delivery,
      coalesce(pb.exclusive_promo,false) as plus_exclusive_promo,
      exists(
        select 1
        from public.marketplace_products p
        where p.merchant_id=m.id and p.active=true
          and p.promo_price is not null
          and (p.promo_start_at is null or p.promo_start_at<=now())
          and (p.promo_end_at is null or p.promo_end_at>now())
      ) as has_deals,
      coalesce((
        select string_agg(
          lower(concat_ws(' ',p.name,coalesce(p.description,''),array_to_string(p.tags,' '))),
          ' '
        )
        from public.marketplace_products p
        where p.merchant_id=m.id and p.active=true
      ),'') as search_terms
    from public.marketplace_merchants m
    join public.service_zones z on z.id=m.zone_id
    left join public.marketplace_categories c on c.category_key=m.category_key
    left join public.marketplace_plus_merchant_benefits pb on pb.merchant_id=m.id
    where m.active=true
      and m.zone_id=v_zone_id
      and case when v_preview then m.preview_visible else m.production_visible end
  ) x;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.is_sponsored desc,x.is_featured desc,x.sold_count desc,x.sort_order),'[]'::jsonb)
  into v_products
  from (
    select
      p.id,p.merchant_id,p.menu_section_id,p.name,p.description,p.price,p.compare_at_price,
      public.marketplace_product_effective_price(p.id) as effective_price,
      p.promo_price,p.promo_start_at,p.promo_end_at,p.promo_label,
      p.currency_code,p.image_url,p.sort_order,p.is_sponsored,p.is_featured,
      p.rating,p.review_count,p.sold_count,p.tags,
      m.name as merchant_name,m.category_key,z.zone_key,z.country_code,
      case
        when p.promo_price is not null
         and (p.promo_start_at is null or p.promo_start_at<=now())
         and (p.promo_end_at is null or p.promo_end_at>now())
         and p.price>0
        then round((p.price-p.promo_price)*100/p.price)
        else 0
      end as discount_percent
    from public.marketplace_products p
    join public.marketplace_merchants m on m.id=p.merchant_id
    join public.service_zones z on z.id=m.zone_id
    where p.active=true
      and m.active=true
      and m.zone_id=v_zone_id
      and case when v_preview then m.preview_visible else m.production_visible end
    order by p.is_sponsored desc,p.is_featured desc,p.sold_count desc,p.sort_order
    limit 80
  ) x;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.sort_order),'[]'::jsonb)
  into v_sections
  from (
    select distinct on (hs.section_key)
      hs.id,hs.section_key,hs.title,hs.subtitle,hs.section_type,hs.source_rule,
      hs.config,hs.sort_order
    from public.marketplace_home_sections hs
    where hs.active=true
      and hs.merchant_category_key is null
      and (hs.starts_at is null or hs.starts_at<=now())
      and (hs.ends_at is null or hs.ends_at>now())
      and (
        hs.zone_id=v_zone_id
        or (hs.zone_id is null and hs.country_code=v_country)
        or (hs.zone_id is null and hs.country_code is null)
      )
      and case when v_preview then hs.preview_visible else hs.production_visible end
    order by hs.section_key,
      case
        when hs.zone_id=v_zone_id then 1
        when hs.zone_id is null and hs.country_code=v_country then 2
        else 3
      end,
      hs.sort_order
  ) x;

  select public.marketplace_saved_addresses_v2(v_zone_id) into v_addresses;

  if p_address_id is not null then
    select to_jsonb(a) into v_selected_address
    from public.saved_addresses a
    where a.id=p_address_id and a.user_id=v_uid;
  else
    select to_jsonb(a) into v_selected_address
    from public.saved_addresses a
    where a.user_id=v_uid
      and (a.country_code=v_country or a.country_code is null)
    order by a.is_default desc,a.updated_at desc
    limit 1;
  end if;

  select count(*)::int into v_unread
  from public.notifications n
  where n.user_id=v_uid
    and n.is_read=false
    and (
      n.type in ('marketplace_order','marketplace_promo','marketplace_plus','admin_announcement')
      or n.metadata ? 'marketplace_order_id'
    );

  return jsonb_build_object(
    'enabled',true,
    'channel',case when v_preview then 'preview' else 'production' end,
    'zone',v_zone,
    'settings',coalesce(v_settings,'{}'::jsonb),
    'categories',v_categories,
    'banners',v_banners,
    'merchants',v_merchants,
    'featured_products',v_products,
    'home_sections',v_sections,
    'addresses',v_addresses,
    'selected_address',v_selected_address,
    'unread_notifications',v_unread
  );
end;
$$;

-- 4. Lista por servicio: cada local incluye sus etiquetas (tag_keys).
create or replace function public.marketplace_category_feed_v2(
  p_category_key text,
  p_channel text default 'production',
  p_zone_id uuid default null,
  p_sort text default 'recommended',
  p_only_deals boolean default false,
  p_only_plus boolean default false,
  p_max_eta integer default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path='public'
as $$
declare
  v_uid uuid:=auth.uid();
  v_preview boolean:=lower(coalesce(p_channel,'production'))='preview';
  v_zone_id uuid:=p_zone_id;
  v_merchants jsonb;
  v_products jsonb;
  v_tags jsonb;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;

  if v_zone_id is null then
    select u.last_zone_id into v_zone_id from public.users u where u.id=v_uid;
  end if;

  select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into v_merchants
  from (
    select
      m.id,m.name,m.description,m.image_url,m.cover_image_url,m.rating,m.eta_min_minutes,m.eta_max_minutes,
      m.delivery_fee,m.minimum_order,m.is_sponsored,m.tags,m.open_override,m.tag_keys,z.currency_code,z.country_code,
      coalesce(pb.enabled,false) as plus_enabled,
      coalesce(pb.free_delivery,false) as plus_free_delivery,
      exists(
        select 1 from public.marketplace_products p
        where p.merchant_id=m.id and p.active=true
          and p.promo_price is not null
          and (p.promo_start_at is null or p.promo_start_at<=now())
          and (p.promo_end_at is null or p.promo_end_at>now())
      ) as has_deals
    from public.marketplace_merchants m
    join public.service_zones z on z.id=m.zone_id
    left join public.marketplace_plus_merchant_benefits pb on pb.merchant_id=m.id
    where m.active=true
      and m.zone_id=v_zone_id
      and m.category_key=p_category_key
      and case when v_preview then m.preview_visible else m.production_visible end
      and (not coalesce(p_only_deals,false) or exists(
        select 1 from public.marketplace_products p
        where p.merchant_id=m.id and p.active=true
          and p.promo_price is not null
          and (p.promo_start_at is null or p.promo_start_at<=now())
          and (p.promo_end_at is null or p.promo_end_at>now())
      ))
      and (not coalesce(p_only_plus,false) or coalesce(pb.enabled,false))
      and (p_max_eta is null or m.eta_max_minutes<=p_max_eta)
    order by
      case when p_sort='rating' then m.rating end desc nulls last,
      case when p_sort='eta' then m.eta_max_minutes end asc nulls last,
      case when p_sort='delivery_fee' then m.delivery_fee end asc nulls last,
      m.is_sponsored desc,m.sort_order,m.name
  ) x;

  select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) into v_products
  from (
    select
      p.id,p.merchant_id,p.name,p.description,p.price,p.compare_at_price,
      public.marketplace_product_effective_price(p.id) effective_price,
      p.promo_label,p.image_url,p.is_sponsored,p.rating,p.review_count,p.sold_count,p.tags,
      m.name merchant_name,z.currency_code,
      case when p.price>0 and public.marketplace_product_effective_price(p.id)<p.price
        then round((p.price-public.marketplace_product_effective_price(p.id))*100/p.price)
        else 0 end discount_percent
    from public.marketplace_products p
    join public.marketplace_merchants m on m.id=p.merchant_id
    join public.service_zones z on z.id=m.zone_id
    where p.active=true and m.active=true
      and m.zone_id=v_zone_id and m.category_key=p_category_key
      and case when v_preview then m.preview_visible else m.production_visible end
    order by p.is_sponsored desc,p.sold_count desc,p.rating desc,p.sort_order
    limit 80
  ) x;

  select coalesce(jsonb_agg(t.tag order by t.tag),'[]'::jsonb) into v_tags
  from (
    select distinct unnest(p.tags) tag
    from public.marketplace_products p
    join public.marketplace_merchants m on m.id=p.merchant_id
    where p.active=true and m.active=true
      and m.zone_id=v_zone_id and m.category_key=p_category_key
  ) t
  where nullif(trim(t.tag),'') is not null;

  return jsonb_build_object(
    'category_key',p_category_key,
    'zone_id',v_zone_id,
    'merchants',v_merchants,
    'products',v_products,
    'tags',v_tags
  );
end;
$$;

-- 5. Inicio propio de un servicio. Devuelve jsonb:
--   enabled, channel, category_key, zone_id,
--   banners[]            {id,title,subtitle,cta_label,style_key,image_url,sort_order}
--   categories[]         {id,tag_key,name,image_url,sort_order}
--   sections[]           {id,section_key,title,subtitle,section_type,source_rule,config,sort_order}
--   merchants[]          locales de ese category_key (como en home_v2, con tag_keys)
--   featured_products[]  productos de esos locales (como en home_v2)
-- Las secciones se arman en la app con merchants y featured_products, igual que el inicio general.
create or replace function public.marketplace_service_home_v1(
  p_category_key text,
  p_channel text default 'production',
  p_zone_id uuid default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path='public'
as $$
declare
  v_uid uuid:=auth.uid();
  v_preview boolean:=lower(coalesce(p_channel,'production'))='preview';
  v_zone_id uuid:=p_zone_id;
  v_key text:=lower(trim(coalesce(p_category_key,'')));
  v_country text;
  v_enabled boolean:=false;
  v_banners jsonb:='[]'::jsonb;
  v_categories jsonb:='[]'::jsonb;
  v_sections jsonb:='[]'::jsonb;
  v_merchants jsonb:='[]'::jsonb;
  v_products jsonb:='[]'::jsonb;
  v_empty jsonb;
begin
  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;

  if v_zone_id is null then
    select u.last_zone_id into v_zone_id from public.users u where u.id=v_uid;
  end if;

  v_empty:=jsonb_build_object(
    'enabled',false,
    'channel',case when v_preview then 'preview' else 'production' end,
    'category_key',v_key,
    'zone_id',v_zone_id,
    'banners','[]'::jsonb,
    'categories','[]'::jsonb,
    'sections','[]'::jsonb,
    'merchants','[]'::jsonb,
    'featured_products','[]'::jsonb
  );

  if v_key='' or v_zone_id is null then return v_empty; end if;

  if not exists(
    select 1 from public.marketplace_categories c
    where c.category_key=v_key and c.active=true
      and case when v_preview then c.preview_visible else c.production_visible end
  ) then return v_empty; end if;

  select z.country_code into v_country
  from public.service_zones z
  join public.marketplace_zone_settings mz on mz.zone_id=z.id
  where z.id=v_zone_id
    and z.active=true
    and case when v_preview then mz.preview_enabled else mz.production_enabled end;
  if v_country is null then return v_empty; end if;

  select case when v_preview then s.preview_enabled else s.production_enabled end
  into v_enabled
  from public.marketplace_settings s
  where s.id=true;
  if not coalesce(v_enabled,false) then return v_empty; end if;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.sort_order),'[]'::jsonb)
  into v_banners
  from (
    select b.id,b.title,b.subtitle,b.cta_label,b.style_key,b.image_url,b.sort_order
    from public.marketplace_banners b
    where b.active=true
      and b.merchant_category_key=v_key
      and (b.zone_id is null or b.zone_id=v_zone_id)
      and (b.country_code is null or b.country_code=v_country)
      and case when v_preview then b.preview_visible else b.production_visible end
  ) x;

  -- Si una etiqueta existe para la zona y también global, gana la de la zona.
  select coalesce(jsonb_agg(to_jsonb(x) order by x.sort_order,x.name),'[]'::jsonb)
  into v_categories
  from (
    select distinct on (c.tag_key)
      c.id,c.tag_key,c.name,c.image_url,c.sort_order
    from public.marketplace_service_categories c
    where c.active=true
      and c.merchant_category_key=v_key
      and (c.zone_id is null or c.zone_id=v_zone_id)
      and case when v_preview then c.preview_visible else c.production_visible end
    order by c.tag_key,(c.zone_id is null),c.sort_order
  ) x;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.sort_order),'[]'::jsonb)
  into v_sections
  from (
    select distinct on (hs.section_key)
      hs.id,hs.section_key,hs.title,hs.subtitle,hs.section_type,hs.source_rule,
      hs.config,hs.sort_order
    from public.marketplace_home_sections hs
    where hs.active=true
      and hs.merchant_category_key=v_key
      and (hs.starts_at is null or hs.starts_at<=now())
      and (hs.ends_at is null or hs.ends_at>now())
      and (
        hs.zone_id=v_zone_id
        or (hs.zone_id is null and hs.country_code=v_country)
        or (hs.zone_id is null and hs.country_code is null)
      )
      and case when v_preview then hs.preview_visible else hs.production_visible end
    order by hs.section_key,
      case
        when hs.zone_id=v_zone_id then 1
        when hs.zone_id is null and hs.country_code=v_country then 2
        else 3
      end,
      hs.sort_order
  ) x;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.sort_order,x.name),'[]'::jsonb)
  into v_merchants
  from (
    select
      m.id,m.category_key,m.name,m.description,m.image_url,m.cover_image_url,m.rating,
      m.eta_min_minutes,m.eta_max_minutes,m.delivery_fee,m.sort_order,
      m.address,m.minimum_order,m.is_sponsored,m.tags,m.tag_keys,m.business_hours,
      m.open_override,
      z.currency_code,z.country_code,z.zone_key,c.name as category_name,
      coalesce(pb.enabled,false) as plus_enabled,
      coalesce(pb.discount_percent,0) as plus_discount_percent,
      coalesce(pb.free_delivery,false) as plus_free_delivery,
      coalesce(pb.exclusive_promo,false) as plus_exclusive_promo,
      exists(
        select 1
        from public.marketplace_products p
        where p.merchant_id=m.id and p.active=true
          and p.promo_price is not null
          and (p.promo_start_at is null or p.promo_start_at<=now())
          and (p.promo_end_at is null or p.promo_end_at>now())
      ) as has_deals,
      coalesce((
        select string_agg(
          lower(concat_ws(' ',p.name,coalesce(p.description,''),array_to_string(p.tags,' '))),
          ' '
        )
        from public.marketplace_products p
        where p.merchant_id=m.id and p.active=true
      ),'') as search_terms
    from public.marketplace_merchants m
    join public.service_zones z on z.id=m.zone_id
    left join public.marketplace_categories c on c.category_key=m.category_key
    left join public.marketplace_plus_merchant_benefits pb on pb.merchant_id=m.id
    where m.active=true
      and m.zone_id=v_zone_id
      and m.category_key=v_key
      and case when v_preview then m.preview_visible else m.production_visible end
  ) x;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.is_sponsored desc,x.is_featured desc,x.sold_count desc,x.sort_order),'[]'::jsonb)
  into v_products
  from (
    select
      p.id,p.merchant_id,p.menu_section_id,p.name,p.description,p.price,p.compare_at_price,
      public.marketplace_product_effective_price(p.id) as effective_price,
      p.promo_price,p.promo_start_at,p.promo_end_at,p.promo_label,
      p.currency_code,p.image_url,p.sort_order,p.is_sponsored,p.is_featured,
      p.rating,p.review_count,p.sold_count,p.tags,
      m.name as merchant_name,m.category_key,z.zone_key,z.country_code,
      case
        when p.promo_price is not null
         and (p.promo_start_at is null or p.promo_start_at<=now())
         and (p.promo_end_at is null or p.promo_end_at>now())
         and p.price>0
        then round((p.price-p.promo_price)*100/p.price)
        else 0
      end as discount_percent
    from public.marketplace_products p
    join public.marketplace_merchants m on m.id=p.merchant_id
    join public.service_zones z on z.id=m.zone_id
    where p.active=true
      and m.active=true
      and m.zone_id=v_zone_id
      and m.category_key=v_key
      and case when v_preview then m.preview_visible else m.production_visible end
    order by p.is_sponsored desc,p.is_featured desc,p.sold_count desc,p.sort_order
    limit 80
  ) x;

  return jsonb_build_object(
    'enabled',true,
    'channel',case when v_preview then 'preview' else 'production' end,
    'category_key',v_key,
    'zone_id',v_zone_id,
    'banners',v_banners,
    'categories',v_categories,
    'sections',v_sections,
    'merchants',v_merchants,
    'featured_products',v_products
  );
end;
$$;

-- 6. Administración.
create or replace function public.admin_marketplace_list_home_sections()
returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  return coalesce((
    select jsonb_agg(to_jsonb(s) order by s.sort_order, s.created_at)
    from (
      select h.id,h.zone_id,h.country_code,h.section_key,h.title,h.subtitle,
             h.section_type,h.source_rule,h.sort_order,h.active,
             h.preview_visible,h.production_visible,h.merchant_category_key,
             z.name as zone_name,h.created_at
      from public.marketplace_home_sections h
      left join public.service_zones z on z.id=h.zone_id
    ) s
  ), '[]'::jsonb);
end;
$function$;

create or replace function public.admin_marketplace_upsert_banner_v2(
  p_id uuid,
  p_title text,
  p_subtitle text,
  p_cta_label text,
  p_style_key text,
  p_active boolean,
  p_preview_visible boolean,
  p_production_visible boolean,
  p_sort_order integer,
  p_merchant_category_key text,
  p_image_url text
)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_id uuid;
  v_key text:=nullif(lower(trim(coalesce(p_merchant_category_key,''))),'');
  v_image text:=nullif(trim(coalesce(p_image_url,'')),'');
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  if v_key is not null and not exists(
    select 1 from public.marketplace_categories where category_key=v_key
  ) then
    raise exception 'Servicio no válido';
  end if;

  if p_id is null then
    insert into public.marketplace_banners(
      title,subtitle,cta_label,style_key,active,preview_visible,production_visible,sort_order,
      merchant_category_key,image_url,updated_at
    ) values(
      trim(p_title),p_subtitle,p_cta_label,coalesce(nullif(trim(p_style_key),''),'blue'),
      coalesce(p_active,true),coalesce(p_preview_visible,true),
      coalesce(p_production_visible,false),coalesce(p_sort_order,100),
      v_key,v_image,now()
    ) returning id into v_id;
  else
    update public.marketplace_banners
    set title=trim(p_title),
        subtitle=p_subtitle,
        cta_label=p_cta_label,
        style_key=coalesce(nullif(trim(p_style_key),''),'blue'),
        active=coalesce(p_active,true),
        preview_visible=coalesce(p_preview_visible,true),
        production_visible=coalesce(p_production_visible,false),
        sort_order=coalesce(p_sort_order,100),
        merchant_category_key=v_key,
        image_url=v_image,
        updated_at=now()
    where id=p_id
    returning id into v_id;
  end if;

  return v_id;
end;
$function$;

create or replace function public.admin_marketplace_upsert_home_section_v2(
  p_id uuid,
  p_zone_id uuid,
  p_country_code text,
  p_section_key text,
  p_title text,
  p_subtitle text,
  p_section_type text,
  p_source_rule text,
  p_config jsonb,
  p_sort_order integer,
  p_active boolean,
  p_preview_visible boolean,
  p_production_visible boolean,
  p_starts_at timestamptz default null,
  p_ends_at timestamptz default null,
  p_merchant_category_key text default null
)
returns jsonb
language plpgsql
security definer
set search_path='public'
as $$
declare
  v_row public.marketplace_home_sections%rowtype;
  v_country text;
  v_key text:=nullif(lower(trim(coalesce(p_merchant_category_key,''))),'');
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  if p_section_type not in ('merchants','products','promotions') then raise exception 'Tipo no válido'; end if;
  if p_source_rule not in ('popular','trusted','preferences','deals','lowest_price','sponsored','manual') then
    raise exception 'Regla no válida';
  end if;
  if v_key is not null and not exists(
    select 1 from public.marketplace_categories where category_key=v_key
  ) then
    raise exception 'Servicio no válido';
  end if;

  if p_zone_id is not null then
    select z.country_code into v_country
    from public.service_zones z
    where z.id=p_zone_id and z.active=true;
    if v_country is null then raise exception 'Zona no válida'; end if;
    if nullif(upper(trim(coalesce(p_country_code,''))),'') is not null
       and upper(trim(p_country_code))<>v_country then
      raise exception 'El país no coincide con la zona';
    end if;
  else
    v_country:=nullif(upper(trim(coalesce(p_country_code,''))),'');
    if v_country is null then
      raise exception 'Selecciona un país cuando no uses una zona específica';
    end if;
    if not exists(
      select 1 from public.service_zones z
      where z.active=true and z.country_code=v_country
    ) then
      raise exception 'País no válido';
    end if;
  end if;

  if p_id is null then
    insert into public.marketplace_home_sections(
      zone_id,country_code,section_key,title,subtitle,section_type,source_rule,config,
      sort_order,active,preview_visible,production_visible,starts_at,ends_at,
      merchant_category_key
    )
    values(
      p_zone_id,v_country,trim(p_section_key),
      trim(p_title),nullif(trim(coalesce(p_subtitle,'')),''),
      p_section_type,p_source_rule,coalesce(p_config,'{}'::jsonb),
      coalesce(p_sort_order,100),coalesce(p_active,true),
      coalesce(p_preview_visible,true),coalesce(p_production_visible,false),
      p_starts_at,p_ends_at,v_key
    )
    returning * into v_row;
  else
    update public.marketplace_home_sections
    set zone_id=p_zone_id,
        country_code=nullif(upper(trim(coalesce(p_country_code,''))),''),
        section_key=trim(p_section_key),title=trim(p_title),
        subtitle=nullif(trim(coalesce(p_subtitle,'')),''),
        section_type=p_section_type,source_rule=p_source_rule,
        config=coalesce(p_config,'{}'::jsonb),sort_order=coalesce(p_sort_order,100),
        active=coalesce(p_active,true),preview_visible=coalesce(p_preview_visible,true),
        production_visible=coalesce(p_production_visible,false),
        starts_at=p_starts_at,ends_at=p_ends_at,merchant_category_key=v_key,
        updated_at=now()
    where id=p_id
    returning * into v_row;
  end if;
  if v_row.id is null then raise exception 'Sección no encontrada'; end if;
  return to_jsonb(v_row);
end;
$$;

create or replace function public.admin_marketplace_list_service_categories(
  p_merchant_category_key text default null,
  p_zone_id uuid default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $function$
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  return coalesce((
    select jsonb_agg(to_jsonb(s) order by s.merchant_category_key,s.sort_order,s.name)
    from (
      select c.id,c.merchant_category_key,c.zone_id,c.tag_key,c.name,c.image_url,
             c.sort_order,c.active,c.preview_visible,c.production_visible,
             c.updated_at,z.name as zone_name
      from public.marketplace_service_categories c
      left join public.service_zones z on z.id=c.zone_id
      where (nullif(trim(coalesce(p_merchant_category_key,'')),'') is null
             or c.merchant_category_key=lower(trim(p_merchant_category_key)))
        and (p_zone_id is null or c.zone_id=p_zone_id or c.zone_id is null)
    ) s
  ),'[]'::jsonb);
end;
$function$;

create or replace function public.admin_marketplace_upsert_service_category(
  p_id uuid,
  p_merchant_category_key text,
  p_zone_id uuid,
  p_tag_key text,
  p_name text,
  p_image_url text,
  p_sort_order integer,
  p_active boolean,
  p_preview_visible boolean,
  p_production_visible boolean
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_row public.marketplace_service_categories%rowtype;
  v_key text:=lower(trim(coalesce(p_merchant_category_key,'')));
  v_tag text:=lower(trim(coalesce(p_tag_key,'')));
  v_image text:=nullif(trim(coalesce(p_image_url,'')),'');
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  if not exists(select 1 from public.marketplace_categories where category_key=v_key) then
    raise exception 'Servicio no válido';
  end if;
  if v_tag='' then raise exception 'Falta la etiqueta'; end if;
  if nullif(trim(coalesce(p_name,'')),'') is null then raise exception 'Falta el nombre'; end if;
  if p_zone_id is not null and not exists(
    select 1 from public.service_zones z where z.id=p_zone_id and z.active=true
  ) then
    raise exception 'Zona no válida';
  end if;

  if p_id is null then
    insert into public.marketplace_service_categories(
      merchant_category_key,zone_id,tag_key,name,image_url,sort_order,active,
      preview_visible,production_visible,updated_at
    ) values(
      v_key,p_zone_id,v_tag,trim(p_name),v_image,coalesce(p_sort_order,100),
      coalesce(p_active,true),coalesce(p_preview_visible,true),
      coalesce(p_production_visible,false),now()
    ) returning * into v_row;
  else
    update public.marketplace_service_categories
    set merchant_category_key=v_key,zone_id=p_zone_id,tag_key=v_tag,name=trim(p_name),
        image_url=v_image,sort_order=coalesce(p_sort_order,100),
        active=coalesce(p_active,true),preview_visible=coalesce(p_preview_visible,true),
        production_visible=coalesce(p_production_visible,false),updated_at=now()
    where id=p_id
    returning * into v_row;
  end if;
  if v_row.id is null then raise exception 'Categoría no encontrada'; end if;
  return to_jsonb(v_row);
end;
$function$;

create or replace function public.admin_marketplace_delete_service_category(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $function$
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  delete from public.marketplace_service_categories where id=p_id;
end;
$function$;

create or replace function public.admin_marketplace_set_merchant_tags(
  p_merchant_id uuid,
  p_tag_keys text[]
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_tags text[];
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  select coalesce(array_agg(t order by t),'{}'::text[]) into v_tags
  from (
    select distinct lower(trim(x)) as t
    from unnest(coalesce(p_tag_keys,'{}'::text[])) x
    where nullif(trim(x),'') is not null
  ) s;

  update public.marketplace_merchants
  set tag_keys=v_tags,updated_at=now()
  where id=p_merchant_id;
  if not found then raise exception 'Comercio no encontrado'; end if;
  return jsonb_build_object('merchant_id',p_merchant_id,'tag_keys',to_jsonb(v_tags));
end;
$function$;

-- 7. Permisos (los mismos de las originales).
revoke all on function public.marketplace_home_v2(text,uuid,numeric,numeric,uuid) from public, anon;
revoke all on function public.marketplace_category_feed_v2(text,text,uuid,text,boolean,boolean,integer) from public, anon;
revoke all on function public.marketplace_service_home_v1(text,text,uuid) from public, anon;
revoke all on function public.admin_marketplace_list_home_sections() from public, anon;
revoke all on function public.admin_marketplace_upsert_banner_v2(uuid,text,text,text,text,boolean,boolean,boolean,integer,text,text) from public, anon;
revoke all on function public.admin_marketplace_upsert_home_section_v2(uuid,uuid,text,text,text,text,text,text,jsonb,integer,boolean,boolean,boolean,timestamptz,timestamptz,text) from public, anon;
revoke all on function public.admin_marketplace_list_service_categories(text,uuid) from public, anon;
revoke all on function public.admin_marketplace_upsert_service_category(uuid,text,uuid,text,text,text,integer,boolean,boolean,boolean) from public, anon;
revoke all on function public.admin_marketplace_delete_service_category(uuid) from public, anon;
revoke all on function public.admin_marketplace_set_merchant_tags(uuid,text[]) from public, anon;

grant execute on function public.marketplace_home_v2(text,uuid,numeric,numeric,uuid) to authenticated;
grant execute on function public.marketplace_category_feed_v2(text,text,uuid,text,boolean,boolean,integer) to authenticated;
grant execute on function public.marketplace_service_home_v1(text,text,uuid) to authenticated;
grant execute on function public.admin_marketplace_list_home_sections() to authenticated;
grant execute on function public.admin_marketplace_upsert_banner_v2(uuid,text,text,text,text,boolean,boolean,boolean,integer,text,text) to authenticated;
grant execute on function public.admin_marketplace_upsert_home_section_v2(uuid,uuid,text,text,text,text,text,text,jsonb,integer,boolean,boolean,boolean,timestamptz,timestamptz,text) to authenticated;
grant execute on function public.admin_marketplace_list_service_categories(text,uuid) to authenticated;
grant execute on function public.admin_marketplace_upsert_service_category(uuid,text,uuid,text,text,text,integer,boolean,boolean,boolean) to authenticated;
grant execute on function public.admin_marketplace_delete_service_category(uuid) to authenticated;
grant execute on function public.admin_marketplace_set_merchant_tags(uuid,text[]) to authenticated;

-- 8. Datos de ejemplo SOLO para Prueba (production_visible = false). Sin fotos: la app
-- muestra un círculo con la inicial. Se pueden cambiar o borrar desde el panel.
insert into public.marketplace_service_categories(
  merchant_category_key,tag_key,name,sort_order,active,preview_visible,production_visible
)
select v.k,v.t,v.n,v.o,true,true,false
from (values
  ('restaurants','pizza','Pizza',10),
  ('restaurants','hamburguesas','Hamburguesas',20),
  ('restaurants','sushi','Sushi',30),
  ('restaurants','comida-casera','Comida casera',40),
  ('markets','abarrotes','Abarrotes',10),
  ('markets','lacteos','Lácteos',20),
  ('markets','frutas-verduras','Frutas y verduras',30),
  ('markets','bebidas','Bebidas',40)
) as v(k,t,n,o)
where exists(select 1 from public.marketplace_categories c where c.category_key=v.k)
on conflict do nothing;

insert into public.marketplace_banners(
  id,title,subtitle,cta_label,style_key,active,preview_visible,production_visible,
  sort_order,merchant_category_key
)
select v.id::uuid,v.t,v.s,null,'blue',true,true,false,10,v.k
from (values
  ('7b1f0a10-0000-4000-8000-00000000d001','restaurants','Pide lo que se te antoja','Los mejores restaurantes de tu zona'),
  ('7b1f0a10-0000-4000-8000-00000000d002','markets','Ofertas de la semana','Abarrotes, lácteos y más a buen precio')
) as v(id,k,t,s)
where exists(select 1 from public.marketplace_categories c where c.category_key=v.k)
on conflict (id) do nothing;

-- Supermercado demo (solo si sigue siendo de Prueba).
update public.marketplace_merchants
set tag_keys=array['abarrotes','lacteos','bebidas'],updated_at=now()
where id='94fcf69d-39d2-4494-b162-285dcd88e9b9'
  and production_visible=false;
