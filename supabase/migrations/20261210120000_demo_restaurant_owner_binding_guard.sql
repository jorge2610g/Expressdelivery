-- Crear un restaurante demo fallaba con «La cuenta no pertenece al entorno de
-- este restaurante demo» cuando la cuenta del administrador está en otro entorno
-- que el demo (p. ej. admin de Producción creando un demo de Prueba): la función
-- lo agregaba como dueño y el guard lo rechazaba. Ahora el administrador solo se
-- agrega como dueño si su cuenta es del mismo entorno; si no, el demo se crea igual
-- y se asigna un dueño de prueba con «Asignar».
do $mig$
declare
  d text;
  d2 text;
begin
  select pg_get_functiondef(p.oid) into d
  from pg_proc p
  join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname='admin_marketplace_create_demo_restaurant';

  d2 := replace(
    d,
    E' insert into public.marketplace_merchant_users(merchant_id,user_id,role,active)\n values(v_merchant,auth.uid(),''owner'',true)\n on conflict(merchant_id,user_id) do update set\n   role=''owner'',active=true;\n',
    E' if exists(select 1 from public.account_runtime_bindings b\n    where b.user_id=auth.uid() and b.environment=p_channel) then\n   insert into public.marketplace_merchant_users(merchant_id,user_id,role,active)\n   values(v_merchant,auth.uid(),''owner'',true)\n   on conflict(merchant_id,user_id) do update set\n     role=''owner'',active=true;\n end if;\n'
  );
  if d2 = d then
    raise exception 'No se encontró el bloque a reemplazar';
  end if;
  execute d2;
end
$mig$;
