-- Editor completo de producto para el portal de restaurantes: grupos de opciones,
-- precio con descuento por fechas, recomendados y «Recomendado» (is_featured).
-- Usa el interruptor existente marketplace_merchant_payments_enabled (por alcance);
-- no se crea ningún interruptor nuevo. Sin acceso directo a las tablas: solo estas funciones.
-- Con el interruptor apagado la lectura devuelve feature_enabled=false y el portal
-- mantiene el diálogo de siempre.

-- 1. Cantidad gratis por grupo. OJO: de momento solo se guarda; el cobro del pedido
--    (marketplace_quote_order_v2 / marketplace_create_order_v2) aún suma todos los extras.
alter table public.marketplace_product_modifier_groups
  add column if not exists free_select integer not null default 0;
do $chk$
begin
  if not exists (select 1 from pg_constraint
      where conname = 'marketplace_modifier_groups_free_select_chk') then
    alter table public.marketplace_product_modifier_groups
      add constraint marketplace_modifier_groups_free_select_chk
      check (free_select >= 0 and free_select <= max_select);
  end if;
end $chk$;

-- 2. Permiso: owner/manager del local, cuenta del entorno, interruptor encendido.
create or replace function public.marketplace_product_editor_require(
  p_merchant_id uuid, p_channel text)
returns void
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_role text;
begin
  v_role := public.marketplace_portal_role(p_merchant_id, p_channel);
  if v_role not in ('owner', 'manager')
     or not public.marketplace_merchant_payments_switch_on(p_merchant_id, auth.uid(), p_channel) then
    raise exception 'No autorizado';
  end if;
end $$;
revoke all on function public.marketplace_product_editor_require(uuid, text) from public, anon, authenticated;

-- El producto debe pertenecer al local.
create or replace function public.marketplace_product_editor_check_product(
  p_merchant_id uuid, p_product_id uuid)
returns void
language plpgsql
stable
security definer
set search_path to 'public'
as $$
begin
  if p_product_id is null or not exists (
    select 1 from public.marketplace_products p
    where p.id = p_product_id and p.merchant_id = p_merchant_id) then
    raise exception 'Producto no encontrado';
  end if;
end $$;
revoke all on function public.marketplace_product_editor_check_product(uuid, uuid) from public, anon, authenticated;

-- Cadena opción -> grupo -> producto -> local.
create or replace function public.marketplace_product_editor_group_product(
  p_merchant_id uuid, p_group_id uuid)
returns uuid
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_product uuid;
begin
  select g.product_id into v_product
  from public.marketplace_product_modifier_groups g
  join public.marketplace_products p on p.id = g.product_id
  where g.id = p_group_id and p.merchant_id = p_merchant_id;
  if v_product is null then raise exception 'Grupo no encontrado'; end if;
  return v_product;
end $$;
revoke all on function public.marketplace_product_editor_group_product(uuid, uuid) from public, anon, authenticated;

-- JSON de un producto con sus grupos y opciones.
create or replace function public.marketplace_product_editor_groups_json(p_product_id uuid)
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
    'id', g.id, 'name', g.name, 'required', g.required,
    'min_select', g.min_select, 'max_select', g.max_select,
    'free_select', g.free_select, 'active', g.active, 'sort_order', g.sort_order,
    'options', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', o.id, 'name', o.name, 'price_delta', o.price_delta,
        'active', o.active, 'sort_order', o.sort_order)
        order by o.sort_order, o.created_at)
      from public.marketplace_product_modifiers o where o.group_id = g.id), '[]'::jsonb)
  ) order by g.sort_order, g.created_at), '[]'::jsonb)
  from public.marketplace_product_modifier_groups g
  where g.product_id = p_product_id;
$$;
revoke all on function public.marketplace_product_editor_groups_json(uuid) from public, anon, authenticated;

-- 3. Lectura completa. Con el interruptor apagado: feature_enabled=false, sin error.
create or replace function public.marketplace_product_editor_get(
  p_merchant_id uuid, p_product_id uuid, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_role text;
  v_currency text;
  v_product jsonb;
  v_cats jsonb;
begin
  v_role := public.marketplace_portal_role(p_merchant_id, p_channel);
  if v_role not in ('owner', 'manager')
     or not public.marketplace_merchant_payments_switch_on(p_merchant_id, auth.uid(), p_channel) then
    return jsonb_build_object('feature_enabled', false, 'role', v_role);
  end if;
  select z.currency_code into v_currency
  from public.marketplace_merchants m join public.service_zones z on z.id = m.zone_id
  where m.id = p_merchant_id;
  select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'name', c.name)
    order by c.sort_order, c.name), '[]'::jsonb) into v_cats
  from public.marketplace_merchant_product_categories c
  where c.merchant_id = p_merchant_id and c.active;
  if p_product_id is not null then
    perform public.marketplace_product_editor_check_product(p_merchant_id, p_product_id);
    select jsonb_build_object(
      'id', p.id, 'name', p.name, 'description', p.description, 'price', p.price,
      'active', p.active, 'image_url', p.image_url, 'category_id', p.category_id,
      'is_featured', p.is_featured, 'promo_price', p.promo_price,
      'promo_start_at', p.promo_start_at, 'promo_end_at', p.promo_end_at,
      'compare_at_price', p.compare_at_price)
    into v_product
    from public.marketplace_products p where p.id = p_product_id;
  end if;
  return jsonb_build_object(
    'feature_enabled', true, 'role', v_role, 'currency', v_currency,
    'product', v_product,
    'categories', v_cats,
    'groups', case when p_product_id is null then '[]'::jsonb
                   else public.marketplace_product_editor_groups_json(p_product_id) end,
    'recommended_ids', case when p_product_id is null then '[]'::jsonb else coalesce((
      select jsonb_agg(x.recommended_product_id order by x.sort_order)
      from public.marketplace_product_cross_sells x where x.product_id = p_product_id), '[]'::jsonb) end,
    'other_products', coalesce((
      select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.name) order by p.name)
      from public.marketplace_products p
      where p.merchant_id = p_merchant_id and p.id is distinct from p_product_id), '[]'::jsonb));
end $$;
revoke all on function public.marketplace_product_editor_get(uuid, uuid, text) from public, anon;
grant execute on function public.marketplace_product_editor_get(uuid, uuid, text) to authenticated;

-- 4. Guardar información + precio + descuento + Recomendado. Función NUEVA (la firma de
--    marketplace_merchant_upsert_product no cambia). Con p_product_id nulo crea el producto.
create or replace function public.marketplace_product_editor_save(
  p_merchant_id uuid, p_product_id uuid, p_category_id uuid, p_name text,
  p_description text, p_price numeric, p_active boolean, p_image_url text,
  p_is_featured boolean, p_promo_price numeric, p_promo_start_at timestamptz,
  p_promo_end_at timestamptz, p_channel text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_currency text;
  v_res jsonb;
  v_id uuid;
begin
  perform public.marketplace_product_editor_require(p_merchant_id, p_channel);
  select z.currency_code into v_currency
  from public.marketplace_merchants m join public.service_zones z on z.id = m.zone_id
  where m.id = p_merchant_id;
  if p_promo_price is not null then
    if p_promo_price < 0 or p_promo_price >= p_price
       or (v_currency = 'CLP' and mod(p_promo_price, 1) <> 0) then
      raise exception 'Precio con descuento inválido';
    end if;
    if p_promo_start_at is not null and p_promo_end_at is not null
       and p_promo_end_at <= p_promo_start_at then
      raise exception 'La fecha final del descuento debe ser posterior a la inicial';
    end if;
  end if;
  v_res := public.marketplace_merchant_upsert_product_v2(
    p_merchant_id, p_product_id, p_category_id, p_name, p_description, p_price,
    p_active, p_image_url, p_channel);
  v_id := (v_res->>'id')::uuid;
  update public.marketplace_products set
    is_featured = coalesce(p_is_featured, false),
    promo_price = p_promo_price,
    promo_start_at = case when p_promo_price is null then null else p_promo_start_at end,
    promo_end_at = case when p_promo_price is null then null else p_promo_end_at end,
    compare_at_price = case when p_promo_price is null then null else p_price end,
    updated_at = now()
  where id = v_id and merchant_id = p_merchant_id;
  return v_res;
end $$;
revoke all on function public.marketplace_product_editor_save(
  uuid, uuid, uuid, text, text, numeric, boolean, text, boolean, numeric, timestamptz, timestamptz, text
) from public, anon;
grant execute on function public.marketplace_product_editor_save(
  uuid, uuid, uuid, text, text, numeric, boolean, text, boolean, numeric, timestamptz, timestamptz, text
) to authenticated;

-- 5. Grupo de opciones (con sus opciones en una sola operación).
--    p_options = [{id?, name, price_delta, active}]; null = no tocar opciones.
--    Las opciones que no vienen en la lista se borran (el historial guarda copia en jsonb).
create or replace function public.marketplace_product_editor_group_upsert(
  p_merchant_id uuid, p_product_id uuid, p_group_id uuid, p_name text,
  p_required boolean, p_min integer, p_max integer, p_free integer,
  p_active boolean, p_options jsonb, p_channel text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_currency text;
  v_group_id uuid;
  v_min integer;
  v_max integer;
  v_free integer;
  v_opt jsonb;
  v_opt_id uuid;
  v_order integer := 10;
  v_kept uuid[] := '{}';
  v_active_opts integer := 0;
  v_delta numeric;
begin
  perform public.marketplace_product_editor_require(p_merchant_id, p_channel);
  perform public.marketplace_product_editor_check_product(p_merchant_id, p_product_id);
  select z.currency_code into v_currency
  from public.marketplace_merchants m join public.service_zones z on z.id = m.zone_id
  where m.id = p_merchant_id;
  if length(trim(coalesce(p_name, ''))) not between 1 and 60 then
    raise exception 'Nombre del grupo inválido';
  end if;
  v_max := greatest(coalesce(p_max, 1), 1);
  v_min := greatest(coalesce(p_min, 0), 0);
  if coalesce(p_required, false) then v_min := greatest(v_min, 1); end if;
  if v_min > v_max then raise exception 'El mínimo no puede superar al máximo'; end if;
  v_free := least(greatest(coalesce(p_free, 0), 0), v_max);

  if p_group_id is not null then
    if public.marketplace_product_editor_group_product(p_merchant_id, p_group_id) <> p_product_id then
      raise exception 'Grupo no encontrado';
    end if;
    update public.marketplace_product_modifier_groups set
      name = trim(p_name), required = coalesce(p_required, false),
      min_select = v_min, max_select = v_max, free_select = v_free,
      active = coalesce(p_active, true), updated_at = now()
    where id = p_group_id;
    v_group_id := p_group_id;
  else
    insert into public.marketplace_product_modifier_groups(
      product_id, name, required, min_select, max_select, free_select, active, sort_order)
    values (p_product_id, trim(p_name), coalesce(p_required, false), v_min, v_max, v_free,
      coalesce(p_active, true),
      coalesce((select max(sort_order) + 10 from public.marketplace_product_modifier_groups
                where product_id = p_product_id), 10))
    returning id into v_group_id;
  end if;

  if p_options is not null then
    if jsonb_typeof(p_options) <> 'array' or jsonb_array_length(p_options) > 60 then
      raise exception 'Opciones inválidas';
    end if;
    for v_opt in select value from jsonb_array_elements(p_options) loop
      if length(trim(coalesce(v_opt->>'name', ''))) not between 1 and 60 then
        raise exception 'Nombre de opción inválido';
      end if;
      v_delta := coalesce(nullif(v_opt->>'price_delta', '')::numeric, 0);
      if v_delta < 0 or v_delta > 10000000
         or (v_currency = 'CLP' and mod(v_delta, 1) <> 0) then
        raise exception 'Precio extra inválido';
      end if;
      v_opt_id := nullif(v_opt->>'id', '')::uuid;
      if v_opt_id is not null and not exists (
          select 1 from public.marketplace_product_modifiers o
          where o.id = v_opt_id and o.group_id = v_group_id) then
        raise exception 'Opción no encontrada';
      end if;
      if v_opt_id is null then
        insert into public.marketplace_product_modifiers(group_id, name, price_delta, active, sort_order)
        values (v_group_id, trim(v_opt->>'name'), v_delta,
          coalesce((v_opt->>'active')::boolean, true), v_order)
        returning id into v_opt_id;
      else
        update public.marketplace_product_modifiers set
          name = trim(v_opt->>'name'), price_delta = v_delta,
          active = coalesce((v_opt->>'active')::boolean, true),
          sort_order = v_order, updated_at = now()
        where id = v_opt_id;
      end if;
      if coalesce((v_opt->>'active')::boolean, true) then v_active_opts := v_active_opts + 1; end if;
      v_kept := v_kept || v_opt_id;
      v_order := v_order + 10;
    end loop;
    delete from public.marketplace_product_modifiers
    where group_id = v_group_id and not (id = any(v_kept));
    if coalesce(p_active, true) and v_active_opts < v_min then
      raise exception 'El grupo exige más opciones disponibles de las que tiene';
    end if;
  end if;

  return jsonb_build_object('group_id', v_group_id,
    'groups', public.marketplace_product_editor_groups_json(p_product_id));
end $$;
revoke all on function public.marketplace_product_editor_group_upsert(
  uuid, uuid, uuid, text, boolean, integer, integer, integer, boolean, jsonb, text
) from public, anon;
grant execute on function public.marketplace_product_editor_group_upsert(
  uuid, uuid, uuid, text, boolean, integer, integer, integer, boolean, jsonb, text
) to authenticated;

create or replace function public.marketplace_product_editor_group_delete(
  p_merchant_id uuid, p_group_id uuid, p_channel text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_product uuid;
begin
  perform public.marketplace_product_editor_require(p_merchant_id, p_channel);
  v_product := public.marketplace_product_editor_group_product(p_merchant_id, p_group_id);
  delete from public.marketplace_product_modifier_groups where id = p_group_id;
  return jsonb_build_object('groups', public.marketplace_product_editor_groups_json(v_product));
end $$;
revoke all on function public.marketplace_product_editor_group_delete(uuid, uuid, text) from public, anon;
grant execute on function public.marketplace_product_editor_group_delete(uuid, uuid, text) to authenticated;

-- 6. Opción suelta: precio extra / Agotado sin abrir el grupo entero.
create or replace function public.marketplace_product_editor_option_upsert(
  p_merchant_id uuid, p_group_id uuid, p_option_id uuid, p_name text,
  p_price_delta numeric, p_active boolean, p_channel text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_product uuid;
  v_currency text;
begin
  perform public.marketplace_product_editor_require(p_merchant_id, p_channel);
  v_product := public.marketplace_product_editor_group_product(p_merchant_id, p_group_id);
  select z.currency_code into v_currency
  from public.marketplace_merchants m join public.service_zones z on z.id = m.zone_id
  where m.id = p_merchant_id;
  if length(trim(coalesce(p_name, ''))) not between 1 and 60 then
    raise exception 'Nombre de opción inválido';
  end if;
  if p_price_delta is null or p_price_delta < 0 or p_price_delta > 10000000
     or (v_currency = 'CLP' and mod(p_price_delta, 1) <> 0) then
    raise exception 'Precio extra inválido';
  end if;
  if p_option_id is null then
    insert into public.marketplace_product_modifiers(group_id, name, price_delta, active, sort_order)
    values (p_group_id, trim(p_name), p_price_delta, coalesce(p_active, true),
      coalesce((select max(sort_order) + 10 from public.marketplace_product_modifiers
                where group_id = p_group_id), 10));
  else
    update public.marketplace_product_modifiers set
      name = trim(p_name), price_delta = p_price_delta,
      active = coalesce(p_active, true), updated_at = now()
    where id = p_option_id and group_id = p_group_id;
    if not found then raise exception 'Opción no encontrada'; end if;
  end if;
  return jsonb_build_object('groups', public.marketplace_product_editor_groups_json(v_product));
end $$;
revoke all on function public.marketplace_product_editor_option_upsert(
  uuid, uuid, uuid, text, numeric, boolean, text) from public, anon;
grant execute on function public.marketplace_product_editor_option_upsert(
  uuid, uuid, uuid, text, numeric, boolean, text) to authenticated;

create or replace function public.marketplace_product_editor_option_delete(
  p_merchant_id uuid, p_group_id uuid, p_option_id uuid, p_channel text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_product uuid;
begin
  perform public.marketplace_product_editor_require(p_merchant_id, p_channel);
  v_product := public.marketplace_product_editor_group_product(p_merchant_id, p_group_id);
  delete from public.marketplace_product_modifiers where id = p_option_id and group_id = p_group_id;
  return jsonb_build_object('groups', public.marketplace_product_editor_groups_json(v_product));
end $$;
revoke all on function public.marketplace_product_editor_option_delete(uuid, uuid, uuid, text) from public, anon;
grant execute on function public.marketplace_product_editor_option_delete(uuid, uuid, uuid, text) to authenticated;

-- 7. Reordenar grupos del producto (el orden del arreglo es el orden final).
create or replace function public.marketplace_product_editor_groups_reorder(
  p_merchant_id uuid, p_product_id uuid, p_group_ids uuid[], p_channel text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_id uuid;
  v_order integer := 10;
begin
  perform public.marketplace_product_editor_require(p_merchant_id, p_channel);
  perform public.marketplace_product_editor_check_product(p_merchant_id, p_product_id);
  foreach v_id in array coalesce(p_group_ids, '{}'::uuid[]) loop
    update public.marketplace_product_modifier_groups set sort_order = v_order, updated_at = now()
    where id = v_id and product_id = p_product_id;
    if not found then raise exception 'Grupo no encontrado'; end if;
    v_order := v_order + 10;
  end loop;
  return jsonb_build_object('groups', public.marketplace_product_editor_groups_json(p_product_id));
end $$;
revoke all on function public.marketplace_product_editor_groups_reorder(uuid, uuid, uuid[], text) from public, anon;
grant execute on function public.marketplace_product_editor_groups_reorder(uuid, uuid, uuid[], text) to authenticated;

-- 8. «Recomendar con este producto»: solo productos del mismo local.
create or replace function public.marketplace_product_editor_set_recommended(
  p_merchant_id uuid, p_product_id uuid, p_recommended_ids uuid[], p_channel text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_id uuid;
  v_sort integer := 10;
begin
  perform public.marketplace_product_editor_require(p_merchant_id, p_channel);
  perform public.marketplace_product_editor_check_product(p_merchant_id, p_product_id);
  delete from public.marketplace_product_cross_sells where product_id = p_product_id;
  foreach v_id in array coalesce(p_recommended_ids, '{}'::uuid[]) loop
    if v_id = p_product_id then continue; end if;
    if not exists (select 1 from public.marketplace_products p
        where p.id = v_id and p.merchant_id = p_merchant_id and p.active) then
      raise exception 'Producto recomendado inválido';
    end if;
    insert into public.marketplace_product_cross_sells(product_id, recommended_product_id, sort_order)
    values (p_product_id, v_id, v_sort) on conflict do nothing;
    v_sort := v_sort + 10;
  end loop;
  return jsonb_build_object('recommended_ids', coalesce((
    select jsonb_agg(x.recommended_product_id order by x.sort_order)
    from public.marketplace_product_cross_sells x where x.product_id = p_product_id), '[]'::jsonb));
end $$;
revoke all on function public.marketplace_product_editor_set_recommended(uuid, uuid, uuid[], text) from public, anon;
grant execute on function public.marketplace_product_editor_set_recommended(uuid, uuid, uuid[], text) to authenticated;

-- 9. Cliente: ¿alguno de estos productos exige elegir opciones? (para el checkout antiguo,
--    que no sabe enviar opciones). Solo devuelve un booleano.
create or replace function public.marketplace_products_require_options(p_product_ids uuid[])
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select exists (
    select 1 from public.marketplace_product_modifier_groups g
    where g.product_id = any(coalesce(p_product_ids, '{}'::uuid[]))
      and g.active and (g.required or g.min_select > 0)
      and exists (select 1 from public.marketplace_product_modifiers o
                  where o.group_id = g.id and o.active));
$$;
revoke all on function public.marketplace_products_require_options(uuid[]) from public, anon;
grant execute on function public.marketplace_products_require_options(uuid[]) to authenticated;
