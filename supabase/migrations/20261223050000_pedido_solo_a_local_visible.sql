-- Un pedido solo se crea si el local está visible en el entorno de ese pedido (orden del
-- propietario, 2026-12-22). Antes el servidor no lo comprobaba: solo lo ocultaba la pantalla.
-- Corre al crear el pedido; no toca pedidos ya hechos.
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
  return new;
end;
$function$;
revoke all on function public.marketplace_order_merchant_visible_guard() from public,anon,authenticated;

create or replace trigger a1_marketplace_order_merchant_visible
  before insert on public.marketplace_orders
  for each row execute function public.marketplace_order_merchant_visible_guard();

-- Cupón de ejemplo de comida y súper, solo en Prueba (Iquique).
insert into public.marketplace_coupons(
  id,zone_id,country_code,code,title,description,discount_type,discount_value,min_order,
  funded_by,per_user_limit,active,preview_visible,production_visible,channel)
select md5('express-maqueta:cupon')::uuid,z.id,'CL','DEMO2000','$ 2.000 de descuento',
  'Cupón de prueba para restaurantes y súper','fixed',2000,8000,'express',50,true,true,false,'preview'
from public.service_zones z
where z.country_code='CL' and z.city='Iquique' and z.active=true
order by z.created_at limit 1
on conflict (id) do nothing;
