-- movs: '+20 cupon', '-1 gasto', '-10 retiro', etc., en orden.
create function public.caso(p_nombre text, p_movs text[], p_retirable numeric, p_non numeric,
  p_pend numeric default 0, p_ret numeric default 0) returns void language plpgsql as $$
declare u uuid := gen_random_uuid(); m text; i int := 0; a numeric; c text; t uuid; r jsonb; s numeric := 0;
begin
  foreach m in array p_movs loop
    i := i + 1; a := split_part(m,' ',1)::numeric; c := split_part(m,' ',2); s := s + a;
    insert into wallet_transactions(user_id,amount,reference,created_at) values (u,a,case c
      when 'cupon' then 'benefit:coupon:x' when 'barrio' then 'zone_extra:Pompeya'
      when 'reto' then 'benefit:challenge:x' when 'referido' then 'benefit:driver-referral:x'
      when 'recarga' then 'Recarga pasarela:x' when 'sinref' then null else c end,
      now() + i * interval '1 minute') returning id into t;
    if c = 'retiro' then insert into wallet_withdrawal_requests(user_id,amount,status,wallet_transaction_id) values (u,-a,'paid',t); end if;
  end loop;
  insert into wallet_country_accounts values (u,'BO','production',s);
  if p_pend > 0 then insert into wallet_withdrawal_requests(user_id,amount,status) values (u,p_pend,'pending'); end if;
  if p_ret > 0 then insert into retenido values (u,p_ret); end if;
  r := driver_withdrawable_v1(u,'BO','production');
  if (r->>'retirable')::numeric <> p_retirable or (r->>'non_retirable')::numeric <> p_non then
    raise exception 'FALLA %: esperaba % / %, dio %', p_nombre, p_retirable, p_non, r; end if;
  raise notice 'ok %', p_nombre;
end $$;
select caso('sin movimientos', '{}', 0, 0);
select caso('cupón o viaje gratis', '{"20 cupon"}', 20, 0);
select caso('barrio, reto, referido y recarga no se retiran',
  '{"20 cupon","2 barrio","5 reto","6 referido","10 recarga","4 incentivo","1 sinref"}', 20, 28);
select caso('premio después de gastar el cupón', '{"20 cupon","-20 gasto","10 reto"}', 0, 10);
select caso('recarga después de gastar el cupón', '{"20 cupon","-20 gasto","10 recarga"}', 0, 10);
select caso('el gasto usa primero lo no retirable', '{"20 cupon","10 reto","-12 gasto"}', 18, 0);
select caso('retiro pagado sale de los cupones', '{"20 cupon","10 reto","-15 retiro"}', 5, 10);
select caso('retiro pendiente', '{"11 cupon","4 barrio"}', 0, 4, 11);
select caso('retenido usa primero lo no retirable', '{"20 cupon","5 recarga"}', 17, 0, 0, 8);
select caso('la recarga paga la deuda', '{"-5 gasto","10 recarga","8 cupon"}', 8, 5);
select caso('el cupón paga la deuda', '{"-5 gasto","8 cupon"}', 3, 0);
select caso('corrección de cupón', '{"8 cupon","4 barrio","-3 cupon"}', 5, 4);
select caso('saldo negativo', '{"3 cupon","-9 gasto"}', 0, 0);
do $$ begin
  if has_function_privilege('authenticated','public.driver_wallet_parts_v1(uuid,text,text)','execute')
    then raise exception 'FALLA: driver_wallet_parts_v1 no debe ser pública'; end if; end $$;
