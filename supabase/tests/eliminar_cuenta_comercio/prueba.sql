create function pg_temp.ok(p_cond boolean, p_que text) returns void language plpgsql as $$
begin if p_cond is not true then raise exception 'FALLA: %', p_que; end if; end $$;
create function pg_temp.id(n int) returns uuid language sql as $$
  select ('00000000-0000-0000-0000-' || lpad(n::text, 12, '0'))::uuid $$;
create function pg_temp.cuenta(n int) returns void language sql as $$
  insert into auth.users(id, email) values (pg_temp.id(n), 'u' || n || '@x.test');
  insert into public.users(id, full_name, phone) values (pg_temp.id(n), 'Persona ' || n, '7000' || n);
  insert into auth.sessions values (pg_temp.id(n));
  insert into auth.refresh_tokens values (pg_temp.id(n)::text);
$$;
create function pg_temp.local(n int, p_nombre text) returns void language sql as $$
  insert into public.marketplace_merchants(id, zone_id, name, address, image_url)
  values (pg_temp.id(n), pg_temp.id(900), p_nombre, 'Calle 1',
    'https://x.test/storage/v1/object/public/marketplace-merchant-applications/u/' || n || '.jpg');
$$;
create function pg_temp.codigos(n int) returns text language sql as $$
  select coalesce(string_agg(b ->> 'code', ',' order by b ->> 'code'), '')
  from jsonb_array_elements(public.merchant_account_delete_check_v1(pg_temp.id(n)) -> 'blocks') b $$;

insert into public.service_zones values (pg_temp.id(900), 'CLP', 'CL');

-- 1. Único dueño: el local se cierra, se borra lo suyo y la cuenta vacía desaparece.
select pg_temp.cuenta(1);
select pg_temp.local(101, 'Solo mío');
insert into public.marketplace_merchant_users values (pg_temp.id(101), pg_temp.id(1), 'owner');
insert into public.marketplace_products(id, merchant_id, name) values (pg_temp.id(201), pg_temp.id(101), 'Vendido'),
  (pg_temp.id(202), pg_temp.id(101), 'Sin ventas');
insert into public.marketplace_merchant_bank_accounts values (pg_temp.id(101));
insert into public.marketplace_merchant_mp_credentials values (pg_temp.id(101));
insert into public.marketplace_merchant_payout_qr values (pg_temp.id(101), 'qr/101.png');
-- La cuenta temporal del panel no cuenta como otro dueño.
select pg_temp.cuenta(9);
insert into public.account_runtime_bindings values (pg_temp.id(9), 'production', 'restaurant_panel_access');
insert into public.marketplace_merchant_users values (pg_temp.id(101), pg_temp.id(9), 'owner');
select pg_temp.ok(pg_temp.codigos(9) = 'support_access', 'la cuenta temporal no se borra');
-- Un pedido viejo entregado, de otro cliente.
select pg_temp.cuenta(2);
insert into public.marketplace_orders(id, customer_id, merchant_id, status)
  values (pg_temp.id(301), pg_temp.id(2), pg_temp.id(101), 'delivered');
insert into public.marketplace_order_items values (pg_temp.id(301), pg_temp.id(201), 'Vendido');
select pg_temp.ok((public.merchant_account_delete_check_v1(pg_temp.id(1)) -> 'closes_merchants') = '["Solo mío"]', 'se cierra');
select pg_temp.ok((public.merchant_account_delete_check_v1(pg_temp.id(1)) ->> 'also_express') = 'false', 'no usa Express');
create temp table r1 as select public.merchant_account_delete_v1(pg_temp.id(1)) as r;
select pg_temp.ok((select r ->> 'account' from r1) = 'deleted', 'cuenta vacía se borra');
select pg_temp.ok((select r -> 'files' from r1) @> '[{"bucket":"merchant-payouts","path":"qr/101.png"},{"bucket":"marketplace-merchant-applications","path":"u/101.jpg"}]', 'archivos');
select pg_temp.ok(not exists (select 1 from auth.users where id = pg_temp.id(1)), 'sin auth');
select pg_temp.ok((select name = 'Local eliminado' and not active and open_override is false and address is null
  and image_url is null from public.marketplace_merchants where id = pg_temp.id(101)), 'local vaciado');
select pg_temp.ok((select name = 'Producto eliminado' and not active from public.marketplace_products where id = pg_temp.id(201)), 'producto vendido se vacía');
select pg_temp.ok(not exists (select 1 from public.marketplace_products where id = pg_temp.id(202)), 'producto sin ventas se borra');
select pg_temp.ok((select product_name from public.marketplace_order_items) = 'Vendido', 'el pedido antiguo sigue igual');
select pg_temp.ok(not exists (select 1 from public.marketplace_merchant_bank_accounts)
  and not exists (select 1 from public.marketplace_merchant_mp_credentials)
  and not exists (select 1 from public.marketplace_merchant_users where merchant_id = pg_temp.id(101)), 'cobros y accesos');
select pg_temp.ok(exists (select 1 from public.admin_audit_log where action = 'merchant_account_deleted'
  and details -> 'closed_merchants' -> 0 ->> 'name' = 'Solo mío'), 'auditoría');

-- 2. Dueño con otro dueño y 3. encargado: el local sigue.
select pg_temp.cuenta(3); select pg_temp.cuenta(4); select pg_temp.cuenta(5);
select pg_temp.local(102, 'Compartido');
insert into public.marketplace_merchant_users values (pg_temp.id(102), pg_temp.id(3), 'owner'),
  (pg_temp.id(102), pg_temp.id(4), 'owner'), (pg_temp.id(102), pg_temp.id(5), 'manager');
insert into public.marketplace_orders(id, customer_id, merchant_id, status)
  values (pg_temp.id(302), pg_temp.id(2), pg_temp.id(102), 'preparing');
select pg_temp.ok((public.merchant_account_delete_check_v1(pg_temp.id(5)) -> 'keeps_merchants') = '["Compartido"]', 'encargado');
select public.merchant_account_delete_v1(pg_temp.id(5));
select public.merchant_account_delete_v1(pg_temp.id(3));
select pg_temp.ok((select name = 'Compartido' and active and open_override is null from public.marketplace_merchants
  where id = pg_temp.id(102)), 'sigue abierto');
select pg_temp.ok((select count(*) from public.marketplace_merchant_users where merchant_id = pg_temp.id(102)) = 1, 'queda un dueño');

-- 4. Pedido en curso y 5. cobros pendientes bloquean sin cambiar nada.
select pg_temp.ok(pg_temp.codigos(4) = 'active_orders', 'pedido en curso');
do $$ begin
  perform public.merchant_account_delete_v1('00000000-0000-0000-0000-000000000004');
  raise exception 'FALLA: debía bloquear';
exception when others then
  if sqlerrm <> 'merchant_account_blocked' then raise; end if;
end $$;
select pg_temp.ok((select name from public.marketplace_merchants where id = pg_temp.id(102)) = 'Compartido'
  and exists (select 1 from auth.users where id = pg_temp.id(4)), 'nada cambió');
update public.marketplace_orders set status = 'cancelled' where id = pg_temp.id(302);
insert into public.marketplace_weekly_cuts(merchant_id, channel, amount, status)
  values (pg_temp.id(102), 'production', 1500, 'pending');
select pg_temp.ok(pg_temp.codigos(4) = 'pending_settlement', 'corte pendiente');
update public.marketplace_weekly_cuts set status = 'paid';
-- Comisión entregada que todavía no entró en un corte.
insert into public.marketplace_orders(id, customer_id, merchant_id, zone_id, status, completed_at)
  values (pg_temp.id(303), pg_temp.id(2), pg_temp.id(102), pg_temp.id(900), 'delivered', now());
insert into public.marketplace_order_financials values (pg_temp.id(303), 0, 250);
select pg_temp.ok(pg_temp.codigos(4) = 'pending_settlement', 'saldo sin cortar');
insert into public.marketplace_weekly_cut_items values (pg_temp.id(303));
select pg_temp.ok(pg_temp.codigos(4) = '', 'sin pendientes');
-- Envío en curso del local, saldo de billetera y administrador.
insert into public.ride_requests(id, status) values (pg_temp.id(401), 'searching');
insert into public.marketplace_courier_requests values (pg_temp.id(102), pg_temp.id(401), 'production');
select pg_temp.ok(pg_temp.codigos(4) = 'active_couriers', 'envío en curso');
update public.ride_requests set status = 'cancelled';
insert into public.wallet_accounts values (pg_temp.id(4), 10);
insert into public.admin_users values (pg_temp.id(4));
select pg_temp.ok(pg_temp.codigos(4) = 'admin,wallet_balance', 'billetera y admin');
delete from public.wallet_accounts; delete from public.admin_users;

-- 6. Cuenta con viajes: se anonimiza y el viaje se conserva.
insert into public.trips(passenger_id, status) values (pg_temp.id(4), 'in_progress');
select pg_temp.ok(pg_temp.codigos(4) = 'active_trip', 'viaje en curso');
update public.trips set status = 'completed';
insert into public.saved_addresses values (pg_temp.id(4));
insert into storage.objects values ('passenger-profile', pg_temp.id(4)::text || '/cara.jpg'),
  ('parcel-evidence', pg_temp.id(4)::text || '/prueba.jpg');
select pg_temp.ok((public.merchant_account_delete_check_v1(pg_temp.id(4)) ->> 'also_express') = 'true', 'también Express');
create temp table r4 as select public.merchant_account_delete_v1(pg_temp.id(4)) as r;
select pg_temp.ok((select r ->> 'account' from r4) = 'anonymized', 'anonimizada');
select pg_temp.ok((select jsonb_path_query_array(r, '$.files[*].bucket') from r4) ? 'passenger-profile'
  and not (select jsonb_path_query_array(r, '$.files[*].bucket') from r4) ? 'parcel-evidence', 'solo archivos personales');
select pg_temp.ok((select email = 'eliminado-' || pg_temp.id(4) || '@eliminado.invalid' and phone is null
  and encrypted_password = '' and banned_until > now() + interval '100 years' from auth.users where id = pg_temp.id(4)), 'auth sin datos');
select pg_temp.ok((select full_name = 'Cuenta eliminada' and phone is null and account_status = 'blocked'
  from public.users where id = pg_temp.id(4)), 'perfil sin datos');
select pg_temp.ok(not exists (select 1 from auth.sessions where user_id = pg_temp.id(4))
  and not exists (select 1 from auth.refresh_tokens where user_id = pg_temp.id(4)::text)
  and not exists (select 1 from public.saved_addresses), 'sin sesión ni direcciones');
select pg_temp.ok((select count(*) from public.trips) = 1, 'el viaje se conserva');
select pg_temp.ok((select name = 'Local eliminado' from public.marketplace_merchants where id = pg_temp.id(102)), 'último dueño cierra');

-- 7. Una clave sin cascada que no se revisa como historial: también se anonimiza.
create table public.beneficios (user_id uuid references public.users(id));
select pg_temp.cuenta(6);
insert into public.beneficios values (pg_temp.id(6));
select pg_temp.ok((public.merchant_account_delete_v1(pg_temp.id(6)) ->> 'account') = 'anonymized', 'clave sin cascada');
select pg_temp.ok((select count(*) from public.beneficios) = 1, 'se conserva');

-- 8. Solo service_role puede ejecutar.
select pg_temp.ok(not has_function_privilege(rol, f, 'execute'), rol || ' no ejecuta ' || f)
from unnest(array['anon', 'authenticated']) rol,
  unnest(array['public.merchant_account_delete_v1(uuid)', 'public.merchant_account_delete_check_v1(uuid)']) f;
select pg_temp.ok(has_function_privilege('service_role', 'public.merchant_account_delete_v1(uuid)', 'execute'), 'service_role');
