create function public.ok(b boolean, que text) returns void language plpgsql as $$
begin if b is distinct from true then raise exception 'FALLA: %', que; end if; raise notice 'bien: %', que; end $$;
select ok((select count(*) = 1 and min(path) like '%0009/%' from service_deleted_account_files_v1()), 'al inicio solo lo que dejó la cuenta ya eliminada');
delete from auth.users where id = '00000000-0000-0000-0000-000000000001';
select ok((select count(*) = 3 from service_deleted_account_files_v1()), 'eliminar la cuenta pone sus fotos en la lista');
select ok(not exists(select 1 from service_deleted_account_files_v1() where path like '%0002/%' or bucket = 'parcel-evidence' or path like 'sin-cuenta%'), 'no toca cuentas vivas, entregas ni otras carpetas');
select deleted_account_files_tick_v1();
select ok((select count(*) = 1 from net.llamadas), 'el turno llama a la función');
-- Una cuenta viva en la lista por error no se toca.
insert into deleted_account_files_queue values ('00000000-0000-0000-0000-000000000002', now() - interval '1 hour');
select ok(not exists(select 1 from service_deleted_account_files_v1() where path like '%0002/%'), 'cuenta viva en la lista: no se borra');
update deleted_account_files_queue set created_at = now() - interval '1 hour';
delete from storage.objects where (bucket_id, name) in (select bucket, path from service_deleted_account_files_v1());
select service_deleted_account_files_done_v1();
select ok(not exists(select 1 from deleted_account_files_queue), 'al terminar la lista queda vacía');
select deleted_account_files_tick_v1();
select ok((select count(*) = 1 from net.llamadas), 'sin nada que borrar no llama');
select ok((select count(*) = 3 from storage.objects), 'queda lo que no era de la cuenta');
select ok(not has_function_privilege('authenticated', 'service_deleted_account_files_v1()', 'execute') and not has_table_privilege('anon', 'deleted_account_files_queue', 'select'), 'nada es público');
