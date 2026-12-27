-- Cortes de locales: el día del corte automático lo elige Express (por ciudad y entorno) y
-- además puede cerrar a mano lo pendiente de los locales que elija. Vale para los dos modos:
-- el local le paga a Express (Chile) y Express le paga al local (Bolivia).
-- Un pedido sigue entrando en un solo corte: lo aseguran los items, ya no la semana.

create table if not exists public.marketplace_cut_schedules(
  zone_id uuid not null references public.service_zones(id) on delete cascade,
  channel text not null check (channel in ('preview','production')),
  weekday smallint not null default 1 check (weekday between 1 and 7),
  effective_from timestamptz not null default now(),
  updated_by uuid,
  updated_at timestamptz not null default now(),
  primary key(zone_id,channel)
);
alter table public.marketplace_cut_schedules enable row level security;
revoke all on public.marketplace_cut_schedules from public, anon, authenticated;

alter table public.marketplace_weekly_cuts
  add column if not exists cutoff_at timestamptz,
  add column if not exists origin text not null default 'automatic'
    check (origin in ('automatic','manual')),
  add column if not exists created_by uuid;
alter table public.marketplace_express_payouts
  add column if not exists cutoff_at timestamptz,
  add column if not exists origin text not null default 'automatic'
    check (origin in ('automatic','manual')),
  add column if not exists created_by uuid;

alter table public.marketplace_weekly_cuts
  drop constraint if exists marketplace_weekly_cuts_merchant_id_channel_week_start_key,
  drop constraint if exists marketplace_weekly_cuts_check,
  drop constraint if exists marketplace_weekly_cuts_week_range_check;
alter table public.marketplace_weekly_cuts
  add constraint marketplace_weekly_cuts_week_range_check check (week_end>week_start);
alter table public.marketplace_express_payouts
  drop constraint if exists marketplace_express_payouts_merchant_id_channel_week_start_key;
create index if not exists marketplace_weekly_cuts_merchant_week
  on public.marketplace_weekly_cuts(merchant_id,channel,week_start);
create index if not exists marketplace_express_payouts_merchant_week
  on public.marketplace_express_payouts(merchant_id,channel,week_start);

-- Pedidos entregados de Chile que todavía no entraron en un corte.
create or replace function public.marketplace_merchant_open_orders_v1(p_channel text)
returns table(order_id uuid, merchant_id uuid, zone_id uuid, currency_code text,
  completed_at timestamptz, total numeric, payment_method text, to_merchant numeric, to_express numeric)
language sql stable security definer set search_path to 'public'
as $$
  select o.id,o.merchant_id,o.zone_id,z.currency_code,o.completed_at,o.total_amount,
    o.payment_method,0::numeric,f.merchant_owes_express
  from public.marketplace_orders o
  join public.marketplace_order_financials f on f.order_id=o.id
  join public.service_zones z on z.id=o.zone_id
  where z.country_code is distinct from 'BO' and o.channel=p_channel and o.status='delivered'
    and o.completed_at is not null
    and (o.collector='merchant' or (o.collector='driver' and o.express_commission_percent is not null))
    and f.merchant_owes_express>0
    and not exists(select 1 from public.marketplace_weekly_cut_items c where c.order_id=o.id)
$$;
revoke all on function public.marketplace_merchant_open_orders_v1(text) from public, anon, authenticated;

-- Lo pendiente de una ciudad, en el modo que le toque.
create or replace function public.marketplace_cut_open_orders_v1(p_zone_id uuid, p_channel text)
returns table(order_id uuid, merchant_id uuid, zone_id uuid, currency_code text,
  completed_at timestamptz, total numeric, payment_method text, to_merchant numeric, to_express numeric)
language sql stable security definer set search_path to 'public'
as $$
  select * from public.marketplace_express_open_orders_v1(p_channel) e where e.zone_id=p_zone_id
  union all
  select * from public.marketplace_merchant_open_orders_v1(p_channel) m where m.zone_id=p_zone_id
$$;
revoke all on function public.marketplace_cut_open_orders_v1(uuid,text) from public, anon, authenticated;

-- Último 00:00 local del día de corte que ya pasó en p_at.
create or replace function public.marketplace_cut_limit_v1(p_zone_id uuid, p_channel text, p_at timestamptz)
returns timestamptz language sql stable security definer set search_path to 'public'
as $$
  select (((p_at at time zone x.tz)::date
      - ((extract(isodow from (p_at at time zone x.tz))::int - x.weekday + 7) % 7))::timestamp)
    at time zone x.tz
  from (
    select coalesce(z.timezone,'America/La_Paz') as tz,
      coalesce((select s.weekday from public.marketplace_cut_schedules s
        where s.zone_id=z.id and s.channel=p_channel),1)::int as weekday
    from public.service_zones z where z.id=p_zone_id
  ) x
$$;
revoke all on function public.marketplace_cut_limit_v1(uuid,text,timestamptz) from public, anon, authenticated;

create or replace function public.marketplace_cut_schedule_json_v1(p_zone_id uuid, p_channel text)
returns jsonb language sql stable security definer set search_path to 'public'
as $$
  -- El próximo día de corte, siempre posterior a hoy (hora de la ciudad).
  select jsonb_build_object('weekday',x.weekday,
    'next_cut',x.today + 1 + ((x.weekday - extract(isodow from x.today + 1)::int + 7) % 7))
  from (
    select (now() at time zone coalesce(z.timezone,'America/La_Paz'))::date as today,
      coalesce((select s.weekday from public.marketplace_cut_schedules s
        where s.zone_id=z.id and s.channel=p_channel),1)::int as weekday
    from public.service_zones z where z.id=p_zone_id
  ) x
$$;
revoke all on function public.marketplace_cut_schedule_json_v1(uuid,text) from public, anon, authenticated;

-- El único que cierra cortes, automáticos o manuales.
create or replace function public.marketplace_close_cuts_v1(
  p_zone_id uuid, p_channel text, p_before timestamptz, p_floor date,
  p_merchants uuid[], p_origin text, p_by uuid)
returns uuid[] language plpgsql security definer set search_path to 'public'
as $$
declare
  v_mode text:=public.settlement_mode_v1(p_zone_id);
  v_tz text;
  r record; t record;
  v_ids uuid[]; v_cut uuid; v_carry numeric; v_last date;
  v_start date; v_end date;
  v_created uuid[]:='{}';
begin
  -- Automático y manual de una misma ciudad y entorno van de a uno.
  perform pg_advisory_xact_lock(hashtextextended('marketplace_cuts:'||p_zone_id::text||':'||p_channel,0));
  select coalesce(z.timezone,'America/La_Paz') into v_tz
  from public.service_zones z where z.id=p_zone_id;
  v_end:=((p_before - interval '1 microsecond') at time zone v_tz)::date+1;

  for r in
    select x.merchant_id,x.currency_code
    from public.marketplace_cut_open_orders_v1(p_zone_id,p_channel) x
    where x.completed_at<p_before and (p_merchants is null or x.merchant_id=any(p_merchants))
    group by 1,2 order by 1
  loop
    v_ids:=array(
      select x.order_id from public.marketplace_cut_open_orders_v1(p_zone_id,p_channel) x
      where x.merchant_id=r.merchant_id and x.completed_at<p_before);
    -- Se fijan los saldos antes de sacar la foto.
    perform 1 from public.marketplace_order_financials f
    where f.order_id=any(v_ids) order by f.order_id for update;
    select array_agg(x.order_id) as ids,sum(x.to_express) as express,
      min(x.completed_at) as oldest
    into t
    from public.marketplace_cut_open_orders_v1(p_zone_id,p_channel) x
    where x.merchant_id=r.merchant_id and x.order_id=any(v_ids);
    if t.ids is null then continue; end if;

    if v_mode='express_pays' then
      select max(coalesce((c.cutoff_at at time zone v_tz)::date,c.week_end)) into v_last
      from public.marketplace_express_payouts c
      where c.merchant_id=r.merchant_id and c.channel=p_channel;
    else
      select max(coalesce((c.cutoff_at at time zone v_tz)::date,c.week_end)) into v_last
      from public.marketplace_weekly_cuts c
      where c.merchant_id=r.merchant_id and c.channel=p_channel;
    end if;
    v_start:=least(greatest(coalesce(v_last,p_floor),p_floor),(t.oldest at time zone v_tz)::date);
    v_cut:=gen_random_uuid();

    if v_mode='express_pays' then
      insert into public.marketplace_express_payouts(
        id,merchant_id,zone_id,channel,week_start,week_end,currency_code,cutoff_at,origin,created_by)
      values(v_cut,r.merchant_id,p_zone_id,p_channel,v_start,v_end,r.currency_code,
        p_before,p_origin,p_by);
      insert into public.marketplace_express_payout_items(order_id,payout_id,to_merchant,to_express)
      select x.order_id,v_cut,x.to_merchant,x.to_express
      from public.marketplace_cut_open_orders_v1(p_zone_id,p_channel) x
      where x.order_id=any(t.ids);
      -- Lo que quedó en contra en cortes anteriores se descuenta aquí una sola vez.
      with prev as (
        update public.marketplace_express_payouts p set carried_to=v_cut
        where p.merchant_id=r.merchant_id and p.channel=p_channel
          and p.status='carried' and p.carried_to is null and p.id<>v_cut
        returning p.amount)
      select coalesce(sum(amount),0) into v_carry from prev;
      update public.marketplace_express_payouts p set
        collected=s.c, commission=s.e, carried_in=v_carry, amount=s.c-s.e+v_carry,
        status=case when s.c-s.e+v_carry>0 then 'pending' else 'carried' end
      from (select sum(to_merchant) c,sum(to_express) e
            from public.marketplace_express_payout_items where payout_id=v_cut) s
      where p.id=v_cut;
    else
      insert into public.marketplace_weekly_cuts(
        id,merchant_id,zone_id,channel,week_start,week_end,amount,currency_code,
        cutoff_at,origin,created_by)
      values(v_cut,r.merchant_id,p_zone_id,p_channel,v_start,v_end,t.express,r.currency_code,
        p_before,p_origin,p_by);
      insert into public.marketplace_weekly_cut_items(cut_id,order_id,express_due)
      select v_cut,x.order_id,x.to_express
      from public.marketplace_cut_open_orders_v1(p_zone_id,p_channel) x
      where x.order_id=any(t.ids);
      update public.marketplace_weekly_cuts
      set amount=(select sum(express_due) from public.marketplace_weekly_cut_items
        where cut_id=v_cut)
      where id=v_cut;
    end if;
    v_created:=v_created||v_cut;
  end loop;
  return v_created;
end $$;
revoke all on function public.marketplace_close_cuts_v1(uuid,text,timestamptz,date,uuid[],text,uuid)
  from public, anon, authenticated;

-- Cortes automáticos que ya tocan. Repetirlo no crea nada.
create or replace function public.marketplace_generate_due_cuts_v1(p_now timestamptz default now())
returns integer language plpgsql security definer set search_path to 'public'
as $$
declare
  r record; v_limit timestamptz; v_from timestamptz; v_floor date;
  v_created integer:=0;
begin
  for r in
    select z.id as zone_id,coalesce(z.timezone,'America/La_Paz') as tz,c.channel
    from public.service_zones z
    cross join (values ('preview'),('production')) c(channel)
    order by z.id,c.channel
  loop
    -- Con el candado puesto se lee el día vigente (puede estar cambiándose ahora mismo).
    perform pg_advisory_xact_lock(hashtextextended('marketplace_cuts:'||r.zone_id::text||':'||r.channel,0));
    v_limit:=public.marketplace_cut_limit_v1(r.zone_id,r.channel,p_now);
    select s.effective_from into v_from from public.marketplace_cut_schedules s
    where s.zone_id=r.zone_id and s.channel=r.channel;
    -- Cambiar el día nunca provoca un corte inmediato.
    if v_from is not null and v_limit<=v_from then continue; end if;
    v_floor:=(v_limit at time zone r.tz)::date-7;
    v_created:=v_created+cardinality(public.marketplace_close_cuts_v1(
      r.zone_id,r.channel,v_limit,v_floor,null,'automatic',null));
  end loop;
  return v_created;
end $$;
revoke all on function public.marketplace_generate_due_cuts_v1(timestamptz) from public, anon, authenticated;

create or replace function public.marketplace_generate_closed_weekly_cuts()
returns integer language sql security definer set search_path to 'public'
as $$
  select public.marketplace_generate_due_cuts_v1()
$$;
revoke all on function public.marketplace_generate_closed_weekly_cuts() from public, anon, authenticated;

drop function if exists public.marketplace_generate_express_payouts_v1(timestamptz);

-- Ahora corre cada día: cada ciudad cierra cuando llega su día.
select cron.schedule('express-marketplace-weekly-cuts','0 5 * * *',
 'select public.marketplace_generate_closed_weekly_cuts()');

-- ---------------------------------------------------------------------------
-- Panel
-- ---------------------------------------------------------------------------

create or replace function public.marketplace_cut_admin_check_v1(
  p_zone_id uuid, p_channel text, p_write boolean)
returns void language plpgsql stable security definer set search_path to 'public'
as $$
declare v_access jsonb:=public.admin_access_context();
begin
  if auth.uid() is null or not public.is_admin()
     or not coalesce(public.admin_environment_allowed(p_channel),false)
     or (v_access->>'zone_id' is not null
         and (v_access->>'zone_id')::uuid is distinct from p_zone_id)
     or not exists(select 1 from public.service_zones where id=p_zone_id) then
    raise exception 'No autorizado';
  end if;
  if p_write and coalesce(v_access->>'role','')<>'super_admin' then
    raise exception 'Solo el administrador principal puede hacer esto';
  end if;
end $$;
revoke all on function public.marketplace_cut_admin_check_v1(uuid,text,boolean) from public, anon, authenticated;

-- Desglose de un pedido dentro de un corte. Privado de Express: no usar en lo que leen los locales.
create or replace function public.marketplace_cut_order_json_v1(
  p_order_id uuid, p_to_merchant numeric, p_to_express numeric, p_mode text)
returns jsonb language sql stable security definer set search_path to 'public'
as $$
  select jsonb_build_object(
    'id',o.id,'at',o.completed_at,'total',o.total_amount,'payment_method',o.payment_method,
    'products',o.merchant_products_amount,
    'extras',(select coalesce(sum(i.modifiers_total*i.quantity),0)
      from public.marketplace_order_items i where i.order_id=o.id),
    'commission_percent',o.express_commission_percent,
    'commission',b.commission,'service_fee',b.service_fee,'donation',b.donation,
    'delivery',b.delivery,
    'other',c.charged-b.commission-b.service_fee-b.donation-b.delivery,
    'charged',c.charged,
    'due',case when p_mode='express_pays' then p_to_merchant-p_to_express
      else p_to_express-p_to_merchant end)
  from public.marketplace_orders o
  cross join lateral (
    select case when o.collector='express' then o.merchant_products_amount-p_to_merchant
      else p_to_express-p_to_merchant end as charged
  ) c
  cross join lateral (
    select
      case when o.collector='express' or o.express_commission_percent is not null
        then coalesce(o.express_commission_amount,0) else 0 end as commission,
      case when o.collector='express' then 0
        else coalesce(o.customer_service_fee,0) end as service_fee,
      case when o.collector<>'express' and o.express_commission_percent is not null
        then coalesce(o.donation_amount,0) else 0 end as donation,
      case when o.collector='express' then 0
        else coalesce(o.customer_delivery_fee,0)+coalesce(o.priority_fee,0)
          -coalesce(o.driver_payout,0) end as delivery
  ) b
  where o.id=p_order_id
$$;
revoke all on function public.marketplace_cut_order_json_v1(uuid,numeric,numeric,text)
  from public, anon, authenticated;

create or replace function public.admin_marketplace_cut_schedule_v1(p_zone_id uuid, p_channel text)
returns jsonb language plpgsql stable security definer set search_path to 'public'
as $$
begin
  perform public.marketplace_cut_admin_check_v1(p_zone_id,p_channel,false);
  return public.marketplace_cut_schedule_json_v1(p_zone_id,p_channel)
    ||jsonb_build_object('can_edit',
      coalesce(public.admin_access_context()->>'role'='super_admin',false));
end $$;
revoke all on function public.admin_marketplace_cut_schedule_v1(uuid,text) from public, anon;
grant execute on function public.admin_marketplace_cut_schedule_v1(uuid,text) to authenticated;

create or replace function public.admin_marketplace_cut_schedule_set_v1(
  p_zone_id uuid, p_channel text, p_weekday int)
returns jsonb language plpgsql security definer set search_path to 'public'
as $$
declare v_old int;
begin
  perform public.marketplace_cut_admin_check_v1(p_zone_id,p_channel,true);
  if p_weekday is null or p_weekday not between 1 and 7 then
    raise exception 'Elige un día de la semana';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('marketplace_cuts:'||p_zone_id::text||':'||p_channel,0));
  v_old:=coalesce((select weekday from public.marketplace_cut_schedules
    where zone_id=p_zone_id and channel=p_channel),1);
  if v_old<>p_weekday then
    insert into public.marketplace_cut_schedules(zone_id,channel,weekday,effective_from,updated_by)
    values(p_zone_id,p_channel,p_weekday,now(),auth.uid())
    on conflict(zone_id,channel) do update set weekday=excluded.weekday,
      effective_from=excluded.effective_from,updated_by=excluded.updated_by,updated_at=now();
    perform public.admin_log_action('update','marketplace_cut_schedule',p_zone_id::text,
      jsonb_build_object('channel',p_channel,'weekday_before',v_old,'weekday',p_weekday));
  end if;
  return public.admin_marketplace_cut_schedule_v1(p_zone_id,p_channel);
end $$;
revoke all on function public.admin_marketplace_cut_schedule_set_v1(uuid,text,int) from public, anon;
grant execute on function public.admin_marketplace_cut_schedule_set_v1(uuid,text,int) to authenticated;

create or replace function public.admin_marketplace_open_orders_v1(p_zone_id uuid, p_channel text)
returns jsonb language plpgsql stable security definer set search_path to 'public'
as $$
declare
  v_mode text;
  -- En milisegundos para que vuelva igual desde un navegador.
  v_as_of timestamptz:=date_trunc('milliseconds',now());
begin
  perform public.marketplace_cut_admin_check_v1(p_zone_id,p_channel,false);
  v_mode:=public.settlement_mode_v1(p_zone_id);
  return jsonb_build_object(
    'mode',v_mode,
    'currency',(select currency_code from public.service_zones where id=p_zone_id),
    'as_of',v_as_of,
    'schedule',public.admin_marketplace_cut_schedule_v1(p_zone_id,p_channel),
    'merchants',(
      select coalesce(jsonb_agg(jsonb_build_object(
        'merchant_id',g.merchant_id,'merchant_name',m.name,
        'amount',g.due+c.carried_in,'carried_in',c.carried_in,'orders',g.orders
      ) order by m.name,g.merchant_id),'[]'::jsonb)
      from (
        select x.merchant_id,
          sum(case when v_mode='express_pays' then x.to_merchant-x.to_express
            else x.to_express-x.to_merchant end) as due,
          jsonb_agg(public.marketplace_cut_order_json_v1(x.order_id,x.to_merchant,x.to_express,v_mode)
            order by x.completed_at desc,x.order_id) as orders
        from public.marketplace_cut_open_orders_v1(p_zone_id,p_channel) x
        where x.completed_at<=v_as_of
        group by x.merchant_id
      ) g
      join public.marketplace_merchants m on m.id=g.merchant_id
      cross join lateral (
        select coalesce(sum(p.amount),0) as carried_in
        from public.marketplace_express_payouts p
        where v_mode='express_pays' and p.merchant_id=g.merchant_id and p.channel=p_channel
          and p.status='carried' and p.carried_to is null
      ) c
    )
  );
end $$;
revoke all on function public.admin_marketplace_open_orders_v1(uuid,text) from public, anon;
grant execute on function public.admin_marketplace_open_orders_v1(uuid,text) to authenticated;

create or replace function public.admin_marketplace_make_cut_v1(
  p_zone_id uuid, p_channel text, p_as_of timestamptz, p_expected jsonb)
returns jsonb language plpgsql security definer set search_path to 'public'
as $$
declare
  v_mode text; v_tz text; v_floor date;
  v_merchants uuid[]; v_ids uuid[]; v_total integer;
  v_done jsonb;
begin
  perform public.marketplace_cut_admin_check_v1(p_zone_id,p_channel,true);
  if p_as_of is null or p_as_of>now() or p_as_of<now()-interval '30 minutes' then
    raise exception 'El resumen venció. Vuelve a abrirlo.';
  end if;
  if p_expected is null or jsonb_typeof(p_expected)<>'array' or jsonb_array_length(p_expected)=0 then
    raise exception 'Elige al menos un local';
  end if;
  select array_agg((e->>'merchant_id')::uuid),count(distinct (e->>'merchant_id')::uuid)
  into v_merchants,v_total
  from jsonb_array_elements(p_expected) e;
  if array_position(v_merchants,null) is not null or v_total<>cardinality(v_merchants)
     or exists(select 1 from jsonb_array_elements(p_expected) e
       where e->>'orders' is null or e->>'amount' is null) then
    raise exception 'La lista de locales no es válida';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('marketplace_cuts:'||p_zone_id::text||':'||p_channel,0));
  v_mode:=public.settlement_mode_v1(p_zone_id);
  select coalesce(timezone,'America/La_Paz') into v_tz from public.service_zones where id=p_zone_id;
  v_floor:=(public.marketplace_cut_limit_v1(p_zone_id,p_channel,p_as_of) at time zone v_tz)::date;
  v_ids:=public.marketplace_close_cuts_v1(p_zone_id,p_channel,p_as_of+interval '1 microsecond',
    v_floor,v_merchants,'manual',auth.uid());
  if cardinality(v_ids)=0 then
    raise exception 'Ese corte ya se hizo o ya no hay nada pendiente. Actualiza la pantalla.';
  end if;

  -- Lo cerrado tiene que ser exactamente lo que se mostró; si no, se deshace todo.
  select coalesce(jsonb_agg(to_jsonb(c)),'[]'::jsonb) into v_done
  from (
    select w.merchant_id,w.id as cut_id,w.amount,
      (select count(*) from public.marketplace_weekly_cut_items i where i.cut_id=w.id) as orders
    from public.marketplace_weekly_cuts w where w.id=any(v_ids)
    union all
    select p.merchant_id,p.id,p.amount,
      (select count(*) from public.marketplace_express_payout_items i where i.payout_id=p.id)
    from public.marketplace_express_payouts p where p.id=any(v_ids)
  ) c;
  if exists(
    select 1 from jsonb_array_elements(p_expected) e
    left join jsonb_array_elements(v_done) d
      on (d->>'merchant_id')::uuid=(e->>'merchant_id')::uuid
    where d is null or (d->>'orders')::numeric<>(e->>'orders')::numeric
      or (d->>'amount')::numeric<>(e->>'amount')::numeric
  ) then
    raise exception 'Las cuentas cambiaron desde el resumen. No se hizo ningún corte. Vuelve a abrirlo.';
  end if;

  perform public.admin_log_action('manual_cut','marketplace_cut',p_zone_id::text,
    jsonb_build_object('channel',p_channel,'mode',v_mode,'as_of',p_as_of,'cuts',v_done));
  return jsonb_build_object('created',cardinality(v_ids));
end $$;
revoke all on function public.admin_marketplace_make_cut_v1(uuid,text,timestamptz,jsonb) from public, anon;
grant execute on function public.admin_marketplace_make_cut_v1(uuid,text,timestamptz,jsonb) to authenticated;

create or replace function public.admin_marketplace_cut_charges_v1(p_cut_id uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public'
as $$
declare v_zone uuid; v_channel text; v_mode text;
begin
  select zone_id,channel,'merchant_pays' into v_zone,v_channel,v_mode
  from public.marketplace_weekly_cuts where id=p_cut_id;
  if v_zone is null then
    select zone_id,channel,'express_pays' into v_zone,v_channel,v_mode
    from public.marketplace_express_payouts where id=p_cut_id;
  end if;
  if v_zone is null then raise exception 'No autorizado'; end if;
  perform public.marketplace_cut_admin_check_v1(v_zone,v_channel,false);
  return jsonb_build_object('orders',(
    select coalesce(jsonb_agg(
      public.marketplace_cut_order_json_v1(i.order_id,i.to_merchant,i.to_express,v_mode)
      order by o.completed_at desc,o.id),'[]'::jsonb)
    from (
      select order_id,0::numeric as to_merchant,express_due as to_express
      from public.marketplace_weekly_cut_items where cut_id=p_cut_id
      union all
      select order_id,to_merchant,to_express
      from public.marketplace_express_payout_items where payout_id=p_cut_id
    ) i
    join public.marketplace_orders o on o.id=i.order_id
  ));
end $$;
revoke all on function public.admin_marketplace_cut_charges_v1(uuid) from public, anon;
grant execute on function public.admin_marketplace_cut_charges_v1(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Lo que leen los locales: solo se agrega el día de corte.
-- ---------------------------------------------------------------------------

create or replace function public.marketplace_merchant_settlement_v1(p_merchant_id uuid, p_channel text)
returns jsonb language plpgsql stable security definer set search_path to 'public'
as $$
declare v_role text:=public.marketplace_portal_role(p_merchant_id,p_channel); v_zone uuid; v_mode text;
  v_schedule jsonb;
begin
  select zone_id into v_zone from public.marketplace_merchants where id=p_merchant_id;
  v_mode:=public.settlement_mode_v1(v_zone);
  v_schedule:=public.marketplace_cut_schedule_json_v1(v_zone,p_channel);
  if v_mode is distinct from 'express_pays' then
    return jsonb_build_object('mode',v_mode,'schedule',v_schedule);
  end if;
  return jsonb_build_object('mode',v_mode,'can_edit',v_role in ('owner','manager'),
      'currency',(select currency_code from public.service_zones where id=v_zone),
      'schedule',v_schedule)
    ||public.marketplace_express_payouts_json_v1(v_zone,p_channel,p_merchant_id);
end $$;
revoke all on function public.marketplace_merchant_settlement_v1(uuid,text) from public, anon;
grant execute on function public.marketplace_merchant_settlement_v1(uuid,text) to authenticated;

-- week_end pasa a ser el último día incluido: la app lo muestra tal cual.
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
  'id',c.id,'week_start',c.week_start,'week_end',c.week_end-1,
  'status',c.status,'amount',c.amount,'currency_code',c.currency_code,
  'reference',c.reference,'payment_method',c.payment_method,
  'reported_at',c.reported_at,'reviewed_at',c.reviewed_at,
  'orders',(select count(*) from public.marketplace_weekly_cut_items ci
    where ci.cut_id=c.id)
 ) order by c.week_start desc,c.created_at desc),'[]'::jsonb)
 from public.marketplace_weekly_cuts c
 where c.merchant_id=p_merchant_id and c.channel=p_channel);
end $$;
revoke all on function public.marketplace_merchant_weekly_cuts(uuid,text) from public,anon;
grant execute on function public.marketplace_merchant_weekly_cuts(uuid,text) to authenticated;

-- El panel: la «semana en curso» sale de la misma lista de pendientes de Chile.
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
    -- Entregas que todavía no entraron en un corte.
    'open_week', (
      select coalesce(jsonb_agg(to_jsonb(x) order by x.amount desc), '[]'::jsonb)
      from (
        select q.merchant_id, m.name as merchant_name,
               sum(q.to_express) as amount, count(*) as orders
        from public.marketplace_merchant_open_orders_v1(p_channel) q
        join public.marketplace_merchants m on m.id = q.merchant_id
        where q.zone_id = p_zone_id
        group by q.merchant_id, m.name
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
