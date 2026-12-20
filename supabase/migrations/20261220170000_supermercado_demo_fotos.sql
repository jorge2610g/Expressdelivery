-- Fotos de los productos del «Supermercado Express DEMO» (solo Prueba).
-- Archivos en web/demo/super-*.jpg (Unsplash, uso comercial libre). Idempotente.
update public.marketplace_products p
   set image_url = 'https://expressviajes.online/demo/' || f.file
  from public.marketplace_merchants m,
       (values ('Arroz 1 kg', 'super-arroz.jpg'),
               ('Fideos 400 g', 'super-fideos.jpg'),
               ('Aceite 1 L', 'super-aceite.jpg'),
               ('Leche 1 L', 'super-leche.jpg'),
               ('Huevos x12', 'super-huevos.jpg'),
               ('Yogur', 'super-yogur.jpg'),
               ('Agua mineral', 'super-agua.jpg'),
               ('Bebida 1,5 L', 'super-bebida.jpg'),
               ('Detergente', 'super-detergente.jpg'),
               ('Papel higiénico x4', 'super-papel.jpg')) as f(name, file)
 where m.id = p.merchant_id
   and m.name = 'Supermercado Express DEMO'
   and m.production_visible = false
   and p.name = f.name;
