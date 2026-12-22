-- Locales, platos, fotos y anuncios de la maqueta de Restaurante y Súper, SOLO PARA PRUEBA
-- (pedido del propietario, 2026-12-22). Todo queda con production_visible=false y con las
-- etiquetas DEMO / PRUEBA / SIN DINERO REAL. Zona: Iquique.
--
-- También se actualiza marketplace_service_cover_v1:
--  * en Prueba, un producto DEMO sin pedidos usa su sold_count de ejemplo, para que se vean
--    «Los más pedidos» y «Los más vendidos». En Producción solo cuentan pedidos entregados;
--  * cada local dice si su envío es gratis (free_delivery).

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
  v_merchants jsonb;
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

  select coalesce(jsonb_agg(
    e.value || jsonb_build_object('free_delivery',
      coalesce(m.menu_fee_pricing='flat' and m.menu_flat_fee=0,false))
    order by e.ordinality),'[]'::jsonb)
  into v_merchants
  from jsonb_array_elements(v_home->'merchants') with ordinality e
  join public.marketplace_merchants m on m.id=(e.value->>'id')::uuid;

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
      n.sold as sold_recent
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
    cross join lateral (
      select coalesce(t.sold,
        case when v_preview and 'DEMO'=any(p.tags) then p.sold_count end,0) as sold
    ) n
    where p.active=true
      and m.active=true
      and m.zone_id=v_zone_id
      and m.category_key=v_key
      and case when v_preview then m.preview_visible else m.production_visible end
    order by n.sold desc,(e.price<p.price) desc,p.is_featured desc,p.sort_order,p.name
    limit 300
  ) x;

  return v_home || jsonb_build_object(
    'banners',v_banners,
    'merchants',v_merchants,
    'featured_products',v_products,
    'top_period',v_period
  );
end;
$function$;

insert into public.marketplace_service_categories(
  merchant_category_key,tag_key,name,sort_order,active,preview_visible,production_visible)
values
  ('restaurants','pollo','Pollo',35,true,true,false),
  ('restaurants','postres','Postres',50,true,true,false),
  ('markets','carnes','Carnes',50,true,true,false),
  ('markets','panaderia','Panadería',60,true,true,false),
  ('markets','limpieza','Limpieza',70,true,true,false)
on conflict do nothing;

do $demo$
declare
  v_zone uuid;
  v_base text := 'https://expressviajes.online/demo/maqueta/';
  v_tags text[] := array['DEMO','PRUEBA','SIN DINERO REAL'];
  v_hours jsonb := '{"mon":[],"tue":[],"wed":[],"thu":[],"fri":[],"sat":[],"sun":[]}';
  v_product uuid;
  v_group uuid;
begin
  select id into v_zone from public.service_zones
  where country_code='CL' and city='Iquique' and active=true
  order by created_at limit 1;
  if v_zone is null then return; end if;

  create temporary table demo_shop(
    key text, cat text, name text, about text, lat numeric, lng numeric, rating numeric,
    eta1 int, eta2 int, fee numeric, minimum numeric, plus boolean, photo text, tag_keys text[], pos int
  ) on commit drop;
  insert into demo_shop values
    ('puerto','restaurants','Sabores del Puerto','Comida casera',-20.2120,-70.1500,4.8,20,35,1500,4000,true,'bowl',array['comida-casera'],1),
    ('luis','restaurants','Pizzería Don Luis','Pizzas y pastas',-20.2150,-70.1480,4.6,25,40,1500,5000,true,'pizza',array['pizza'],2),
    ('norte','restaurants','Pollos El Norte','Pollo y hamburguesas',-20.2160,-70.1460,4.5,20,30,0,4000,false,'burger',array['hamburguesas','pollo'],3),
    ('sushi','restaurants','Sushi Cavancha','Rolls y sashimi',-20.2300,-70.1450,4.9,30,45,2000,6000,true,'sushi',array['sushi'],4),
    ('dulce','restaurants','Dulce Norte','Tortas y postres',-20.2140,-70.1510,4.7,15,25,1000,3000,false,'torta',array['postres'],5),
    ('central','markets','Súper Central','Supermercado',-20.2130,-70.1470,4.7,30,45,2000,5000,false,'super',array['abarrotes','lacteos','frutas-verduras','bebidas','carnes','limpieza'],1),
    ('vega','markets','Frutería La Vega','Frutas y verduras',-20.2125,-70.1455,4.8,20,35,1500,3000,false,'verdura',array['frutas-verduras'],2),
    ('prat','markets','Minimarket Prat','Minimarket',-20.2135,-70.1520,4.5,15,25,1000,2000,true,'pan',array['panaderia','abarrotes'],3);

  insert into public.marketplace_merchants(
    id,zone_id,category_key,name,description,image_url,cover_image_url,active,preview_visible,
    production_visible,rating,eta_min_minutes,eta_max_minutes,delivery_fee,sort_order,address,
    latitude,longitude,business_hours,open_override,minimum_order,tags,tag_keys,
    courier_mode,menu_fee_pricing,menu_flat_fee)
  select md5('express-maqueta:'||s.key)::uuid,v_zone,s.cat,s.name,s.about,
    v_base||s.photo||'.webp',v_base||s.photo||'.webp',true,true,false,s.rating,s.eta1,s.eta2,s.fee,
    s.pos,'Dirección simulada · Iquique · NO ES UN COMERCIO REAL',s.lat,s.lng,v_hours,true,
    s.minimum,v_tags,s.tag_keys,'menu','flat',s.fee
  from demo_shop s
  on conflict (id) do nothing;

  insert into public.marketplace_plus_merchant_benefits(merchant_id,enabled)
  select md5('express-maqueta:'||s.key)::uuid,s.plus from demo_shop s
  on conflict (merchant_id) do nothing;

  create temporary table demo_item(
    pos serial, key text, shop text, section text, name text, price numeric, promo numeric,
    about text, photo text, sold int
  ) on commit drop;
  insert into demo_item(key,shop,section,name,price,promo,about,photo,sold) values
    ('alm','puerto','Almuerzos','Almuerzo del día',5900,4900,'Plato de fondo, ensalada y pan','bowl',12),
    ('pol','puerto','Almuerzos','Pollo asado con arroz',5500,null,'Un cuarto de pollo con arroz','pollo',10),
    ('caz','puerto','Almuerzos','Cazuela de pollo',3800,null,'Con papa, choclo y zapallo','sopa',42),
    ('jug','puerto','Bebidas y postres','Jugo natural',1500,null,'Vaso de 400 ml','jugo',6),
    ('pfa','luis','Pizzas','Pizza familiar',9900,null,'Masa tradicional, 8 trozos','pizza',60),
    ('pme','luis','Pizzas','Pizza mediana',7400,null,'Masa tradicional, 6 trozos','pizza',9),
    ('las','luis','Pastas','Lasaña de carne',6700,null,'Porción individual','lasana',7),
    ('ham','norte','Combos','Hamburguesa con papas',4500,null,'Con queso y papas fritas','burger',54),
    ('ppa','norte','Combos','Pollo con papas',6900,null,'Medio pollo con papas fritas','pollo',48),
    ('pap','norte','Agregados','Papas fritas',2500,null,'Porción mediana','papas',8),
    ('sus','sushi','Rolls','Roll de salmón 8 piezas',7900,6300,'Salmón, palta y queso crema','sushi',11),
    ('tor','dulce','Tortas','Torta de chocolate',3200,2700,'Trozo individual','torta',5),
    ('tna','dulce','Tortas','Torta de naranja',3000,null,'Trozo individual','postre',4),
    ('leche','central','Lácteos','Leche entera 1 L',1190,990,null,'leche',9),
    ('yogur','central','Lácteos','Yogur 4 unidades',1800,null,null,'yogur',8),
    ('queso','central','Lácteos','Queso laminado 250 g',2900,null,null,'queso',7),
    ('mante','central','Lácteos','Mantequilla 250 g',1900,null,null,'mante',40),
    ('platano','central','Frutas y verduras','Plátanos 1 kg',1390,null,null,'platano',60),
    ('tomate','central','Frutas y verduras','Tomates 1 kg',1500,null,null,'tomate',35),
    ('palta','central','Frutas y verduras','Paltas 1 kg',3900,null,null,'palta',50),
    ('papa','central','Frutas y verduras','Papas 2 kg',2200,null,null,'papa',6),
    ('arroz','central','Abarrotes','Arroz 1 kg',1500,null,null,'arroz',55),
    ('aceite','central','Abarrotes','Aceite 900 ml',2700,2300,null,'aceite',5),
    ('cafe','central','Abarrotes','Café 170 g',4600,null,null,'cafe',45),
    ('bebida','central','Bebidas','Bebida cola 1,5 L',1900,null,null,'cola',4),
    ('agua','central','Bebidas','Agua mineral 1,6 L',900,null,null,'agua',4),
    ('jugo','central','Bebidas','Jugo de naranja 1 L',1300,null,null,'jugo',4),
    ('carne','central','Carnes','Carne para asado 1 kg',8900,null,null,'carne',3),
    ('limp','central','Limpieza','Limpiador 900 ml',2490,1990,null,'limpieza',3),
    ('ens','vega','Frutas y verduras','Mix de ensalada 500 g',2500,1900,null,'verdura',2),
    ('pan','prat','Panadería','Pan integral 500 g',2100,null,null,'pan',2);

  insert into public.marketplace_menu_sections(
    id,merchant_id,section_key,name,sort_order,active,preview_visible,production_visible)
  select md5('express-maqueta:'||i.shop||':'||i.section)::uuid,md5('express-maqueta:'||i.shop)::uuid,
    'maqueta-'||min(i.pos),i.section,min(i.pos),true,true,false
  from demo_item i group by i.shop,i.section
  on conflict (id) do nothing;

  insert into public.marketplace_products(
    id,merchant_id,menu_section_id,name,description,price,promo_price,currency_code,image_url,
    active,sort_order,sold_count,tags)
  select md5('express-maqueta:producto:'||i.key)::uuid,md5('express-maqueta:'||i.shop)::uuid,
    md5('express-maqueta:'||i.shop||':'||i.section)::uuid,i.name,i.about,i.price,i.promo,'CLP',
    v_base||i.photo||'.webp',true,i.pos,i.sold,array['DEMO','PRUEBA']
  from demo_item i
  on conflict (id) do nothing;

  -- «Almuerzo del día» tiene opciones: su «+» abre el plato.
  v_product := md5('express-maqueta:producto:alm')::uuid;
  if not exists(select 1 from public.marketplace_product_modifier_groups where product_id=v_product) then
    insert into public.marketplace_product_modifier_groups(product_id,name,min_select,max_select,required,sort_order,active)
    values(v_product,'Elige tu plato de fondo',1,1,true,1,true) returning id into v_group;
    insert into public.marketplace_product_modifiers(group_id,name,price_delta,active,sort_order)
    values(v_group,'Pollo asado',0,true,1),(v_group,'Cazuela',0,true,2),(v_group,'Lasaña',1000,true,3);
    insert into public.marketplace_product_modifier_groups(product_id,name,min_select,max_select,required,sort_order,active)
    values(v_product,'Agregados',0,2,false,2,true) returning id into v_group;
    insert into public.marketplace_product_modifiers(group_id,name,price_delta,active,sort_order)
    values(v_group,'Papas fritas',1500,true,1),(v_group,'Palta',1000,true,2);
  end if;

  insert into public.marketplace_banners(
    id,title,cta_label,style_key,active,preview_visible,production_visible,sort_order,zone_id,
    merchant_category_key,image_url,merchant_id)
  select md5('express-maqueta:anuncio:'||a.shop)::uuid,a.title,a.cta,'blue',true,true,false,a.pos,v_zone,
    a.cat,v_base||a.photo||'.webp',md5('express-maqueta:'||a.shop)::uuid
  from (values
    ('sushi','restaurants','Rolls de salmón con 20 % menos','Pedir ahora','sushi',1),
    ('luis','restaurants','La pizza familiar para compartir','Ver menú','pizza',2),
    ('norte','restaurants','Envío gratis todo el día','Pedir ahora','burger',3),
    ('vega','markets','Semana de frutas y verduras','Ver ofertas','verdura',1),
    ('central','markets','Llena tu despensa con descuento','Comprar','super',2),
    ('prat','markets','Pan recién horneado en 15 minutos','Pedir ahora','pan',3)
  ) a(shop,cat,title,cta,photo,pos)
  on conflict (id) do nothing;
end
$demo$;
