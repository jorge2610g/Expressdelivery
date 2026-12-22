-- Corrige 20261223160000: el reparto guarda su aviso «Actualización de delivery»
-- antes de actualizar el pedido, así que en ese momento el pedido todavía no
-- tiene la hora de esta operación y el repetido se seguía mandando.
do $do$
declare
  v_def text;
  v_new text;
begin
  v_def := pg_get_functiondef('public.push_is_redundant_v1(public.notifications)'::regprocedure);
  v_new := replace(v_def, 'd.updated_at = now() and o.updated_at = now())',
    'd.updated_at = now()' || E'\n' ||
    '          and (n.type = ''delivery_status'' or o.updated_at = now()))');
  if v_new = v_def then raise exception 'push_is_redundant_v1 cambió'; end if;
  execute v_new;
end;
$do$;
