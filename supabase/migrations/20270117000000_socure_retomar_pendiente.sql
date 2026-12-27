-- Retomar la verificación de Socure que quedó a medias, en lugar de pagar otra.
-- `opened_at`: última vez que el conductor la abrió. El estado que ve la app es el de la última abierta, no el de la
-- última creada: si no, al retomar una antigua la app seguiría mirando otra.
alter table public.socure_docv_checks add column if not exists opened_at timestamptz;

do $$
declare d text; n text;
begin
  d := pg_get_functiondef('public.my_socure_docv_state_v1(uuid)'::regprocedure);
  if d like '%coalesce(x.opened_at, x.created_at)%' then return; end if;
  n := replace(d, 'order by x.created_at desc limit 1', 'order by coalesce(x.opened_at, x.created_at) desc limit 1');
  if n = d then raise exception 'my_socure_docv_state_v1 cambió: revisar'; end if;
  execute n;
end $$;
