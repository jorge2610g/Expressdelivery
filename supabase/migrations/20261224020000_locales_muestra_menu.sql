-- Menú propio para los 5 restaurantes de muestra de Iquique (pedido del propietario,
-- 2026-12-23: verlos en Producción y después reemplazarlos por los reales).
-- Fotos de Unsplash. Encenderlos en Producción se hace con el editor de locales del panel.
--
-- Seguro: un local con la etiqueta DEMO se puede ver en Producción, pero no recibe pedidos.
create or replace function public.marketplace_order_merchant_visible_guard()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if not exists(
    select 1 from public.marketplace_merchants m
    where m.id=new.merchant_id
      and case when new.channel='preview' then m.preview_visible else m.production_visible end
  ) then
    raise exception 'Este local no está disponible para pedidos en este momento.'
      using errcode='P0001';
  end if;
  if new.channel is distinct from 'preview' and exists(
    select 1 from public.marketplace_merchants m
    where m.id=new.merchant_id and 'DEMO'=any(m.tags)
  ) then
    raise exception 'Este local todavía no recibe pedidos.' using errcode='P0001';
  end if;
  return new;
end;
$function$;

do $menu$
begin
  create temporary table demo_menu(
    pos serial, shop text, section text, name text, price numeric, promo numeric,
    about text, photo text
  ) on commit drop;
  insert into demo_menu(shop,section,name,price,promo,about,photo) values
    ('puerto','Almuerzos','Salmón a la plancha',8900,null,'Con ensalada fresca','1580476262798-bddd9f4b7369'),
    ('puerto','Almuerzos','Pescado con verduras',7900,6900,'Filete dorado y verduras salteadas','1519708227418-c8fd9a32b7a2'),
    ('puerto','Almuerzos','Tallarines con salsa',5200,null,'Salsa de tomate casera','1621996346565-e3dbc646d9a9'),
    ('puerto','Ensaladas','Ensalada completa',4500,null,'Palta, tomate, garbanzos y hojas verdes','1512621776951-a57141f2eefd'),
    ('puerto','Bebidas y postres','Postre de frutilla',2200,null,'Crema y frutillas frescas','1488477181946-6428a0291777'),
    ('puerto','Bebidas y postres','Bebida en lata',1300,null,'350 ml','1622483767028-3f66f32aef97'),
    ('luis','Pizzas','Pizza pepperoni',10900,9500,'Doble pepperoni y mozzarella','1628840042765-356cda07504e'),
    ('luis','Pizzas','Pizza margarita',9500,null,'Tomate, mozzarella y albahaca','1574071318508-1cdbab80d002'),
    ('luis','Pizzas','Pizza de espinaca y queso',9900,null,'Espinaca, cebolla morada y queso','1511689660979-10d2b1aada49'),
    ('luis','Pastas','Espagueti a la boloñesa',6900,null,'Carne y salsa de tomate','1622973536968-3ead9e780960'),
    ('luis','Para acompañar','Pan de ajo',2900,null,'Con mantequilla y perejil','1573140401552-3fab0b24306f'),
    ('luis','Postres y bebidas','Tiramisú',3500,null,'Porción individual','1571877227200-a0d98ea607e9'),
    ('luis','Postres y bebidas','Bebida en lata',1300,null,'350 ml','1622483767028-3f66f32aef97'),
    ('norte','Pollos','Pollo entero asado',11900,9900,'Para 3 o 4 personas','1598103442097-8b74394b95c6'),
    ('norte','Pollos','Alitas picantes',6500,null,'10 unidades con salsa','1567620832903-9fc6debc209f'),
    ('norte','Pollos','Tiras de pollo crujiente',5900,null,'8 unidades con salsa','1562967914-608f82629710'),
    ('norte','Hamburguesas','Hamburguesa clásica',5500,null,'Carne, queso, lechuga y cebolla','1568901346375-23c9450c58cd'),
    ('norte','Hamburguesas','Hamburguesa doble con tocino',7500,null,'Doble carne, queso y tocino','1553979459-d2229ba7433b'),
    ('norte','Bebidas','Bebida en lata',1300,null,'350 ml','1622483767028-3f66f32aef97'),
    ('sushi','Rolls','Roll envuelto en salmón',8500,null,'8 piezas con palta','1579584425555-c3ce17fd4351'),
    ('sushi','Rolls','Tabla mixta 40 piezas',24900,21900,'Para compartir','1553621042-f6e147245754'),
    ('sushi','Nigiri y sashimi','Nigiri surtido',7900,null,'8 piezas','1617196034796-73dfa7b1fd56'),
    ('sushi','Nigiri y sashimi','Bowl de sashimi',9900,null,'Pescado fresco y verduras','1534482421-64566f976cfa'),
    ('sushi','Platos calientes','Gyozas',4500,null,'6 unidades al vapor','1496116218417-1a781b1c416c'),
    ('sushi','Platos calientes','Ramen con camarones',7900,null,'Huevo, camarones y fideos','1569718212165-3a8278d5f624'),
    ('sushi','Bebidas','Bebida en lata',1300,null,'350 ml','1622483767028-3f66f32aef97'),
    ('dulce','Tortas','Cheesecake de arándanos',3600,null,'Trozo individual','1533134242443-d4fd215305ad'),
    ('dulce','Tortas','Torta de frambuesa',3800,null,'Trozo individual','1565958011703-44f9829ba187'),
    ('dulce','Tortas','Pie de limón',3200,null,'Trozo individual','1519915028121-7d3463d20b13'),
    ('dulce','Pastelería','Brownie de chocolate',2200,null,'Unidad','1606313564200-e75d5e30476c'),
    ('dulce','Pastelería','Cupcake de vainilla',1900,null,'Unidad','1576618148400-f54bed99fcfd'),
    ('dulce','Pastelería','Galletas con chocolate',1800,null,'3 unidades','1499636136210-6f4ee915583e'),
    ('dulce','Pastelería','Donas glaseadas',3900,3200,'3 unidades','1551024601-bec78aea704b'),
    ('dulce','Pastelería','Croissant',1700,null,'Recién horneado','1555507036-ab1f4038808a'),
    ('dulce','Bebidas','Café con leche',2400,null,'Vaso mediano','1509042239860-f550ce710b93');

  insert into public.marketplace_menu_sections(
    id,merchant_id,section_key,name,sort_order,active,preview_visible,production_visible)
  select md5('express-maqueta:'||i.shop||':'||i.section)::uuid,m.id,
    'muestra-'||min(i.pos),i.section,100+min(i.pos),true,true,true
  from demo_menu i
  join public.marketplace_merchants m on m.id=md5('express-maqueta:'||i.shop)::uuid
  group by i.shop,i.section,m.id
  on conflict (id) do nothing;

  update public.marketplace_menu_sections s
  set production_visible=true,updated_at=now()
  where s.merchant_id in (
    select md5('express-maqueta:'||k)::uuid
    from unnest(array['puerto','luis','norte','sushi','dulce']) k);

  insert into public.marketplace_products(
    id,merchant_id,menu_section_id,name,description,price,promo_price,currency_code,image_url,
    active,sort_order,tags)
  select md5('express-maqueta:producto:'||i.shop||':'||i.name)::uuid,m.id,
    md5('express-maqueta:'||i.shop||':'||i.section)::uuid,i.name,i.about,i.price,i.promo,'CLP',
    'https://images.unsplash.com/photo-'||i.photo||'?w=800&h=600&fit=crop&q=70&fm=webp',
    true,100+i.pos,array['DEMO','PRUEBA']
  from demo_menu i
  join public.marketplace_merchants m on m.id=md5('express-maqueta:'||i.shop)::uuid
  on conflict (id) do nothing;
end
$menu$;
