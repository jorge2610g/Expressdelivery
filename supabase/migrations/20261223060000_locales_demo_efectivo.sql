-- Los locales de la maqueta (solo Prueba) aceptan efectivo, para poder probar un pedido entero.
insert into public.marketplace_merchant_payment_settings(merchant_id,cash_enabled)
select m.id,true
from public.marketplace_merchants m
where m.id in (
  select md5('express-maqueta:'||k)::uuid
  from unnest(array['puerto','luis','norte','sushi','dulce','central','vega','prat']) k)
on conflict (merchant_id) do nothing;
