-- Market · cambios de estado en tiempo real (pedido del propietario, 2026-12-19).
-- Tabla mínima de avisos: solo ids y un contador. Cada cambio del pedido o
-- mensaje nuevo sube el contador; la app escucha esta tabla por Realtime y
-- vuelve a pedir el detalle por la RPC de siempre (que aplica los permisos).
-- No expone montos, datos bancarios ni comprobantes.

create table if not exists public.marketplace_order_live (
  order_id uuid primary key references public.marketplace_orders(id) on delete cascade,
  customer_id uuid,
  merchant_id uuid,
  version bigint not null default 0,
  updated_at timestamptz not null default now()
);

create index if not exists marketplace_order_live_merchant_idx
  on public.marketplace_order_live(merchant_id);
create index if not exists marketplace_order_live_customer_idx
  on public.marketplace_order_live(customer_id);

alter table public.marketplace_order_live enable row level security;

drop policy if exists marketplace_order_live_read on public.marketplace_order_live;
create policy marketplace_order_live_read on public.marketplace_order_live
  for select to authenticated
  using (
    customer_id = (select auth.uid())
    or exists (
      select 1 from public.marketplace_merchant_users mu
      where mu.merchant_id = marketplace_order_live.merchant_id
        and mu.user_id = (select auth.uid())
        and mu.active
    )
  );

revoke all on public.marketplace_order_live from anon, public;
grant select on public.marketplace_order_live to authenticated;

create or replace function public.marketplace_order_live_touch(p_order_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.marketplace_order_live(order_id, customer_id, merchant_id, version, updated_at)
  select o.id, o.customer_id, o.merchant_id, 1, now()
  from public.marketplace_orders o where o.id = p_order_id
  on conflict (order_id) do update
    set version = public.marketplace_order_live.version + 1,
        customer_id = excluded.customer_id,
        merchant_id = excluded.merchant_id,
        updated_at = now();
end;
$$;

revoke all on function public.marketplace_order_live_touch(uuid) from public, anon, authenticated;

create or replace function public.marketplace_order_live_from_order()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.marketplace_order_live_touch(new.id);
  return null;
end;
$$;

create or replace function public.marketplace_order_live_from_message()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  perform public.marketplace_order_live_touch(new.order_id);
  return null;
end;
$$;

revoke all on function public.marketplace_order_live_from_order() from public, anon, authenticated;
revoke all on function public.marketplace_order_live_from_message() from public, anon, authenticated;

drop trigger if exists zz_marketplace_order_live on public.marketplace_orders;
create trigger zz_marketplace_order_live
  after insert or update on public.marketplace_orders
  for each row execute function public.marketplace_order_live_from_order();

drop trigger if exists zz_marketplace_order_live on public.marketplace_order_messages;
create trigger zz_marketplace_order_live
  after insert on public.marketplace_order_messages
  for each row execute function public.marketplace_order_live_from_message();

do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime' and schemaname = 'public'
      and tablename = 'marketplace_order_live'
  ) then
    alter publication supabase_realtime add table public.marketplace_order_live;
  end if;
end $$;
