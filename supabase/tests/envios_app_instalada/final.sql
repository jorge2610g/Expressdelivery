select t.ok(pg_get_functiondef('public.app_zone_context_v3(numeric,numeric,text,text)'::regprocedure) = d, 'volver atrás deja la función idéntica') from t.funcion;
select t.ok(t.app_1630(1) = 'fuera de una zona activa', 'volver atrás restaura lo de antes');
