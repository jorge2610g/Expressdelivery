insert into t.antes select c, public.app_zone_context_v3(c, 0, 'passenger', 'production'), public.app_zone_context_v3(c, 0, 'driver', 'production') from unnest(array[1, 2]) c;
select t.ok(t.app_1630(1) = 'fuera de una zona activa', 'antes: la 1.6.30 no deja confirmar en Iquique');
select t.ok(t.app_1630(2) = 'motorcycle', 'antes: en Trinidad sí');
create table t.funcion as select pg_get_functiondef('public.app_zone_context_v3(numeric,numeric,text,text)'::regprocedure) d;
