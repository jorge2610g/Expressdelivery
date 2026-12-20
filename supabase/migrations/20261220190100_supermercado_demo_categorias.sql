-- Supermercado demo (solo Prueba, local 94fcf69d-…): crea las categorías del portal a partir de
-- sus secciones de menú, asigna cada producto a su categoría y deja de ejemplo una oferta y el
-- banner de la tienda, para ver el diseño de supermercado completo. Todo se puede cambiar o
-- quitar desde el portal del comercio. No toca ningún comercio de Producción.
do $demo$
declare
  v_merchant uuid := '94fcf69d-39d2-4494-b162-285dcd88e9b9';
  v_section record;
  v_cat uuid;
begin
  if not exists (
    select 1 from public.marketplace_merchants
     where id = v_merchant and production_visible = false
  ) then
    return;
  end if;

  for v_section in
    select s.id, s.name, s.sort_order
      from public.marketplace_menu_sections s
     where s.merchant_id = v_merchant
     order by s.sort_order
  loop
    select c.id into v_cat
      from public.marketplace_merchant_product_categories c
     where c.merchant_id = v_merchant and lower(c.name) = lower(v_section.name)
     limit 1;
    if v_cat is null then
      insert into public.marketplace_merchant_product_categories
        (merchant_id, name, active, sort_order)
      values (v_merchant, v_section.name, true, v_section.sort_order)
      returning id into v_cat;
    end if;

    update public.marketplace_products p
       set category_id = v_cat, updated_at = now()
     where p.merchant_id = v_merchant
       and p.menu_section_id = v_section.id
       and p.category_id is null;

    update public.marketplace_merchant_product_categories c
       set image_url = (
             select p.image_url from public.marketplace_products p
              where p.category_id = v_cat and p.image_url is not null
              order by p.sort_order limit 1),
           updated_at = now()
     where c.id = v_cat and c.image_url is null;

    v_cat := null;
  end loop;

  -- Ofertas de ejemplo (precio normal tachado + precio de oferta).
  update public.marketplace_products
     set promo_price = round(price * 0.8), compare_at_price = price,
         promo_label = 'Oferta', promo_start_at = null, promo_end_at = null,
         updated_at = now()
   where merchant_id = v_merchant and name in ('Aceite 1 L', 'Detergente')
     and promo_price is null;

  update public.marketplace_products
     set is_featured = true, updated_at = now()
   where merchant_id = v_merchant and name in ('Leche 1 L', 'Arroz 1 kg', 'Huevos x12');

  update public.marketplace_merchants
     set store_banner_title = coalesce(store_banner_title, 'Ofertas de la semana'),
         store_banner_subtitle = coalesce(store_banner_subtitle, 'Hasta 20% en productos seleccionados'),
         store_banner_active = true,
         updated_at = now()
   where id = v_merchant;
end
$demo$;
