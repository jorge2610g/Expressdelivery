-- Menú propio de cada local (propietario, 2026-12-23): https://expressviajes.online/local/<nombre>.
-- Es la misma app mostrando un solo local: el menú se ve sin sesión y para pedir hay que entrar.
-- El pedido, el pago y la asignación automática del repartidor no cambian.

alter table public.marketplace_merchants add column if not exists share_slug text;

create or replace function public.marketplace_store_slug_v1(p_name text, p_id uuid)
returns text
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
  v_base text := trim(both '-' from regexp_replace(
    translate(lower(coalesce(p_name,'')),'áàäâãéèëêíìïîóòöôõúùüûñç','aaaaaeeeeiiiiooooouuuunc'),
    '[^a-z0-9]+','-','g'));
  v_slug text;
  v_n integer := 1;
begin
  v_base := trim(both '-' from left(v_base,48));
  if v_base = '' then v_base := 'local'; end if;
  v_slug := v_base;
  while exists (
    select 1 from public.marketplace_merchants m where m.share_slug = v_slug and m.id <> p_id
  ) loop
    v_n := v_n + 1;
    v_slug := v_base || '-' || v_n;
  end loop;
  return v_slug;
end $$;
revoke all on function public.marketplace_store_slug_v1(text, uuid) from public, anon, authenticated;

-- El enlace se fija una vez: cambiar el nombre del local no rompe los enlaces y QR ya repartidos.
do $$
declare r record;
begin
  for r in select id, name from public.marketplace_merchants where share_slug is null
           order by (active and production_visible) desc, sort_order, name, id loop
    update public.marketplace_merchants
      set share_slug = public.marketplace_store_slug_v1(r.name, r.id) where id = r.id;
  end loop;
end $$;
create unique index if not exists marketplace_merchants_share_slug_key
  on public.marketplace_merchants (share_slug);

create or replace function public.marketplace_merchant_share_slug_v1()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if new.share_slug is null then
    new.share_slug := public.marketplace_store_slug_v1(new.name, new.id);
  end if;
  return new;
end $$;
revoke all on function public.marketplace_merchant_share_slug_v1() from public, anon, authenticated;
drop trigger if exists aa_marketplace_merchant_share_slug on public.marketplace_merchants;
create trigger aa_marketplace_merchant_share_slug before insert on public.marketplace_merchants
  for each row execute function public.marketplace_merchant_share_slug_v1();

-- ¿El local se muestra hoy a los clientes de ese entorno? Mismas reglas que la app.
create or replace function public.marketplace_store_open_v1(p_merchant_id uuid, p_channel text)
returns boolean
language sql
stable
security definer
set search_path to 'public'
as $$
  select exists (
    select 1
    from public.marketplace_merchants m
    join public.service_zones z on z.id = m.zone_id and z.active
    join public.marketplace_zone_settings mz on mz.zone_id = z.id
    join public.marketplace_settings s on s.id = true
    where m.id = p_merchant_id and m.active
      and case when p_channel = 'preview'
        then m.preview_visible and mz.preview_enabled and s.preview_enabled
          and (z.passenger_landing_order_preview is null or z.passenger_landing_order_preview ? 'market')
        else m.production_visible and mz.production_enabled and s.production_enabled
          and (z.passenger_landing_order is null or z.passenger_landing_order ? 'market') end
      and public.zone_market_modules_state_v1(z.id, p_channel)
        ->> (case when m.category_key = 'markets' then 'markets' else 'restaurants' end) = 'active'
  )
$$;
revoke all on function public.marketplace_store_open_v1(uuid, text) from public, anon, authenticated;

-- Enlace -> local. El entorno lo decide la cuenta; sin sesión, Producción. Null = no disponible.
create or replace function public.marketplace_store_by_slug_v1(p_slug text)
returns jsonb
language sql
stable
security definer
set search_path to 'public'
as $$
  select jsonb_build_object(
    'id', m.id, 'name', m.name, 'zone_id', m.zone_id, 'category_key', m.category_key,
    'image_url', m.image_url, 'cover_image_url', m.cover_image_url,
    'country_code', z.country_code, 'currency_code', z.currency_code
  )
  from public.marketplace_merchants m
  join public.service_zones z on z.id = m.zone_id
  where m.share_slug = lower(trim(p_slug))
    and public.marketplace_store_open_v1(m.id, coalesce(
      (select b.environment from public.account_runtime_bindings b where b.user_id = auth.uid()),
      'production'))
$$;
revoke all on function public.marketplace_store_by_slug_v1(text) from public;
grant execute on function public.marketplace_store_by_slug_v1(text) to anon, authenticated;

-- «Compartir mi menú» del panel del local.
create or replace function public.marketplace_merchant_store_link_v1(p_merchant_id uuid, p_channel text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
begin
  perform public.marketplace_portal_role(p_merchant_id, p_channel);
  return (
    select jsonb_build_object('slug', m.share_slug, 'name', m.name,
      'open', public.marketplace_store_open_v1(m.id, p_channel))
    from public.marketplace_merchants m where m.id = p_merchant_id);
end $$;
revoke all on function public.marketplace_merchant_store_link_v1(uuid, text) from public, anon;
grant execute on function public.marketplace_merchant_store_link_v1(uuid, text) to authenticated;

-- Menú y producto: solo cambia el control de acceso, sobre la definición vigente. Con sesión
-- responden igual que antes; sin sesión, solo locales publicados en Producción.
do $mig$
declare
  r record;
  v_def text;
  v_old constant text := $o$  if v_uid is null or not public.is_account_active() then
    raise exception 'No autorizado';
  end if;
$o$;
begin
  for r in select * from (values
    ('public.marketplace_merchant_detail_v2(uuid,text)', 'p_merchant_id'),
    ('public.marketplace_product_detail_v2(uuid,text)',
      '(select p.merchant_id from public.marketplace_products p where p.id=p_product_id)')
  ) as x(fn, merchant) loop
    v_def := pg_get_functiondef(r.fn::regprocedure);
    if position('marketplace_store_open_v1' in v_def) > 0 then continue; end if;
    if (length(v_def) - length(replace(v_def, v_old, ''))) <> length(v_old) then
      raise exception '%: no se encontró el control de acceso esperado', r.fn;
    end if;
    execute replace(v_def, v_old, format($n$  if v_uid is null then
    v_preview:=false;
    if public.marketplace_store_open_v1(%s,'production') is not true then
      raise exception 'Comercio no disponible';
    end if;
  elsif not public.is_account_active() then
    raise exception 'No autorizado';
  end if;
$n$, r.merchant));
  end loop;
end $mig$;

grant execute on function public.marketplace_merchant_detail_v2(uuid, text) to anon;
grant execute on function public.marketplace_product_detail_v2(uuid, text) to anon;
