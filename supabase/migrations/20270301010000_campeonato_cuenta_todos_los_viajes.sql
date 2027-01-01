-- Regla del propietario (2027-01-01): en el campeonato cuentan todos los viajes completados:
-- ofertados, de precio fijo, los que pone el precio el conductor y «Pedir sin destino».
-- Solo faltaba este último. Cuenta desde el 1 de enero (hora de Bolivia): el campeonato de
-- diciembre ya cerró y su tabla no cambia.
do $do$
declare
  f regprocedure; v text; n text; veces int; esperado int;
  viejo constant text := $a$r.pricing_mode is distinct from 'agreed'$a$;
  nuevo constant text := $b$(r.pricing_mode is distinct from 'agreed' or t.completed_at >= timestamptz '2027-01-01 04:00:00+00')$b$;
begin
  foreach f in array array[
    'public.championship_standings_v1(uuid,timestamptz)',
    'public.admin_driver_championship_ranking(uuid,text)',
    'public.admin_driver_championship_driver_trips(uuid,uuid,text)']::regprocedure[] loop
    v := pg_get_functiondef(f);
    veces := (length(v) - length(replace(v, viejo, ''))) / length(viejo);
    esperado := case when f = 'public.admin_driver_championship_driver_trips(uuid,uuid,text)'::regprocedure then 2 else 1 end;
    if veces <> esperado then raise exception '% no tiene la regla esperada (% veces)', f, veces; end if;
    n := replace(v, viejo, nuevo);
    execute n;
  end loop;
end
$do$;

-- Como ahora cuenta, también pasa por la revisión de viajes sospechosos. Lo que necesita destino
-- o ruta no se mide; quedan la misma pareja repetida, los viajes cortos seguidos, el inicio lejos
-- del origen y la velocidad imposible. La sanción sigue exigiendo que un administrador confirme.
create or replace function public.trip_integrity_on_complete()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
begin
  begin
    perform public.trip_integrity_evaluate(new.id);
  exception when others then
    null;
  end;
  return new;
end $function$;
