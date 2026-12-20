-- Market · local cerrado en vivo (2026-12-20).
-- El interruptor Abierto/Cerrado del local (marketplace_merchants.open_override:
-- nulo o true = abierto, false = cerrado) ahora se respeta:
--   1. El servidor rechaza cotizar y crear pedidos a un local cerrado.
--   2. La lista por categoría devuelve open_override (como ya hacen home y detalle).
--   3. Tabla espejo marketplace_merchant_live para avisar al cliente en tiempo real.
-- Sin interruptor: es un ajuste menor de comportamiento.

-- 1. Cotización: rechazar si el local está cerrado. Cotizar v1/v2 y crear v1/v2
-- pasan todas por marketplace_compute_quote. Se parchea la definición viva
-- (pg_get_functiondef), es idempotente y falla si el texto no coincide.
do $patch$
declare d text; patched text;
begin
  d := pg_get_functiondef('public.marketplace_compute_quote'::regproc);
  if position('El local está cerrado por el momento' in d) > 0 then return; end if;
  patched := regexp_replace(
    d,
    '(where\s+id\s*=\s*p_merchant_id\s+and\s+active\s*=\s*true;\s*if\s+not\s+found\s+then\s+raise\s+exception\s+''Comercio no disponible'';\s*end\s+if;)',
    E'\\1\n  if v_merchant.open_override is false then raise exception ''El local está cerrado por el momento. Puedes ver el menú, pero no recibe pedidos ahora.''; end if;'
  );
  if patched = d then raise exception 'No se pudo añadir la validación de local cerrado a la cotización'; end if;
  execute patched;
end $patch$;

-- 2. Lista por categoría: cada local incluye open_override.
do $patch$
declare d text; patched text;
begin
  d := pg_get_functiondef('public.marketplace_category_feed_v2'::regproc);
  if position('m.open_override' in d) > 0 then return; end if;
  patched := regexp_replace(
    d,
    '(m\.is_sponsored,\s*m\.tags,)(\s*z\.currency_code)',
    E'\\1m.open_override,\\2'
  );
  if patched = d then raise exception 'No se pudo añadir open_override a la lista por categoría'; end if;
  execute patched;
end $patch$;

-- 2b. Detalle de producto: devuelve merchant_open_override (alias m = marketplace_merchants).
do $patch$
declare d text; patched text;
begin
  d := pg_get_functiondef('public.marketplace_product_detail_v2'::regproc);
  if position('merchant_open_override' in d) > 0 then return; end if;
  patched := regexp_replace(
    d,
    '(''zone_key'',\s*z\.zone_key)(\s*\)\s*into\s+v_product)',
    E'\\1,''merchant_open_override'',m.open_override\\2'
  );
  if patched = d then raise exception 'No se pudo añadir merchant_open_override al detalle de producto'; end if;
  execute patched;
end $patch$;

-- 3. Tabla espejo para Realtime. marketplace_merchants no tiene política de
-- lectura (RLS) ni está en la publicación; esta tabla solo expone si el local
-- está abierto, dato que cualquier cliente autenticado ya ve en la lista.
create table if not exists public.marketplace_merchant_live (
  merchant_id uuid primary key references public.marketplace_merchants(id) on delete cascade,
  zone_id uuid,
  is_open boolean not null default true,
  updated_at timestamptz not null default now()
);

alter table public.marketplace_merchant_live enable row level security;

drop policy if exists marketplace_merchant_live_read on public.marketplace_merchant_live;
-- using (true): solo contiene id del local, zona y si está abierto; nada sensible.
create policy marketplace_merchant_live_read on public.marketplace_merchant_live
  for select to authenticated
  using (true);

revoke all on public.marketplace_merchant_live from public, anon, authenticated;
grant select on public.marketplace_merchant_live to authenticated;

create or replace function public.marketplace_merchant_live_sync()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  begin
    insert into public.marketplace_merchant_live as l (merchant_id, zone_id, is_open, updated_at)
    values (new.id, new.zone_id, (coalesce(new.open_override, true) and new.active), now())
    on conflict (merchant_id) do update
      set zone_id = excluded.zone_id,
          is_open = excluded.is_open,
          updated_at = now();
  exception when others then
    -- el aviso en vivo nunca debe romper el cambio del local, pero deja rastro
    raise warning 'marketplace_merchant_live: %', sqlerrm;
  end;
  return new;
end;
$$;

revoke all on function public.marketplace_merchant_live_sync() from public, anon, authenticated;

drop trigger if exists zz_marketplace_merchant_live on public.marketplace_merchants;
create trigger zz_marketplace_merchant_live
  after insert or update of open_override, active, zone_id on public.marketplace_merchants
  for each row execute function public.marketplace_merchant_live_sync();

-- Relleno inicial.
insert into public.marketplace_merchant_live (merchant_id, zone_id, is_open)
select m.id, m.zone_id, (coalesce(m.open_override, true) and m.active)
from public.marketplace_merchants m
on conflict (merchant_id) do update
  set zone_id = excluded.zone_id, is_open = excluded.is_open, updated_at = now();

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'marketplace_merchant_live'
  ) then
    alter publication supabase_realtime add table public.marketplace_merchant_live;
  end if;
end $$;
