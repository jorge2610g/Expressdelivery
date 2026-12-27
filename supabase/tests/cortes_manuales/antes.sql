-- Cortes hechos con las funciones anteriores, antes de aplicar la migración nueva.
select t.pedido('cl-a',now()-interval '20 days',120);
select t.pedido('cl-b',now()-interval '20 days',80);
select t.venta('bo-a',now()-interval '20 days',300);
select t.pedido('bo-b',now()-interval '20 days',45,0,'driver');
select t.ok(public.marketplace_generate_closed_weekly_cuts()=4,'cortes previos');
create table t.antes_cl as select to_jsonb(c) j from public.marketplace_weekly_cuts c;
create table t.antes_bo as select to_jsonb(c) j from public.marketplace_express_payouts c;
