-- Código de entrega que el repartidor pide al cliente (2026-12-19).
-- Antes: el cliente veía «Código de entrega», pero cada vez que lo abría se
-- generaba un código nuevo, y el botón «Entregar pedido» del repartidor nunca lo
-- revisaba (advance_delivery marcaba el pedido entregado sin código).
-- Ahora:
--   1. El código de entrega es fijo por pedido: la primera vez se crea y después
--      el cliente ve siempre el mismo. Se guarda en una tabla sin acceso directo;
--      solo la lee marketplace_issue_order_code para el cliente del pedido.
--   2. RPC nueva marketplace_driver_deliver_with_code_v1: el repartidor asignado
--      escribe el código; si coincide, el pedido queda entregado (y verificado).
--      Si no coincide devuelve ok=false sin entregar. Tras 5 códigos incorrectos
--      en 15 minutos hay que esperar.
--   3. advance_delivery no cambia: los teléfonos con la versión 205 siguen
--      entregando como antes hasta que salga la 206.

-- 1. Códigos guardados (sin políticas: solo funciones security definer).
create table if not exists public.marketplace_order_delivery_codes (
  order_id uuid primary key references public.marketplace_orders(id) on delete cascade,
  code text not null,
  wrong_attempts integer not null default 0,
  last_wrong_at timestamptz,
  created_at timestamptz not null default now()
);
alter table public.marketplace_order_delivery_codes enable row level security;
revoke all on public.marketplace_order_delivery_codes from public, anon, authenticated;

-- 2. El cliente ve siempre el mismo código de entrega.
create or replace function public.marketplace_issue_order_code(p_order_id uuid, p_kind text)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid:=auth.uid();
  v_order public.marketplace_orders%rowtype;
  v_bytes bytea:=extensions.gen_random_bytes(4);
  v_number bigint;
  v_code text;
  v_hash text;
  v_kind text:=lower(trim(coalesce(p_kind,'')));
  v_authorized boolean:=false;
  v_saved text;
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
  select * into v_order from public.marketplace_orders where id=p_order_id for update;
  if not found then raise exception 'Pedido no encontrado'; end if;

  if v_kind='delivery' then
    v_authorized:=v_order.customer_id=v_uid;
  elsif v_kind='pickup' then
    v_authorized:=exists(
      select 1 from public.marketplace_merchant_users mu
      where mu.merchant_id=v_order.merchant_id and mu.user_id=v_uid
    );
  else
    raise exception 'Tipo de código no válido';
  end if;

  if not v_authorized then raise exception 'No autorizado'; end if;

  -- Código de entrega ya creado: se devuelve el mismo.
  if v_kind='delivery' then
    select c.code into v_saved
    from public.marketplace_order_delivery_codes c
    where c.order_id=p_order_id;
    if v_saved is not null
      and v_order.delivery_code_hash=encode(extensions.digest(v_saved,'sha256'),'hex') then
      return jsonb_build_object('kind',v_kind,'code',v_saved,'order_id',p_order_id);
    end if;
  end if;

  v_number:=(
    get_byte(v_bytes,0)::bigint*16777216
    +get_byte(v_bytes,1)::bigint*65536
    +get_byte(v_bytes,2)::bigint*256
    +get_byte(v_bytes,3)::bigint
  )%1000000;
  v_code:=lpad(v_number::text,6,'0');
  v_hash:=encode(extensions.digest(v_code,'sha256'),'hex');

  if v_kind='pickup' then
    update public.marketplace_orders set pickup_code_hash=v_hash,updated_at=now()
    where id=p_order_id;
  else
    update public.marketplace_orders set delivery_code_hash=v_hash,updated_at=now()
    where id=p_order_id;
    insert into public.marketplace_order_delivery_codes(order_id,code)
    values(p_order_id,v_code)
    on conflict(order_id) do update
      set code=excluded.code,wrong_attempts=0,last_wrong_at=null,created_at=now();
  end if;

  return jsonb_build_object('kind',v_kind,'code',v_code,'order_id',p_order_id);
end;
$function$;

-- 3. El repartidor entrega con el código del cliente.
create or replace function public.marketplace_driver_deliver_with_code_v1(
  p_delivery_id uuid,
  p_code text,
  p_channel text default 'production'
)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  v_uid uuid:=auth.uid();
  v_channel text:=public.normalize_runtime_channel(p_channel);
  v_delivery public.delivery_requests%rowtype;
  v_order public.marketplace_orders%rowtype;
  v_code text:=regexp_replace(coalesce(p_code,''),'\D','','g');
  v_attempts integer;
  v_last timestamptz;
begin
  if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;

  select * into v_delivery from public.delivery_requests
  where id=p_delivery_id and channel=v_channel
  for update;
  if not found then raise exception 'Delivery fuera del entorno seleccionado'; end if;
  if v_delivery.courier_id is distinct from v_uid then raise exception 'No autorizado'; end if;
  if v_delivery.marketplace_order_id is null then
    raise exception 'Este delivery no es un pedido de restaurante';
  end if;
  if v_delivery.status not in ('picked_up','in_transit') then
    raise exception 'Primero marca el pedido como recogido';
  end if;

  select * into v_order from public.marketplace_orders
  where id=v_delivery.marketplace_order_id
  for update;
  if not found then raise exception 'Pedido no encontrado'; end if;

  if v_order.delivery_code_hash is null then
    return jsonb_build_object('ok',false,'reason','no_code');
  end if;

  select c.wrong_attempts,c.last_wrong_at into v_attempts,v_last
  from public.marketplace_order_delivery_codes c
  where c.order_id=v_order.id;
  if coalesce(v_attempts,0)>=5 and v_last>now()-interval '15 minutes' then
    return jsonb_build_object('ok',false,'reason','too_many');
  end if;

  if length(v_code)<>6
    or v_order.delivery_code_hash<>encode(extensions.digest(v_code,'sha256'),'hex') then
    insert into public.marketplace_order_delivery_codes as c(order_id,code,wrong_attempts,last_wrong_at)
    values(v_order.id,'',1,now())
    on conflict(order_id) do update
      set wrong_attempts=case
            when c.last_wrong_at is null or c.last_wrong_at<now()-interval '15 minutes' then 1
            else c.wrong_attempts+1
          end,
          last_wrong_at=now();
    return jsonb_build_object('ok',false,'reason','wrong_code');
  end if;

  perform set_config('app.runtime_channel',v_channel,true);
  if v_delivery.status='picked_up' then
    perform public.advance_delivery(p_delivery_id,'in_transit');
  end if;
  perform public.advance_delivery(p_delivery_id,'delivered');

  update public.marketplace_orders
  set delivery_verified_at=coalesce(delivery_verified_at,now()),updated_at=now()
  where id=v_order.id;
  update public.marketplace_order_delivery_codes
  set wrong_attempts=0,last_wrong_at=null
  where order_id=v_order.id;

  return jsonb_build_object('ok',true,'order_id',v_order.id,'delivery_id',p_delivery_id);
end;
$function$;

revoke all on function public.marketplace_driver_deliver_with_code_v1(uuid, text, text) from public, anon;
grant execute on function public.marketplace_driver_deliver_with_code_v1(uuid, text, text) to authenticated;
