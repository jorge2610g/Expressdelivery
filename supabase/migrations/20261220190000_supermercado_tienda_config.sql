-- Tienda estilo supermercado (category_key = 'markets'): todo lo que ve el cliente se
-- configura desde el portal del comercio. Migración nueva, SIN aplicar (la aplica quien
-- coordina tras verificar las definiciones vivas).
--
-- Qué hace:
--  1. Foto por categoría de producto (marketplace_merchant_product_categories.image_url).
--  2. Banner de ofertas de la tienda en marketplace_merchants (dato del comercio, no es un
--     interruptor de función): título, subtítulo, imagen y mostrar/ocultar.
--  3. RPC del portal que guardan esos datos (categoría con foto, perfil con banner, etiqueta
--     de la oferta del producto) y que los devuelven (categories_all, profile, editor_get).
--  4. marketplace_merchant_detail_v2 devuelve las categorías activas, el banner, la zona y
--     category_id en cada producto.
--
-- Parche vivo: cada texto a reemplazar debe aparecer exactamente 1 vez (si no, falla y no
-- cambia nada). Las funciones con firma nueva se crean como sobrecarga, se borra la vieja y se
-- repiten los permisos (mismos controles de dueño/encargado: viven dentro del cuerpo).

-- 1. y 2. Columnas.
alter table public.marketplace_merchant_product_categories
  add column if not exists image_url text;

alter table public.marketplace_merchants
  add column if not exists store_banner_title text,
  add column if not exists store_banner_subtitle text,
  add column if not exists store_banner_image_url text,
  add column if not exists store_banner_active boolean not null default false;

-- 3a. Funciones con la misma firma: se editan en su sitio.
do $mig$
declare
  v_def text;
  v_edit record;
  v_count int;
begin
  for v_edit in
    select * from (values
      -- Portal: la lista de categorías devuelve la foto.
      (1, 'public.marketplace_merchant_categories_all(uuid,text)'::regprocedure,
          $o$'name', c.name, 'active', c.active,$o$,
          $n$'name', c.name, 'image_url', c.image_url, 'active', c.active,$n$),
      -- Portal: el perfil devuelve el banner.
      (2, 'public.marketplace_merchant_profile(uuid,text)'::regprocedure,
          $o$'transfer_instructions', m.transfer_instructions,$o$,
          $n$'transfer_instructions', m.transfer_instructions,
      'store_banner_title', m.store_banner_title,
      'store_banner_subtitle', m.store_banner_subtitle,
      'store_banner_image_url', m.store_banner_image_url,
      'store_banner_active', m.store_banner_active,$n$),
      -- Portal: el editor de producto devuelve la etiqueta de la oferta.
      (3, 'public.marketplace_product_editor_get(uuid,uuid,text)'::regprocedure,
          $o$'compare_at_price', p.compare_at_price)$o$,
          $n$'compare_at_price', p.compare_at_price, 'promo_label', p.promo_label)$n$),
      -- Cliente: detalle del local con banner, zona, categorías y category_id por producto.
      (4, 'public.marketplace_merchant_detail_v2(uuid,text)'::regprocedure,
          $o$'image_url',m.image_url,'cover_image_url',m.cover_image_url,$o$,
          $n$'image_url',m.image_url,'cover_image_url',m.cover_image_url,
    'zone_name',z.name,'zone_city',z.city,
    'store_banner_title',m.store_banner_title,'store_banner_subtitle',m.store_banner_subtitle,
    'store_banner_image_url',m.store_banner_image_url,'store_banner_active',m.store_banner_active,$n$),
      (5, 'public.marketplace_merchant_detail_v2(uuid,text)'::regprocedure,
          $o$v_reviews jsonb;$o$,
          $n$v_reviews jsonb;
  v_categories jsonb;$n$),
      (6, 'public.marketplace_merchant_detail_v2(uuid,text)'::regprocedure,
          $o$if v_merchant is null then raise exception 'Comercio no disponible'; end if;$o$,
          $n$if v_merchant is null then raise exception 'Comercio no disponible'; end if;

  select coalesce(jsonb_agg(jsonb_build_object(
    'id',c.id,'name',c.name,'image_url',c.image_url,'sort_order',c.sort_order
  ) order by c.sort_order,c.name),'[]'::jsonb)
  into v_categories
  from public.marketplace_merchant_product_categories c
  where c.merchant_id=p_merchant_id and c.active=true;$n$),
      (7, 'public.marketplace_merchant_detail_v2(uuid,text)'::regprocedure,
          $o$p.id,p.merchant_id,p.menu_section_id,p.name,$o$,
          $n$p.id,p.merchant_id,p.menu_section_id,p.category_id,p.name,$n$),
      (8, 'public.marketplace_merchant_detail_v2(uuid,text)'::regprocedure,
          $o$'reviews',v_reviews$o$,
          $n$'reviews',v_reviews,'categories',v_categories$n$)
    ) e(n, fn, old_text, new_text)
    order by n
  loop
    v_def := pg_get_functiondef(v_edit.fn);
    v_count := (length(v_def) - length(replace(v_def, v_edit.old_text, ''))) / length(v_edit.old_text);
    if v_count <> 1 then
      raise exception 'Edición %: se esperaba 1 coincidencia y hay %', v_edit.n, v_count;
    end if;
    execute replace(v_def, v_edit.old_text, v_edit.new_text);
  end loop;
end
$mig$;

-- 3b. Funciones con parámetros nuevos opcionales (firma nueva): se crea la sobrecarga a
--     partir de la definición viva, se borra la vieja y se repiten los permisos.
--     Semántica: parámetro null = no tocar; texto vacío = quitar.
do $mig$
declare
  v_def text;
  v_item record;
  v_count int;
  i int;
begin
  for v_item in
    select * from (values
      (1, 'public.marketplace_merchant_upsert_category(uuid,uuid,text,text)'::regprocedure,
          'public.marketplace_merchant_upsert_category(uuid,uuid,text,text,text)',
          array[
            array[$o$p_channel text)$o$,
                  $n$p_channel text, p_image_url text DEFAULT NULL::text)$n$],
            array[$o$return to_jsonb(v_row);$o$,
                  $n$if p_image_url is not null then
    update public.marketplace_merchant_product_categories
       set image_url = nullif(trim(p_image_url), ''), updated_at = now()
     where id = v_row.id and merchant_id = p_merchant_id
    returning * into v_row;
  end if;
  return to_jsonb(v_row);$n$]
          ]::text[]),
      (2, 'public.marketplace_merchant_update_profile(uuid,text,text,text,text,text,numeric,integer,integer,text)'::regprocedure,
          'public.marketplace_merchant_update_profile(uuid,text,text,text,text,text,numeric,integer,integer,text,text,text,text,boolean)',
          array[
            array[$o$p_transfer_instructions text)$o$,
                  $n$p_transfer_instructions text,
  p_store_banner_title text DEFAULT NULL::text,
  p_store_banner_subtitle text DEFAULT NULL::text,
  p_store_banner_image_url text DEFAULT NULL::text,
  p_store_banner_active boolean DEFAULT NULL::boolean)$n$],
            array[$o$transfer_instructions = nullif(trim(coalesce(p_transfer_instructions, '')), ''),$o$,
                  $n$transfer_instructions = nullif(trim(coalesce(p_transfer_instructions, '')), ''),
    store_banner_title = case when p_store_banner_title is null then m.store_banner_title
      else left(nullif(trim(p_store_banner_title), ''), 80) end,
    store_banner_subtitle = case when p_store_banner_subtitle is null then m.store_banner_subtitle
      else left(nullif(trim(p_store_banner_subtitle), ''), 160) end,
    store_banner_image_url = case when p_store_banner_image_url is null then m.store_banner_image_url
      else nullif(trim(p_store_banner_image_url), '') end,
    store_banner_active = coalesce(p_store_banner_active, m.store_banner_active),$n$]
          ]::text[]),
      (3, 'public.marketplace_product_editor_save(uuid,uuid,uuid,text,text,numeric,boolean,text,boolean,numeric,timestamptz,timestamptz,text)'::regprocedure,
          'public.marketplace_product_editor_save(uuid,uuid,uuid,text,text,numeric,boolean,text,boolean,numeric,timestamptz,timestamptz,text,text)',
          array[
            array[$o$p_channel text)$o$,
                  $n$p_channel text, p_promo_label text DEFAULT NULL::text)$n$],
            array[$o$compare_at_price = case when p_promo_price is null then null else p_price end,$o$,
                  $n$compare_at_price = case when p_promo_price is null then null else p_price end,
    promo_label = case when p_promo_label is null then promo_label
      else left(nullif(trim(p_promo_label), ''), 30) end,$n$]
          ]::text[])
    ) e(n, fn, new_sig, edits)
    order by n
  loop
    v_def := pg_get_functiondef(v_item.fn);
    for i in 1 .. array_length(v_item.edits, 1) loop
      v_count := (length(v_def) - length(replace(v_def, v_item.edits[i][1], '')))
                 / length(v_item.edits[i][1]);
      if v_count <> 1 then
        raise exception 'Función %, edición %: se esperaba 1 coincidencia y hay %',
          v_item.n, i, v_count;
      end if;
      v_def := replace(v_def, v_item.edits[i][1], v_item.edits[i][2]);
    end loop;
    execute v_def;
    execute format('drop function %s', v_item.fn);
    execute format('revoke all on function %s from public, anon', v_item.new_sig);
    execute format('grant execute on function %s to authenticated', v_item.new_sig);
  end loop;
end
$mig$;
