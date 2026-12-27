\set QUIET 1
\pset tuples_only on
\o /dev/null

-- 0. Aplicar la migración no cambió los cortes que ya existían.
select t.ok((select count(*) from t.antes_cl)=2 and (select count(*) from t.antes_bo)=2,'había cortes previos');
select t.ok(not exists(select 1 from t.antes_cl a join public.marketplace_weekly_cuts c on c.id=(a.j->>'id')::uuid
  where to_jsonb(c)-'cutoff_at'-'origin'-'created_by' <> a.j
    or c.origin<>'automatic' or c.cutoff_at is not null),'cortes de Chile intactos');
select t.ok(not exists(select 1 from t.antes_bo a join public.marketplace_express_payouts c on c.id=(a.j->>'id')::uuid
  where to_jsonb(c)-'cutoff_at'-'origin'-'created_by' <> a.j
    or c.origin<>'automatic' or c.cutoff_at is not null),'cortes de Bolivia intactos');
select t.ok((select schedule from cron.job where jobname='express-marketplace-weekly-cuts')='0 5 * * *','cron diario');
select t.ok(to_regprocedure('public.marketplace_generate_express_payouts_v1(timestamptz)') is null,'función vieja eliminada');
select t.ok(public.marketplace_generate_closed_weekly_cuts()=0,'el cron no duplica lo previo');
\echo ok 0 cortes previos intactos

create procedure t.automatico(z text) language plpgsql as $$
declare v_tz text; v_lun timestamp:='2026-03-02 00:00'; v_now timestamptz; o1 uuid; o2 uuid; c record;
begin
  perform t.limpiar(); perform t.como('super');
  select timezone into v_tz from public.service_zones where id=t.id(z);
  v_now:=(v_lun+interval '1 hour') at time zone v_tz;
  o1:=t.venta(z||'-a',(v_lun-interval '30 minutes') at time zone v_tz,100);  -- domingo 23:30
  o2:=t.venta(z||'-a',(v_lun+interval '30 minutes') at time zone v_tz,200);  -- lunes 00:30
  perform t.venta(z||'-b',(v_lun-interval '3 days') at time zone v_tz,50);
  perform t.ok(public.marketplace_generate_due_cuts_v1(v_now)=2,z||' automático del lunes');
  select * into c from t.cortes where merchant_id=t.id(z||'-a');
  perform t.ok(c.pedidos=1 and c.amount=100 and c.origin='automatic' and c.created_by is null
    and c.week_start=date '2026-02-23' and c.week_end=date '2026-03-02'
    and c.cutoff_at=v_lun at time zone v_tz,z||' domingo 23:30 entra, lunes 00:30 no: '||to_jsonb(c)::text);
  perform t.ok(public.marketplace_generate_due_cuts_v1(v_now)=0
    and public.marketplace_generate_due_cuts_v1(v_now+interval '3 days')=0,z||' repetirlo no duplica');
  perform t.ok(public.marketplace_generate_due_cuts_v1(v_now+interval '7 days')=1,z||' el siguiente lunes');
  select * into c from t.cortes where merchant_id=t.id(z||'-a') order by cutoff_at desc limit 1;
  perform t.ok(c.amount=200 and c.week_start=date '2026-03-02' and c.week_end=date '2026-03-09',z||' semana siguiente');
end $$;

create procedure t.cambio_dia(z text) language plpgsql as $$
declare v_tz text; v_wd int; v_hoy date; v_prox date; s jsonb; v_lim timestamptz; v_eff timestamptz;
begin
  perform t.limpiar(); perform t.como('super');
  select timezone into v_tz from public.service_zones where id=t.id(z);
  v_hoy:=(now() at time zone v_tz)::date;
  -- Se elige el día de hoy (o mañana si hoy es lunes, el de siempre).
  v_wd:=extract(isodow from v_hoy)::int; if v_wd=1 then v_wd:=2; end if;
  s:=public.admin_marketplace_cut_schedule_v1(t.id(z),'production');
  perform t.ok(s->>'weekday'='1' and (s->>'can_edit')::boolean,z||' lunes por defecto');
  s:=public.admin_marketplace_cut_schedule_set_v1(t.id(z),'production',1);
  perform t.ok(not exists(select 1 from public.marketplace_cut_schedules),'mismo día no toca nada');
  perform t.venta(z||'-a',now()-interval '10 days',100);
  s:=public.admin_marketplace_cut_schedule_set_v1(t.id(z),'production',v_wd);
  v_prox:=(s->>'next_cut')::date;
  perform t.ok(s->>'weekday'=v_wd::text and v_prox>v_hoy and v_prox<=v_hoy+7
    and extract(isodow from v_prox)=v_wd,z||' próximo corte '||s::text);
  select effective_from into v_eff from public.marketplace_cut_schedules;
  perform public.admin_marketplace_cut_schedule_set_v1(t.id(z),'production',v_wd);
  perform t.ok((select effective_from from public.marketplace_cut_schedules)=v_eff,'no toca effective_from');
  perform t.ok((select count(*) from public.test_log where entity='marketplace_cut_schedule')=1,'registro del cambio');
  perform t.ok(public.marketplace_generate_due_cuts_v1(now())=0,z||' sin corte inmediato');
  v_lim:=v_prox::timestamp at time zone v_tz;
  perform t.ok(public.marketplace_generate_due_cuts_v1(v_lim-interval '1 minute')=0,z||' antes del día nuevo');
  perform t.ok(public.marketplace_generate_due_cuts_v1(v_lim+interval '1 minute')=1,z||' cierra el día nuevo');
  perform t.ok((select cutoff_at from t.cortes)=v_lim,z||' límite');
  perform t.falla(format('select public.admin_marketplace_cut_schedule_set_v1(%L,''production'',8)',t.id(z)),'Elige un día');
end $$;

create procedure t.manual(z text) language plpgsql as $$
declare v_tz text; r jsonb; e jsonb; a jsonb; c record; v_next timestamptz; v_call text; r2 jsonb; s jsonb;
begin
  perform t.limpiar(); perform t.como('super');
  select timezone into v_tz from public.service_zones where id=t.id(z);
  perform t.venta(z||'-a',now()-interval '40 days',100);
  perform t.venta(z||'-a',now()-interval '2 hours',60);
  perform t.venta(z||'-b',now()-interval '2 hours',70);
  r:=t.resumen(z);
  perform t.ok(r->>'mode'=case when z='bo' then 'express_pays' else 'merchant_pays' end
    and r->>'currency' is not null and r->'schedule'->>'weekday'='1'
    and jsonb_array_length(r->'merchants')=2 and r->'merchants'->0->>'merchant_name'='Local A'
    and (r->'merchants'->0->>'amount')::numeric=160 and (r->'merchants'->0->>'carried_in')::numeric=0
    and (r->'merchants'->0->'orders'->0->>'due')::numeric=60,z||' resumen '||r::text);
  e:=t.esperado(r,array[z||'-a']);

  -- Monto cambiado, número cambiado, vencido, futuro, vacío y repetido: no dejan nada.
  v_call:=format('select public.admin_marketplace_make_cut_v1(%L,''production'',%%L,%%L)',t.id(z));
  perform t.falla(format(v_call,r->>'as_of',jsonb_set(e,'{0,amount}','161')),'Las cuentas cambiaron');
  perform t.falla(format(v_call,r->>'as_of',jsonb_set(e,'{0,orders}','1')),'Las cuentas cambiaron');
  perform t.falla(format(v_call,now()-interval '31 minutes',e),'El resumen venció');
  perform t.falla(format(v_call,now()+interval '1 minute',e),'El resumen venció');
  perform t.falla(format(v_call,r->>'as_of','[]'),'Elige al menos un local');
  perform t.falla(format(v_call,r->>'as_of',e||e),'no es válida');
  perform t.ok(not exists(select 1 from t.cortes) and not exists(select 1 from public.test_log),z||' nada quedó');

  a:=public.admin_marketplace_make_cut_v1(t.id(z),'production',(r->>'as_of')::timestamptz,e);
  perform t.ok(a->>'created'='1',z||' creado');
  select * into c from t.cortes;
  perform t.ok(c.merchant_id=t.id(z||'-a') and c.amount=160 and c.pedidos=2 and c.origin='manual'
    and c.created_by=t.id('super') and c.cutoff_at>=(r->>'as_of')::timestamptz
    and c.week_end=(now() at time zone v_tz)::date+1
    and c.week_start=((now()-interval '40 days') at time zone v_tz)::date,z||' corte manual '||to_jsonb(c)::text);
  perform t.ok((select count(*) from public.test_log where action='manual_cut'
    and details->>'channel'='production' and (details->'cuts'->0->>'amount')::numeric=160)=1,'registro manual');
  perform t.ok(t.resumen(z)->'merchants'->0->>'merchant_id'=t.id(z||'-b')::text,z||' el no elegido sigue pendiente');
  perform t.falla(format(v_call,r->>'as_of',e),'Ese corte ya se hizo');

  -- Lo entregado después entra en el siguiente automático, aunque sea la misma semana.
  perform t.venta(z||'-a',now(),25);
  v_next:=((public.admin_marketplace_cut_schedule_v1(t.id(z),'production')->>'next_cut')::date::timestamp)
    at time zone v_tz + interval '1 hour';
  perform t.ok(public.marketplace_generate_due_cuts_v1(v_next)=2,z||' automático tras manual');
  select * into c from t.cortes where merchant_id=t.id(z||'-a') and origin='automatic';
  perform t.ok(c.amount=25 and c.pedidos=1 and c.week_start=(now() at time zone v_tz)::date
    and c.week_end>c.week_start,z||' posterior al manual '||to_jsonb(c)::text);

  -- Lo que se ve del corte cerrado sale de la foto, no de los saldos actuales.
  select id into c from t.cortes where origin='manual';
  update public.marketplace_order_financials set merchant_owes_express=0,express_owes_merchant=0;
  s:=public.admin_marketplace_cut_charges_v1(c.id);
  perform t.ok(jsonb_array_length(s->'orders')=2 and (s->'orders'->0->>'due')::numeric=60
    and (s->'orders'->1->>'due')::numeric=100,z||' cobros del corte '||s::text);
end $$;

create procedure t.permisos(z text) language plpgsql as $$
declare r jsonb; v_cut uuid; v_set text; v_make text; who text; v_open text;
begin
  perform t.limpiar(); perform t.como('super');
  perform t.venta(z||'-a',now()-interval '1 hour',100);
  r:=t.resumen(z);
  v_set:=format('select public.admin_marketplace_cut_schedule_set_v1(%L,''production'',3)',t.id(z));
  v_make:=format('select public.admin_marketplace_make_cut_v1(%L,''production'',%L,%L)',
    t.id(z),r->>'as_of',t.esperado(r,array[z||'-a']));
  v_open:=format('select public.admin_marketplace_open_orders_v1(%L,''production'')',t.id(z));
  -- El operador ve pero no cambia.
  perform t.como('operador');
  perform t.ok(t.resumen(z)->'schedule'->>'can_edit'='false','operador ve');
  perform t.falla(v_set,'Solo el administrador principal');
  perform t.falla(v_make,'Solo el administrador principal');
  -- Otra zona, sin sesión y un local.
  foreach who in array array['zonal','local',''] loop
    perform t.como(who);
    perform t.falla(v_set,'No autorizado'); perform t.falla(v_make,'No autorizado');
    perform t.falla(v_open,'No autorizado');
    perform t.falla(format('select public.admin_marketplace_cut_schedule_v1(%L,''production'')',t.id(z)),'No autorizado');
  end loop;
  -- Entorno no permitido.
  perform t.como('solo-prod');
  perform t.falla(replace(v_set,'production','preview'),'No autorizado');
  perform t.falla(replace(v_make,'production','preview'),'No autorizado');
  perform t.falla(replace(v_open,'production','preview'),'No autorizado');
  perform t.ok(not exists(select 1 from t.cortes) and not exists(select 1 from public.marketplace_cut_schedules),'nada cambió');
  perform t.como('super'); execute v_make; select id into v_cut from t.cortes;
  foreach who in array array['zonal','local',''] loop
    perform t.como(who);
    perform t.falla(format('select public.admin_marketplace_cut_charges_v1(%L)',v_cut),'No autorizado');
  end loop;
end $$;

create procedure t.pagados(z text) language plpgsql as $$
declare v_foto jsonb; v_paid uuid; v_review uuid; r jsonb; v_path text;
begin
  perform t.limpiar(); perform t.como('super');
  perform t.venta(z||'-a',now()-interval '30 days',100);
  perform public.marketplace_generate_due_cuts_v1(now()-interval '20 days');
  perform t.venta(z||'-a',now()-interval '10 days',40);
  r:=t.resumen(z);
  perform public.admin_marketplace_make_cut_v1(t.id(z),'production',(r->>'as_of')::timestamptz,t.esperado(r,array[z||'-a']));
  select id into v_paid from t.cortes where origin='manual';
  select id into v_review from t.cortes where origin='automatic';
  if z='cl' then
    perform t.como('local');
    perform public.marketplace_report_weekly_cut(v_paid,'REF-0001','transfer',null);
    perform public.marketplace_report_weekly_cut(v_review,'REF-0002','transfer',null);
    perform t.como('super');
    perform public.admin_marketplace_review_weekly_cut(v_paid,true);
    perform t.ok((select status from t.cortes where id=v_paid)='paid','aprobar un corte manual');
  else
    v_path:='pago/'||v_paid||'/foto.jpg';
    insert into storage.objects values('merchant-payouts',v_path);
    perform public.admin_express_payout_paid_v1(v_paid,v_path,null);
  end if;
  select jsonb_agg(to_jsonb(c) order by c.id) into v_foto from t.cortes c;
  perform t.venta(z||'-a',now()-interval '1 hour',15);
  r:=t.resumen(z);
  perform t.ok(jsonb_array_length(r->'merchants'->0->'orders')=1,z||' lo ya cortado no vuelve');
  perform public.admin_marketplace_make_cut_v1(t.id(z),'production',(r->>'as_of')::timestamptz,t.esperado(r,array[z||'-a']));
  perform public.marketplace_generate_due_cuts_v1(now()+interval '8 days');
  perform t.ok((select jsonb_agg(to_jsonb(c) order by c.id) from t.cortes c where id in (v_paid,v_review))=v_foto,
    z||' pagados y en revisión intactos');
  perform t.ok((select count(*) from t.cortes)=3,z||' un corte nuevo');
end $$;

call t.automatico('cl'); \echo ok 1 CL automático, hora local y sin duplicar
call t.automatico('bo'); \echo ok 1 BO automático, hora local y sin duplicar
call t.cambio_dia('cl'); \echo ok 2 CL cambio de día
call t.cambio_dia('bo'); \echo ok 2 BO cambio de día
call t.manual('cl'); \echo ok 3 CL manual, doble pulsación, resumen cambiado, pedido posterior
call t.manual('bo'); \echo ok 3 BO manual, doble pulsación, resumen cambiado, pedido posterior
call t.permisos('cl'); \echo ok 4 CL permisos
call t.permisos('bo'); \echo ok 4 BO permisos
call t.pagados('cl'); \echo ok 5 CL pagados y en revisión
call t.pagados('bo'); \echo ok 5 BO pagados y en revisión

-- 6. Bolivia: saldo en contra.
do $$
declare r jsonb; c record; v_neg uuid; v_path text;
begin
  perform t.limpiar(); perform t.como('super');
  perform t.pedido('bo-a',now()-interval '15 days',30,0,'driver');
  perform t.ok(public.marketplace_generate_due_cuts_v1(now()-interval '7 days')=1,'corte en contra');
  select * into c from public.marketplace_express_payouts;
  v_neg:=c.id;
  perform t.ok(c.amount=-30 and c.status='carried','en contra '||to_jsonb(c)::text);
  perform t.venta('bo-a',now()-interval '1 hour',100);
  r:=t.resumen('bo');
  perform t.ok((r->'merchants'->0->>'carried_in')::numeric=-30 and (r->'merchants'->0->>'amount')::numeric=70,'resumen con saldo');
  perform public.admin_marketplace_make_cut_v1(t.id('bo'),'production',(r->>'as_of')::timestamptz,t.esperado(r,array['bo-a']));
  select * into c from public.marketplace_express_payouts where origin='manual';
  perform t.ok(c.amount=70 and c.carried_in=-30 and c.status='pending'
    and (select carried_to from public.marketplace_express_payouts where id=v_neg)=c.id,'saldo descontado una vez');
  v_path:='pago/'||c.id||'/foto.jpg';
  insert into storage.objects values('merchant-payouts',v_path);
  perform public.admin_express_payout_paid_v1(c.id,v_path,null);
  perform t.ok(not exists(select 1 from public.marketplace_order_financials
    where merchant_owes_express<>0 or express_owes_merchant<>0),'pago salda la cadena');
end $$;
\echo ok 6 BO saldo en contra

-- 7. El desglose siempre suma lo cobrado.
create procedure t.desglose(z text) language plpgsql as $$
declare o uuid; r jsonb; x jsonb; v_open jsonb; v_closed jsonb; v_id uuid; n int:=0;
begin
  perform t.limpiar(); perform t.como('super');
  -- Regla nueva: comisión 90 + uso de la app 50 + donación 20 + envío (200+30-180) y 7 de otros.
  o:=t.pedido(z||'-a',now()-interval '5 hours',217,0,'merchant');
  update public.marketplace_orders set express_commission_amount=90,customer_service_fee=50,
    donation_amount=20,customer_delivery_fee=200,priority_fee=30,driver_payout=180 where id=o;
  insert into public.marketplace_order_items(order_id,quantity,modifiers_total) values(o,2,15),(o,1,5);
  -- Efectivo del repartidor con la regla nueva.
  o:=t.pedido(z||'-a',now()-interval '4 hours',140,0,'driver');
  update public.marketplace_orders set express_commission_amount=90,customer_service_fee=50 where id=o;
  -- Regla antigua: sin porcentaje, comisión y donación en 0.
  o:=t.pedido(z||'-a',now()-interval '3 hours',65,0,'merchant');
  update public.marketplace_orders set express_commission_percent=null,express_commission_amount=null,
    customer_service_fee=40,donation_amount=10,customer_delivery_fee=100,driver_payout=75 where id=o;
  if z='bo' then
    o:=t.pedido('bo-a',now()-interval '2 hours',0,810,'express');
    update public.marketplace_orders set customer_service_fee=50,donation_amount=20,
      customer_delivery_fee=200,driver_payout=100 where id=o;
  end if;
  r:=t.resumen(z); v_open:=r->'merchants'->0->'orders';
  for x in select * from jsonb_array_elements(v_open) loop
    n:=n+1;
    perform t.ok((x->>'commission')::numeric+(x->>'service_fee')::numeric+(x->>'donation')::numeric
      +(x->>'delivery')::numeric+(x->>'other')::numeric=(x->>'charged')::numeric,'invariante '||x::text);
  end loop;
  perform t.ok(n=case when z='bo' then 4 else 3 end,'pedidos del desglose');
  -- Más nuevo primero.
  x:=v_open->(n-1);
  perform t.ok((x->>'commission')::numeric=90 and (x->>'service_fee')::numeric=50 and (x->>'donation')::numeric=20
    and (x->>'delivery')::numeric=50 and (x->>'other')::numeric=7 and (x->>'charged')::numeric=217
    and (x->>'extras')::numeric=35 and (x->>'products')::numeric=900 and (x->>'commission_percent')::numeric=10
    and (x->>'due')::numeric=case when z='bo' then -217 else 217 end,'regla nueva '||x::text);
  x:=v_open->(n-3);
  perform t.ok((x->>'commission')::numeric=0 and (x->>'donation')::numeric=0 and (x->>'service_fee')::numeric=40
    and (x->>'delivery')::numeric=25 and (x->>'other')::numeric=0 and x->>'commission_percent' is null,'regla antigua '||x::text);
  if z='bo' then
    x:=v_open->0;
    perform t.ok((x->>'charged')::numeric=90 and (x->>'commission')::numeric=90 and (x->>'service_fee')::numeric=0
      and (x->>'donation')::numeric=0 and (x->>'delivery')::numeric=0 and (x->>'other')::numeric=0
      and (x->>'due')::numeric=810,'collector express '||x::text);
    perform t.ok((r->'merchants'->0->>'amount')::numeric=810-217-140-65,'neto');
  else
    perform t.ok((r->'merchants'->0->>'amount')::numeric=217+140+65,'neto');
  end if;
  perform public.admin_marketplace_make_cut_v1(t.id(z),'production',(r->>'as_of')::timestamptz,t.esperado(r,array[z||'-a']));
  select id into v_id from t.cortes;
  v_closed:=public.admin_marketplace_cut_charges_v1(v_id)->'orders';
  perform t.ok(v_closed=v_open,'el corte cerrado muestra lo mismo');
end $$;
call t.desglose('cl');
call t.desglose('bo');
\echo ok 7 invariante del desglose

-- 8. Lo que leen los locales, y el panel de siempre.
do $$
declare s jsonb; w jsonb; v_today date:=(now() at time zone 'America/Santiago')::date;
begin
  perform t.limpiar(); perform t.como('super');
  perform t.venta('cl-a',now()-interval '1 hour',100);
  perform t.venta('bo-a',now()-interval '1 hour',100);
  perform t.ok((public.admin_marketplace_settlements_v1(t.id('cl'),'production')->'open_week'->0->>'amount')::numeric=100,'semana en curso');
  s:=t.resumen('cl');
  perform public.admin_marketplace_make_cut_v1(t.id('cl'),'production',(s->>'as_of')::timestamptz,t.esperado(s,array['cl-a']));
  perform t.como('local');
  w:=public.marketplace_merchant_weekly_cuts(t.id('cl-a'),'production');
  perform t.ok((w->0->>'week_end')::date=v_today,'el local ve el último día incluido '||w::text);
  s:=public.marketplace_merchant_settlement_v1(t.id('cl-a'),'production');
  perform t.ok(s->>'mode'='merchant_pays' and s->'schedule'->>'weekday'='1' and s->'schedule'->>'next_cut' is not null
    and (select count(*) from jsonb_object_keys(s))=2,'schedule CL '||s::text);
  s:=public.marketplace_merchant_settlement_v1(t.id('bo-a'),'production');
  perform t.ok(s->>'mode'='express_pays' and s->'schedule'->>'weekday'='1' and (s->'open'->0->>'amount')::numeric=100,'schedule BO '||s::text);
  perform t.ok(position('service_fee' in s::text||w::text)=0,'sin desglose para el local');
end $$;
\echo ok 8 vistas del local

-- 9. Permisos de ejecución.
do $$
declare f record; n int:=0; m int:=0;
begin
  for f in select p.oid,p.proname from pg_proc p where p.pronamespace='public'::regnamespace
    and p.proname in ('marketplace_merchant_open_orders_v1','marketplace_cut_open_orders_v1','marketplace_cut_limit_v1',
      'marketplace_cut_schedule_json_v1','marketplace_close_cuts_v1','marketplace_generate_due_cuts_v1',
      'marketplace_generate_closed_weekly_cuts','marketplace_cut_admin_check_v1','marketplace_cut_order_json_v1') loop
    n:=n+1;
    perform t.ok(not has_function_privilege('authenticated',f.oid,'execute')
      and not has_function_privilege('anon',f.oid,'execute'),'interna cerrada: '||f.proname);
  end loop;
  for f in select p.oid,p.proname from pg_proc p where p.pronamespace='public'::regnamespace
    and p.proname in ('admin_marketplace_cut_schedule_v1','admin_marketplace_cut_schedule_set_v1',
      'admin_marketplace_open_orders_v1','admin_marketplace_make_cut_v1','admin_marketplace_cut_charges_v1') loop
    m:=m+1;
    perform t.ok(has_function_privilege('authenticated',f.oid,'execute')
      and not has_function_privilege('anon',f.oid,'execute'),'RPC del panel: '||f.proname);
  end loop;
  perform t.ok(n=9 and m=5,'todas revisadas');
  perform t.ok(not has_table_privilege('authenticated','public.marketplace_cut_schedules','select')
    and (select relrowsecurity from pg_class where oid='public.marketplace_cut_schedules'::regclass),'tabla cerrada');
end $$;
\echo ok 9 privilegios
