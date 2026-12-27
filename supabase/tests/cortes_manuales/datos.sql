-- Ciudades, locales, cuentas y ayudas. Todo inventado.
create schema t;
create table t.ids(k text primary key, v uuid);
create function t.id(p text) returns uuid language sql stable
as $$ select md5('cortes:'||p)::uuid $$;

insert into public.service_zones values
 (t.id('cl'),'CL','CLP','America/Santiago'),
 (t.id('bo'),'BO','BOB','America/La_Paz'),
 (t.id('otra'),'CL','CLP','America/Santiago');
insert into public.marketplace_merchants(id,zone_id,name) values
 (t.id('cl-a'),t.id('cl'),'Local A'),(t.id('cl-b'),t.id('cl'),'Local B'),
 (t.id('bo-a'),t.id('bo'),'Local A'),(t.id('bo-b'),t.id('bo'),'Local B');
insert into auth.users select t.id(x) from unnest(array['super','operador','zonal','solo-prod','local']) x;
insert into public.users select id from auth.users;
insert into public.test_admins values
 (t.id('super'),'super_admin',null,'{preview,production}'),
 (t.id('operador'),'operator',null,'{production}'),
 (t.id('zonal'),'super_admin',t.id('otra'),'{preview,production}'),
 (t.id('solo-prod'),'super_admin',null,'{production}');
insert into public.marketplace_merchant_users
 select t.id(x),t.id('local'),'owner',true from unnest(array['cl-a','bo-a']) x;
insert into public.account_runtime_bindings values (t.id('local'),'production');

create function t.como(p text) returns void language sql
as $$ select set_config('test.uid',coalesce(t.id(p)::text,''),false); $$;
create function t.ok(p boolean, p_msg text) returns void language plpgsql as $$
begin if p is not true then raise exception 'FALLA: %',p_msg; end if; end $$;
-- Ejecuta y exige que falle con ese mensaje.
create function t.falla(p_sql text, p_msg text) returns void language plpgsql as $$
begin
  begin
    execute p_sql;
  exception when others then
    if position(p_msg in sqlerrm)=0 then raise exception 'FALLA: error inesperado «%» (se esperaba «%»)',sqlerrm,p_msg; end if;
    return;
  end;
  raise exception 'FALLA: debía fallar con «%»: %',p_msg,p_sql;
end $$;

-- Pedido entregado. p_express = lo que el local debe a Express; p_merchant = lo que Express le debe.
create function t.pedido(p_local text, p_at timestamptz, p_express numeric, p_merchant numeric default 0,
  p_collector text default 'merchant', p_channel text default 'production') returns uuid language plpgsql as $$
declare v uuid:=gen_random_uuid(); v_zone uuid;
begin
  select zone_id into v_zone from public.marketplace_merchants where id=t.id(p_local);
  insert into public.marketplace_orders(id,merchant_id,zone_id,channel,collector,total_amount,
    merchant_products_amount,express_commission_percent,express_commission_amount,completed_at)
  values(v,t.id(p_local),v_zone,p_channel,p_collector,1000,900,10,
    case when p_collector='express' then 900-p_merchant else p_express end,p_at);
  insert into public.marketplace_order_financials(order_id,merchant_owes_express,express_owes_merchant)
  values(v,p_express,p_merchant);
  return v;
end $$;
-- Pedido normal de cada modo: Chile el local debe p_monto; Bolivia Express le debe p_monto.
create function t.venta(p_local text, p_at timestamptz, p_monto numeric) returns uuid language plpgsql as $$
begin
  if p_local like 'bo%' then return t.pedido(p_local,p_at,0,p_monto,'express'); end if;
  return t.pedido(p_local,p_at,p_monto);
end $$;

create function t.limpiar() returns void language plpgsql as $$
begin
  delete from public.marketplace_weekly_cut_items;
  delete from public.marketplace_weekly_cuts;
  delete from public.marketplace_express_payout_items;
  update public.marketplace_express_payouts set carried_to=null;
  delete from public.marketplace_express_payouts;
  delete from public.marketplace_order_items;
  delete from public.marketplace_order_financials;
  delete from public.marketplace_orders;
  delete from public.marketplace_cut_schedules;
  delete from public.test_log;
end $$;

-- Lo que manda el panel: el resumen, reducido a los locales elegidos.
create function t.esperado(p_resumen jsonb, p_locales text[]) returns jsonb language sql as $$
  select coalesce(jsonb_agg(jsonb_build_object('merchant_id',m->>'merchant_id',
    'orders',jsonb_array_length(m->'orders'),'amount',m->'amount')),'[]'::jsonb)
  from jsonb_array_elements(p_resumen->'merchants') m
  where (m->>'merchant_id')::uuid in (select t.id(x) from unnest(p_locales) x)
$$;
create function t.resumen(p_zona text) returns jsonb language plpgsql
as $$ begin return public.admin_marketplace_open_orders_v1(t.id(p_zona),'production'); end $$;
