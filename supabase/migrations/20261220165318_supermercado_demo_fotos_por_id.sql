-- La migración 20261220170000 buscaba el local por nombre y el propietario ya lo
-- había renombrado («Supermercado Lider»): no actualizó nada. Se asigna por id.
-- Aplicada el 2026-12-20 (registrada como 20261220165318).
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
   and m.id = '94fcf69d-39d2-4494-b162-285dcd88e9b9'
   and m.production_visible = false
   and p.name = f.name
   and p.image_url is null;
