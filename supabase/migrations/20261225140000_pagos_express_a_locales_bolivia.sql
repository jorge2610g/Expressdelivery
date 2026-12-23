-- Bolivia: Express recibe los pagos por QR y le paga a cada local. El corte se cierra los
-- lunes: lo cobrado por QR, menos la comisión de los pedidos en efectivo, menos lo que haya
-- quedado en contra. El local sube su QR y Express paga ahí y adjunta el comprobante.
-- Chile sigue igual (el local transfiere a Express).

create or replace function public.settlement_mode_v1(p_zone_id uuid)
returns text language sql stable security definer set search_path to 'public'
as $$
  select case when z.country_code='BO' then 'express_pays' else 'merchant_pays' end
  from public.service_zones z where z.id=p_zone_id
$$;
revoke all on function public.settlement_mode_v1(uuid) from public, anon, authenticated;

create table if not exists public.marketplace_merchant_payout_qr(
  merchant_id uuid primary key references public.marketplace_merchants(id) on delete cascade,
  path text not null,
  updated_at timestamptz not null default now(),
  updated_by uuid
);
create table if not exists public.marketplace_express_payouts(
  id uuid primary key default gen_random_uuid(),
  merchant_id uuid not null references public.marketplace_merchants(id),
  zone_id uuid not null references public.service_zones(id),
  channel text not null check (channel in ('preview','production')),
  week_start date not null,
  week_end date not null,
  currency_code text not null,
  collected numeric(14,2) not null default 0 check (collected>=0),
  commission numeric(14,2) not null default 0 check (commission>=0),
  carried_in numeric(14,2) not null default 0 check (carried_in<=0),
  amount numeric(14,2) not null default 0,
  status text not null default 'pending' check (status in ('pending','paid','carried')),
  carried_to uuid references public.marketplace_express_payouts(id),
  reference text,
  receipt_path text,
  paid_by uuid,
  paid_at timestamptz,
  created_at timestamptz not null default now(),
  unique(merchant_id,channel,week_start)
);
create index if not exists marketplace_express_payouts_scope
  on public.marketplace_express_payouts(zone_id,channel,week_start desc);
create table if not exists public.marketplace_express_payout_items(
  order_id uuid primary key references public.marketplace_orders(id),
  payout_id uuid not null references public.marketplace_express_payouts(id),
  to_merchant numeric(14,2) not null default 0,
  to_express numeric(14,2) not null default 0
);
create index if not exists marketplace_express_payout_items_payout
  on public.marketplace_express_payout_items(payout_id);
alter table public.marketplace_merchant_payout_qr enable row level security;
alter table public.marketplace_express_payouts enable row level security;
alter table public.marketplace_express_payout_items enable row level security;
revoke all on public.marketplace_merchant_payout_qr,public.marketplace_express_payouts,
  public.marketplace_express_payout_items from public, anon, authenticated;

-- Pedidos entregados que todavía no entraron en un corte.
create or replace function public.marketplace_express_open_orders_v1(p_channel text)
returns table(order_id uuid, merchant_id uuid, zone_id uuid, currency_code text,
  completed_at timestamptz, total numeric, payment_method text, to_merchant numeric, to_express numeric)
language sql stable security definer set search_path to 'public'
as $$
  select o.id,o.merchant_id,o.zone_id,z.currency_code,o.completed_at,o.total_amount,
    o.payment_method,f.express_owes_merchant,f.merchant_owes_express
  from public.marketplace_orders o
  join public.marketplace_order_financials f on f.order_id=o.id
  join public.service_zones z on z.id=o.zone_id
  where z.country_code='BO' and o.channel=p_channel and o.status='delivered'
    and o.completed_at is not null
    and (f.express_owes_merchant>0 or f.merchant_owes_express>0)
    and not exists(select 1 from public.marketplace_express_payout_items i where i.order_id=o.id)
    and not exists(select 1 from public.marketplace_weekly_cut_items c where c.order_id=o.id)
$$;
revoke all on function public.marketplace_express_open_orders_v1(text) from public, anon, authenticated;

create or replace function public.marketplace_generate_express_payouts_v1(p_now timestamptz default now())
returns integer language plpgsql security definer set search_path to 'public'
as $$
declare
  v_monday date:=date_trunc('week',p_now at time zone 'America/La_Paz')::date;
  v_cutoff timestamptz:=(v_monday::timestamp at time zone 'America/La_Paz');
  r record; v_id uuid; v_carry numeric; v_created integer:=0; v_channel text;
begin
  perform pg_advisory_xact_lock(hashtextextended('marketplace_express_payouts',0));
  foreach v_channel in array array['preview','production'] loop
    for r in
      select x.merchant_id,x.zone_id,x.currency_code,
        sum(x.to_merchant) as collected,sum(x.to_express) as commission
      from public.marketplace_express_open_orders_v1(v_channel) x
      where x.completed_at<v_cutoff
      group by 1,2,3
    loop
      v_id:=null;
      insert into public.marketplace_express_payouts(
        merchant_id,zone_id,channel,week_start,week_end,currency_code)
      values(r.merchant_id,r.zone_id,v_channel,v_monday-7,v_monday,r.currency_code)
      on conflict(merchant_id,channel,week_start) do nothing
      returning id into v_id;
      if v_id is null then continue; end if;
      insert into public.marketplace_express_payout_items(order_id,payout_id,to_merchant,to_express)
      select x.order_id,v_id,x.to_merchant,x.to_express
      from public.marketplace_express_open_orders_v1(v_channel) x
      where x.merchant_id=r.merchant_id and x.zone_id=r.zone_id and x.completed_at<v_cutoff;
      -- Lo que quedó en contra en cortes anteriores se descuenta aquí una sola vez.
      with prev as (
        update public.marketplace_express_payouts p set carried_to=v_id
        where p.merchant_id=r.merchant_id and p.channel=v_channel
          and p.status='carried' and p.carried_to is null and p.id<>v_id
        returning p.amount)
      select coalesce(sum(amount),0) into v_carry from prev;
      update public.marketplace_express_payouts p set
        collected=s.c, commission=s.e, carried_in=v_carry, amount=s.c-s.e+v_carry,
        status=case when s.c-s.e+v_carry>0 then 'pending' else 'carried' end
      from (select sum(to_merchant) c,sum(to_express) e
            from public.marketplace_express_payout_items where payout_id=v_id) s
      where p.id=v_id;
      v_created:=v_created+1;
    end loop;
  end loop;
  return v_created;
end $$;
revoke all on function public.marketplace_generate_express_payouts_v1(timestamptz) from public, anon, authenticated;

-- El corte de Chile deja fuera a Bolivia y el trabajo de los lunes hace los dos.
create or replace function public.marketplace_generate_closed_weekly_cuts()
returns integer
language plpgsql
security definer
set search_path to 'public'
as $function$
declare r record;v_cut uuid;v_created integer:=0;
begin
 for r in
  select o.merchant_id,o.zone_id,o.channel,
    date_trunc('week',o.completed_at at time zone 'UTC')::date as week_start,
    z.currency_code,sum(f.merchant_owes_express)::numeric(14,2) due
  from public.marketplace_orders o
  join public.marketplace_order_financials f on f.order_id=o.id
  join public.service_zones z on z.id=o.zone_id
  where o.status='delivered' and o.completed_at is not null
    and z.country_code is distinct from 'BO'
    and o.completed_at < date_trunc('week',now() at time zone 'UTC')
    and (o.collector='merchant' or (o.collector='driver' and o.express_commission_percent is not null)) and f.merchant_owes_express>0
    and not exists(select 1 from public.marketplace_weekly_cut_items ci
      where ci.order_id=o.id)
  group by o.merchant_id,o.zone_id,o.channel,week_start,z.currency_code
 loop
  perform pg_advisory_xact_lock(hashtextextended(
    r.merchant_id::text||r.channel||r.week_start::text,0));
  insert into public.marketplace_weekly_cuts(
    merchant_id,zone_id,channel,week_start,week_end,amount,currency_code
  ) values(r.merchant_id,r.zone_id,r.channel,r.week_start,
    r.week_start+7,r.due,r.currency_code)
  on conflict(merchant_id,channel,week_start) do nothing
  returning id into v_cut;
  if v_cut is null then continue; end if;
  insert into public.marketplace_weekly_cut_items(cut_id,order_id,express_due)
  select v_cut,o.id,f.merchant_owes_express
  from public.marketplace_orders o
  join public.marketplace_order_financials f on f.order_id=o.id
  where o.merchant_id=r.merchant_id and o.channel=r.channel
    and (o.collector='merchant' or (o.collector='driver' and o.express_commission_percent is not null)) and o.status='delivered'
    and o.completed_at>=r.week_start::timestamptz
    and o.completed_at<(r.week_start+7)::timestamptz
    and f.merchant_owes_express>0
    and not exists(select 1 from public.marketplace_weekly_cut_items ci
      where ci.order_id=o.id);
  update public.marketplace_weekly_cuts
   set amount=(select sum(express_due) from public.marketplace_weekly_cut_items
     where cut_id=v_cut),updated_at=now()
   where id=v_cut;
  v_created:=v_created+1;
 end loop;
 return v_created+public.marketplace_generate_express_payouts_v1();
end $function$;

create or replace function public.marketplace_express_payouts_json_v1(p_zone_id uuid, p_channel text, p_merchant_id uuid)
returns jsonb language sql stable security definer set search_path to 'public'
as $$
  select jsonb_build_object(
    'payouts',(select coalesce(jsonb_agg(jsonb_build_object(
        'id',p.id,'merchant_id',p.merchant_id,'merchant_name',m.name,
        'week_start',p.week_start,'week_end',p.week_end-1,'currency_code',p.currency_code,
        'collected',p.collected,'commission',p.commission,'carried_in',p.carried_in,
        'amount',p.amount,'status',p.status,'reference',p.reference,
        'receipt_path',p.receipt_path,'paid_at',p.paid_at,
        'orders',(select coalesce(jsonb_agg(jsonb_build_object('id',o.id,'at',o.completed_at,
            'total',o.total_amount,'payment_method',o.payment_method,
            'due',i.to_merchant-i.to_express) order by o.completed_at desc),'[]'::jsonb)
          from public.marketplace_express_payout_items i
          join public.marketplace_orders o on o.id=i.order_id where i.payout_id=p.id)
      ) order by p.week_start desc,m.name),'[]'::jsonb)
      from public.marketplace_express_payouts p
      join public.marketplace_merchants m on m.id=p.merchant_id
      where p.channel=p_channel and p.zone_id=p_zone_id
        and (p_merchant_id is null or p.merchant_id=p_merchant_id)),
    'open',(select coalesce(jsonb_agg(to_jsonb(x) order by x.merchant_name),'[]'::jsonb) from (
        select q.merchant_id,m.name as merchant_name,sum(q.to_merchant) as collected,
          sum(q.to_express) as commission,
          coalesce((select sum(c.amount) from public.marketplace_express_payouts c
            where c.merchant_id=q.merchant_id and c.channel=p_channel
              and c.status='carried' and c.carried_to is null),0) as carried_in,
          sum(q.to_merchant-q.to_express)
            +coalesce((select sum(c.amount) from public.marketplace_express_payouts c
              where c.merchant_id=q.merchant_id and c.channel=p_channel
                and c.status='carried' and c.carried_to is null),0) as amount,
          count(*) as orders
        from public.marketplace_express_open_orders_v1(p_channel) q
        join public.marketplace_merchants m on m.id=q.merchant_id
        where q.zone_id=p_zone_id and (p_merchant_id is null or q.merchant_id=p_merchant_id)
        group by q.merchant_id,m.name) x),
    'qr',(select coalesce(jsonb_object_agg(q.merchant_id,
        jsonb_build_object('path',q.path,'updated_at',q.updated_at)),'{}'::jsonb)
      from public.marketplace_merchant_payout_qr q
      join public.marketplace_merchants m on m.id=q.merchant_id
      where m.zone_id=p_zone_id and (p_merchant_id is null or q.merchant_id=p_merchant_id)))
$$;
revoke all on function public.marketplace_express_payouts_json_v1(uuid,text,uuid) from public, anon, authenticated;

create or replace function public.marketplace_merchant_settlement_v1(p_merchant_id uuid, p_channel text)
returns jsonb language plpgsql stable security definer set search_path to 'public'
as $$
declare v_role text:=public.marketplace_portal_role(p_merchant_id,p_channel); v_zone uuid; v_mode text;
begin
  select zone_id into v_zone from public.marketplace_merchants where id=p_merchant_id;
  v_mode:=public.settlement_mode_v1(v_zone);
  if v_mode is distinct from 'express_pays' then return jsonb_build_object('mode',v_mode); end if;
  return jsonb_build_object('mode',v_mode,'can_edit',v_role in ('owner','manager'),
      'currency',(select currency_code from public.service_zones where id=v_zone))
    ||public.marketplace_express_payouts_json_v1(v_zone,p_channel,p_merchant_id);
end $$;
revoke all on function public.marketplace_merchant_settlement_v1(uuid,text) from public, anon;
grant execute on function public.marketplace_merchant_settlement_v1(uuid,text) to authenticated;

-- Archivos: qr/<local>/… lo sube el local; pago/<corte>/… lo sube Express. Los dos los ven.
create or replace function public.marketplace_payout_file_access_v1(p_path text, p_write boolean)
returns boolean language plpgsql stable security definer set search_path to 'public'
as $$
declare v_kind text:=split_part(p_path,'/',1); v_id text:=split_part(p_path,'/',2);
  v_merchant uuid; v_zone uuid; v_channel text; v_access jsonb;
begin
  if auth.uid() is null
     or p_path !~ '^(qr|pago)/[0-9a-f-]{36}/[A-Za-z0-9_-]+[.](jpg|jpeg|png|webp)$' then return false; end if;
  if v_kind='qr' then
    select id,zone_id into v_merchant,v_zone from public.marketplace_merchants where id::text=v_id;
  else
    select merchant_id,zone_id,channel into v_merchant,v_zone,v_channel
    from public.marketplace_express_payouts where id::text=v_id;
  end if;
  if v_merchant is null then return false; end if;
  if (v_kind='qr' or not p_write) and exists(
      select 1 from public.marketplace_merchant_users mu
      join public.account_runtime_bindings b on b.user_id=mu.user_id
      where mu.merchant_id=v_merchant and mu.user_id=auth.uid() and mu.active
        and (v_channel is null or b.environment=v_channel)
        and (not p_write or mu.role in ('owner','manager'))) then return true; end if;
  if (v_kind='pago' or not p_write) and public.is_admin() then
    v_access:=public.admin_access_context();
    return (not p_write or v_access->>'role'='super_admin')
      and (v_channel is null or public.admin_environment_allowed(v_channel))
      and (v_access->>'zone_id' is null or (v_access->>'zone_id')::uuid=v_zone);
  end if;
  return false;
end $$;
revoke all on function public.marketplace_payout_file_access_v1(text,boolean) from public, anon;
grant execute on function public.marketplace_payout_file_access_v1(text,boolean) to authenticated;
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values('merchant-payouts','merchant-payouts',false,5242880,array['image/jpeg','image/png','image/webp'])
on conflict(id) do nothing;
create policy "merchant_payouts_read" on storage.objects for select to authenticated
  using (bucket_id='merchant-payouts' and public.marketplace_payout_file_access_v1(name,false));
create policy "merchant_payouts_upload" on storage.objects for insert to authenticated
  with check (bucket_id='merchant-payouts' and public.marketplace_payout_file_access_v1(name,true));

create or replace function public.marketplace_merchant_payout_qr_set_v1(p_merchant_id uuid, p_path text, p_channel text)
returns jsonb language plpgsql security definer set search_path to 'public'
as $$
begin
  if public.marketplace_portal_role(p_merchant_id,p_channel) not in ('owner','manager') then
    raise exception 'Solo el dueño o el encargado puede cambiar el QR';
  end if;
  if coalesce(p_path,'') not like 'qr/'||p_merchant_id::text||'/%'
     or not public.marketplace_payout_file_access_v1(p_path,true)
     or not exists(select 1 from storage.objects where bucket_id='merchant-payouts' and name=p_path) then
    raise exception 'La imagen del QR no se subió bien';
  end if;
  insert into public.marketplace_merchant_payout_qr(merchant_id,path,updated_by)
  values(p_merchant_id,p_path,auth.uid())
  on conflict(merchant_id) do update set path=excluded.path,updated_at=now(),updated_by=excluded.updated_by;
  return jsonb_build_object('path',p_path,'updated_at',now());
end $$;
revoke all on function public.marketplace_merchant_payout_qr_set_v1(uuid,text,text) from public, anon;
grant execute on function public.marketplace_merchant_payout_qr_set_v1(uuid,text,text) to authenticated;

create or replace function public.admin_express_payouts_v1(p_zone_id uuid, p_channel text)
returns jsonb language plpgsql stable security definer set search_path to 'public'
as $$
declare v_access jsonb:=public.admin_access_context(); v_mode text;
begin
  if auth.uid() is null or not public.is_admin()
     or not public.admin_environment_allowed(p_channel)
     or (v_access->>'zone_id' is not null
         and (v_access->>'zone_id')::uuid is distinct from p_zone_id) then
    raise exception 'No autorizado';
  end if;
  v_mode:=public.settlement_mode_v1(p_zone_id);
  if v_mode is distinct from 'express_pays' then return jsonb_build_object('mode',v_mode); end if;
  return jsonb_build_object('mode',v_mode,'can_pay',v_access->>'role'='super_admin',
      'currency',(select currency_code from public.service_zones where id=p_zone_id))
    ||public.marketplace_express_payouts_json_v1(p_zone_id,p_channel,null);
end $$;
revoke all on function public.admin_express_payouts_v1(uuid,text) from public, anon;
grant execute on function public.admin_express_payouts_v1(uuid,text) to authenticated;

create or replace function public.admin_express_payout_paid_v1(p_payout_id uuid, p_receipt_path text, p_reference text default null)
returns jsonb language plpgsql security definer set search_path to 'public'
as $$
declare v public.marketplace_express_payouts%rowtype; v_access jsonb:=public.admin_access_context(); v_ids uuid[];
begin
  if auth.uid() is null or not public.is_admin() or coalesce(v_access->>'role','')<>'super_admin' then
    raise exception 'Solo el administrador principal puede registrar este pago';
  end if;
  select * into v from public.marketplace_express_payouts where id=p_payout_id for update;
  if v.id is null or not public.admin_environment_allowed(v.channel) then
    raise exception 'Corte no encontrado';
  end if;
  if v.status<>'pending' then raise exception 'Este corte ya no está por pagar'; end if;
  if coalesce(p_receipt_path,'') not like 'pago/'||v.id::text||'/%'
     or not exists(select 1 from storage.objects where bucket_id='merchant-payouts' and name=p_receipt_path) then
    raise exception 'Adjunta el comprobante del pago';
  end if;
  -- Este corte y los que arrastraban saldo en contra hasta él.
  with recursive cadena as (
    select id from public.marketplace_express_payouts where id=v.id
    union select p.id from public.marketplace_express_payouts p join cadena c on p.carried_to=c.id)
  select array_agg(id) into v_ids from cadena;
  if exists(select 1 from public.marketplace_express_payout_items i
      join public.marketplace_order_financials f on f.order_id=i.order_id
      where i.payout_id=any(v_ids)
        and (f.express_owes_merchant<>i.to_merchant or f.merchant_owes_express<>i.to_express)) then
    raise exception 'El saldo de un pedido cambió después del corte. Revísalo antes de pagar';
  end if;
  update public.marketplace_order_financials f
  set express_owes_merchant=0,merchant_owes_express=0,updated_at=now(),
    settlement_status=case when f.merchant_owes_driver=0 and f.driver_owes_merchant=0
      and f.driver_owes_express=0 and f.express_owes_driver=0 then 'settled' else 'partial' end
  from public.marketplace_express_payout_items i
  where i.order_id=f.order_id and i.payout_id=any(v_ids);
  update public.marketplace_express_payouts set status='paid',paid_by=auth.uid(),paid_at=now(),
    receipt_path=p_receipt_path,reference=nullif(trim(coalesce(p_reference,'')),'')
  where id=v.id;
  perform public.admin_log_action('pay','marketplace_express_payout',v.id::text,
    jsonb_build_object('merchant_id',v.merchant_id,'amount',v.amount,
      'currency',v.currency_code,'channel',v.channel));
  return jsonb_build_object('id',v.id,'status','paid');
end $$;
revoke all on function public.admin_express_payout_paid_v1(uuid,text,text) from public, anon;
grant execute on function public.admin_express_payout_paid_v1(uuid,text,text) to authenticated;
