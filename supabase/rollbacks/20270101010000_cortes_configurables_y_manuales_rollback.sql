-- Rollback de 20270101010000_cortes_configurables_y_manuales: vuelven las funciones y el cron
-- de los lunes. No se borra ningún dato: quedan las columnas nuevas y marketplace_cut_schedules.
-- El unique (local, canal, semana) solo puede volver si no hay dos cortes de la misma semana
-- (es decir, si los cortes manuales no dejaron ninguno repetido). Las funciones anteriores lo
-- necesitan, así que si los hay este rollback se detiene entero sin cambiar nada.
begin;

do $$
begin
  if exists(select 1 from public.marketplace_weekly_cuts
       group by merchant_id,channel,week_start having count(*)>1)
     or exists(select 1 from public.marketplace_express_payouts
       group by merchant_id,channel,week_start having count(*)>1) then
    raise exception 'No se puede revertir: hay varios cortes del mismo local en una semana (cortes manuales)';
  end if;
end $$;

alter table public.marketplace_weekly_cuts
  add constraint marketplace_weekly_cuts_merchant_id_channel_week_start_key
  unique(merchant_id,channel,week_start);
alter table public.marketplace_express_payouts
  add constraint marketplace_express_payouts_merchant_id_channel_week_start_key
  unique(merchant_id,channel,week_start);
-- El check de semanas de 7 días solo vuelve si ningún corte lo incumple.
do $$
begin
  if not exists(select 1 from public.marketplace_weekly_cuts where week_end<>week_start+7) then
    alter table public.marketplace_weekly_cuts
      drop constraint if exists marketplace_weekly_cuts_week_range_check;
    alter table public.marketplace_weekly_cuts
      add constraint marketplace_weekly_cuts_check check (week_end=week_start+7);
  end if;
end $$;

drop function if exists public.admin_marketplace_cut_charges_v1(uuid);
drop function if exists public.admin_marketplace_make_cut_v1(uuid,text,timestamptz,jsonb);
drop function if exists public.admin_marketplace_open_orders_v1(uuid,text);
drop function if exists public.admin_marketplace_cut_schedule_set_v1(uuid,text,int);
drop function if exists public.admin_marketplace_cut_schedule_v1(uuid,text);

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

create or replace function public.marketplace_merchant_weekly_cuts(
 p_merchant_id uuid,p_channel text
) returns jsonb language plpgsql stable security definer set search_path=public as $$
begin
 if auth.uid() is null or p_channel not in ('preview','production') or
 not exists(select 1 from public.marketplace_merchant_users mu
  join public.account_runtime_bindings arb on arb.user_id=mu.user_id
  where mu.merchant_id=p_merchant_id and mu.user_id=auth.uid()
    and mu.active and arb.environment=p_channel) then
  raise exception 'No autorizado'; end if;
 return (select coalesce(jsonb_agg(jsonb_build_object(
  'id',c.id,'week_start',c.week_start,'week_end',c.week_end,
  'status',c.status,'amount',c.amount,'currency_code',c.currency_code,
  'reference',c.reference,'payment_method',c.payment_method,
  'reported_at',c.reported_at,'reviewed_at',c.reviewed_at,
  'orders',(select count(*) from public.marketplace_weekly_cut_items ci
    where ci.cut_id=c.id)
 ) order by c.week_start desc),'[]'::jsonb)
 from public.marketplace_weekly_cuts c
 where c.merchant_id=p_merchant_id and c.channel=p_channel);
end $$;
revoke all on function public.marketplace_merchant_weekly_cuts(uuid,text) from public,anon;
grant execute on function public.marketplace_merchant_weekly_cuts(uuid,text) to authenticated;

create or replace function public.admin_marketplace_settlements_v1(
  p_zone_id uuid, p_channel text)
returns jsonb
language plpgsql
stable security definer
set search_path to 'public'
as $function$
declare
  v_access jsonb := public.admin_access_context();
begin
  if auth.uid() is null or not public.is_admin()
     or not public.admin_environment_allowed(p_channel)
     or (v_access->>'zone_id' is not null
         and (v_access->>'zone_id')::uuid is distinct from p_zone_id) then
    raise exception 'No autorizado';
  end if;

  return jsonb_build_object(
    'currency', (select z.currency_code from public.service_zones z where z.id = p_zone_id),
    'can_review', v_access->>'role' = 'super_admin',
    'cuts', (
      select coalesce(jsonb_agg(jsonb_build_object(
        'id', c.id, 'merchant_id', c.merchant_id, 'merchant_name', m.name,
        'week_start', c.week_start, 'week_end', c.week_end - 1,
        'status', c.status, 'amount', c.amount, 'currency_code', c.currency_code,
        'payment_method', c.payment_method, 'reference', c.reference,
        'receipt_path', c.receipt_path,
        'reported_at', c.reported_at, 'reviewed_at', c.reviewed_at,
        'service_fee', d.service_fee,
        'commission', d.commission,
        'delivery_spread', c.amount - d.service_fee - d.commission,
        'orders', d.orders
      ) order by c.week_start desc, m.name), '[]'::jsonb)
      from public.marketplace_weekly_cuts c
      join public.marketplace_merchants m on m.id = c.merchant_id
      cross join lateral (
        select
          coalesce(sum(o.customer_service_fee), 0) as service_fee,
          coalesce(sum(o.express_commission_amount), 0) as commission,
          coalesce(jsonb_agg(jsonb_build_object(
            'id', o.id, 'at', o.completed_at, 'total', o.total_amount,
            'payment_method', o.payment_method, 'due', ci.express_due
          ) order by o.completed_at desc), '[]'::jsonb) as orders
        from public.marketplace_weekly_cut_items ci
        join public.marketplace_orders o on o.id = ci.order_id
        where ci.cut_id = c.id
      ) d
      where c.zone_id = p_zone_id and c.channel = p_channel
    ),
    -- Entregas que todavía no entraron en un corte: se cierran el lunes.
    'open_week', (
      select coalesce(jsonb_agg(to_jsonb(x) order by x.amount desc), '[]'::jsonb)
      from (
        select o.merchant_id, m.name as merchant_name,
               sum(f.merchant_owes_express) as amount, count(*) as orders
        from public.marketplace_orders o
        join public.marketplace_order_financials f on f.order_id = o.id
        join public.marketplace_merchants m on m.id = o.merchant_id
        where o.zone_id = p_zone_id and o.channel = p_channel
          and o.status = 'delivered' and f.merchant_owes_express > 0
          and (o.collector = 'merchant'
               or (o.collector = 'driver' and o.express_commission_percent is not null))
          and not exists (select 1 from public.marketplace_weekly_cut_items ci
                          where ci.order_id = o.id)
        group by o.merchant_id, m.name
      ) x
    ),
    -- Cobros que recibió Express y que falta entregar al local.
    'payable', (
      select coalesce(jsonb_agg(to_jsonb(x) order by x.amount desc), '[]'::jsonb)
      from (
        select o.merchant_id, m.name as merchant_name,
               sum(f.express_owes_merchant) as amount,
               jsonb_agg(jsonb_build_object(
                 'id', o.id, 'at', o.completed_at, 'total', o.total_amount,
                 'payment_method', o.payment_method, 'due', f.express_owes_merchant
               ) order by o.completed_at desc) as orders,
               (select coalesce(jsonb_agg(jsonb_build_object(
                  'bank_name', b.bank_name, 'account_type', b.account_type,
                  'account_number', b.account_number, 'holder_name', b.holder_name,
                  'holder_tax_id', b.holder_tax_id, 'email', b.email
                ) order by b.sort_order), '[]'::jsonb)
                from public.marketplace_merchant_bank_accounts b
                where b.merchant_id = o.merchant_id and b.active) as bank_accounts
        from public.marketplace_orders o
        join public.marketplace_order_financials f on f.order_id = o.id
        join public.marketplace_merchants m on m.id = o.merchant_id
        where o.zone_id = p_zone_id and o.channel = p_channel
          and o.status = 'delivered' and f.express_owes_merchant > 0
        group by o.merchant_id, m.name
      ) x
    )
  );
end;
$function$;

revoke all on function public.admin_marketplace_settlements_v1(uuid, text) from public, anon;
grant execute on function public.admin_marketplace_settlements_v1(uuid, text) to authenticated, service_role;

drop function if exists public.marketplace_generate_due_cuts_v1(timestamptz);
drop function if exists public.marketplace_close_cuts_v1(uuid,text,timestamptz,date,uuid[],text,uuid);
drop function if exists public.marketplace_cut_order_json_v1(uuid,numeric,numeric,text);
drop function if exists public.marketplace_cut_admin_check_v1(uuid,text,boolean);
drop function if exists public.marketplace_cut_schedule_json_v1(uuid,text);
drop function if exists public.marketplace_cut_limit_v1(uuid,text,timestamptz);
drop function if exists public.marketplace_cut_open_orders_v1(uuid,text);
drop function if exists public.marketplace_merchant_open_orders_v1(text);

select cron.schedule('express-marketplace-weekly-cuts','0 5 * * 1',
 'select public.marketplace_generate_closed_weekly_cuts()');
commit;
