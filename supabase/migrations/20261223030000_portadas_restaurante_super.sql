-- Portadas nuevas de Restaurante y Súper (diseño aprobado por el propietario, 2026-12-22).
--
-- 1) Los anuncios (marketplace_banners) pueden ser de un local y tener fechas. Sin local es un
--    aviso de Express, como hasta ahora.
-- 2) marketplace_service_cover_v1 agrega a marketplace_service_home_v1 lo que pide la portada:
--    anuncios con su local, productos con su sección, si tienen opciones (para el botón «+») y
--    cuántos se entregaron de verdad hace poco. La función anterior queda igual: la siguen usando
--    las apps instaladas.
-- 3) admin_marketplace_upsert_banner_v3 guarda el local y las fechas desde el panel.

alter table public.marketplace_banners
  add column if not exists merchant_id uuid
    references public.marketplace_merchants(id) on delete cascade,
  add column if not exists starts_at timestamptz,
  add column if not exists ends_at timestamptz;

create index if not exists marketplace_banners_merchant_idx
  on public.marketplace_banners(merchant_id) where merchant_id is not null;

create or replace function public.marketplace_service_cover_v1(
  p_category_key text,
  p_channel text default 'production',
  p_zone_id uuid default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $function$
declare
  v_home jsonb;
  v_preview boolean := lower(coalesce(p_channel,'production'))='preview';
  v_channel text := case when lower(coalesce(p_channel,'production'))='preview'
                         then 'preview' else 'production' end;
  v_zone_id uuid;
  v_key text;
  v_country text;
  v_since timestamptz := now() - interval '7 days';
  v_period text := 'week';
  v_banners jsonb;
  v_products jsonb;
begin
  -- Valida la sesión, la zona y si el servicio está disponible.
  v_home := public.marketplace_service_home_v1(p_category_key, p_channel, p_zone_id);
  if coalesce((v_home->>'enabled')::boolean, false) is not true then
    return v_home;
  end if;
  v_zone_id := (v_home->>'zone_id')::uuid;
  v_key := v_home->>'category_key';
  select z.country_code into v_country from public.service_zones z where z.id=v_zone_id;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.sort_order),'[]'::jsonb)
  into v_banners
  from (
    select b.id,b.title,b.subtitle,b.cta_label,b.style_key,b.sort_order,b.merchant_id,
           m.name as merchant_name,
           coalesce(nullif(b.image_url,''),nullif(m.cover_image_url,''),nullif(m.image_url,'')) as image_url
    from public.marketplace_banners b
    left join public.marketplace_merchants m on m.id=b.merchant_id
    where b.active=true
      and b.merchant_category_key=v_key
      and (b.zone_id is null or b.zone_id=v_zone_id)
      and (b.country_code is null or b.country_code=v_country)
      and (b.starts_at is null or b.starts_at<=now())
      and (b.ends_at is null or b.ends_at>now())
      and case when v_preview then b.preview_visible else b.production_visible end
      and (b.merchant_id is null or (
        m.active=true and m.zone_id=v_zone_id and m.category_key=v_key
        and case when v_preview then m.preview_visible else m.production_visible end))
  ) x;

  -- «Lo que más se pidió esta semana». Con muy pocos pedidos se miran 90 días y la app cambia
  -- el texto. Solo cuentan pedidos entregados del mismo entorno.
  if (
    select count(distinct oi.product_id)
    from public.marketplace_orders o
    join public.marketplace_order_items oi on oi.order_id=o.id
    join public.marketplace_products p on p.id=oi.product_id and p.active=true
    join public.marketplace_merchants m on m.id=p.merchant_id and m.category_key=v_key
    where o.zone_id=v_zone_id and o.channel=v_channel
      and o.status='delivered' and o.created_at>=v_since
  ) < 3 then
    v_since := now() - interval '90 days';
    v_period := 'recent';
  end if;

  select coalesce(jsonb_agg(to_jsonb(x) order by x.sold_recent desc,x.is_featured desc,x.sort_order,x.name),'[]'::jsonb)
  into v_products
  from (
    select
      p.id,p.merchant_id,p.menu_section_id,p.name,p.description,p.price,p.compare_at_price,
      e.price as effective_price,p.promo_price,p.promo_start_at,p.promo_end_at,p.promo_label,
      p.currency_code,p.image_url,p.sort_order,p.is_sponsored,p.is_featured,
      p.rating,p.review_count,p.sold_count,p.tags,
      s.name as section_name,m.name as merchant_name,m.category_key,z.zone_key,z.country_code,
      case when p.price>0 and e.price<p.price
        then round((p.price-e.price)*100/p.price) else 0 end as discount_percent,
      exists(
        select 1 from public.marketplace_product_modifier_groups g
        join public.marketplace_product_modifiers o on o.group_id=g.id and o.active=true
        where g.product_id=p.id and g.active=true
      ) as has_options,
      coalesce(t.sold,0) as sold_recent
    from public.marketplace_products p
    join public.marketplace_merchants m on m.id=p.merchant_id
    join public.service_zones z on z.id=m.zone_id
    left join public.marketplace_menu_sections s on s.id=p.menu_section_id
    cross join lateral (
      select public.marketplace_product_effective_price(p.id) as price
    ) e
    left join (
      select oi.product_id,sum(oi.quantity) as sold
      from public.marketplace_orders o
      join public.marketplace_order_items oi on oi.order_id=o.id
      where o.zone_id=v_zone_id and o.channel=v_channel
        and o.status='delivered' and o.created_at>=v_since
      group by oi.product_id
    ) t on t.product_id=p.id
    where p.active=true
      and m.active=true
      and m.zone_id=v_zone_id
      and m.category_key=v_key
      and case when v_preview then m.preview_visible else m.production_visible end
    order by coalesce(t.sold,0) desc,(e.price<p.price) desc,p.is_featured desc,p.sort_order,p.name
    limit 300
  ) x;

  return v_home || jsonb_build_object(
    'banners',v_banners,
    'featured_products',v_products,
    'top_period',v_period
  );
end;
$function$;
revoke all on function public.marketplace_service_cover_v1(text,text,uuid) from public,anon;
grant execute on function public.marketplace_service_cover_v1(text,text,uuid) to authenticated;

create or replace function public.admin_marketplace_upsert_banner_v3(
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
  p_image_url text,
  p_merchant_id uuid default null,
  p_starts_at timestamptz default null,
  p_ends_at timestamptz default null
)
returns uuid
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_id uuid;
  v_key text := nullif(lower(trim(coalesce(p_merchant_category_key,''))),'');
  v_merchant public.marketplace_merchants%rowtype;
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  if nullif(trim(coalesce(p_title,'')),'') is null then
    raise exception 'Escribe la frase del anuncio';
  end if;
  if p_starts_at is not null and p_ends_at is not null and p_ends_at<=p_starts_at then
    raise exception 'La fecha final debe ser posterior a la inicial';
  end if;
  if p_merchant_id is not null then
    select * into v_merchant from public.marketplace_merchants where id=p_merchant_id;
    if not found then raise exception 'Local no válido'; end if;
    if v_key is distinct from v_merchant.category_key then
      raise exception 'El local no pertenece a este servicio';
    end if;
    perform public.admin_scope_zone(v_merchant.zone_id);
  end if;

  v_id := public.admin_marketplace_upsert_banner_v2(
    p_id,p_title,p_subtitle,p_cta_label,p_style_key,p_active,p_preview_visible,
    p_production_visible,p_sort_order,v_key,p_image_url);
  if v_id is null then raise exception 'Anuncio no encontrado'; end if;

  -- El anuncio de un local se ve solo en la zona de ese local.
  update public.marketplace_banners
  set merchant_id=p_merchant_id,
      starts_at=p_starts_at,
      ends_at=p_ends_at,
      zone_id=case when p_merchant_id is not null then v_merchant.zone_id
                   when merchant_id is not null then null
                   else zone_id end
  where id=v_id;
  return v_id;
end;
$function$;
revoke all on function public.admin_marketplace_upsert_banner_v3(uuid,text,text,text,text,boolean,boolean,boolean,integer,text,text,uuid,timestamptz,timestamptz) from public,anon;
grant execute on function public.admin_marketplace_upsert_banner_v3(uuid,text,text,text,text,boolean,boolean,boolean,integer,text,text,uuid,timestamptz,timestamptz) to authenticated;
