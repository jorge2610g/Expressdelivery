-- Las motos simuladas de Prueba ya pueden salir en el mapa de envíos. Nunca
-- contestan, así que el turno les toca después de cualquier conductor real.
create or replace function public.is_simulated_driver_v1(p_driver_id uuid)
returns boolean
language sql
stable security definer
set search_path to 'public'
as $function$
  select exists(select 1 from auth.users a
    where a.id=p_driver_id and a.email like 'sim-%@example.invalid');
$function$;
revoke all on function public.is_simulated_driver_v1(uuid) from public, anon, authenticated;

do $do$
declare
  v_def text := pg_get_functiondef('public.fixed_dispatch_advance_v1(uuid)'::regprocedure);
  v_old constant text := 'order by c.sin_senal, case when cfg.on_';
  v_new constant text := 'order by public.is_simulated_driver_v1(c.driver_id), c.sin_senal, case when cfg.on_';
begin
  if position(v_new in v_def) > 0 then return; end if;
  if position(v_old in v_def) = 0 then
    raise exception 'fixed_dispatch_advance_v1 cambió: revisar el orden del despacho';
  end if;
  execute replace(v_def, v_old, v_new);
end
$do$;
