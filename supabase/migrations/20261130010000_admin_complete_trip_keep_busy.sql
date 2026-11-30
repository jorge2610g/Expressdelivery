-- Si soporte completa un viaje y el conductor tenía un viaje en espera que ya
-- se convirtió en viaje, el conductor debe seguir «ocupado» (igual que advance_trip).
do $migration$
declare
  v_sql text;
  v_anchor text := 'completed_trips = completed_trips + 1, online_status = ''online'', updated_at = now() where id = v_trip.driver_id';
  v_new text := 'completed_trips = completed_trips + 1, online_status = case when public.driver_has_active_trip(v_trip.driver_id) then ''busy'' else ''online'' end, updated_at = now() where id = v_trip.driver_id';
begin
  select pg_get_functiondef(p.oid) into v_sql
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'admin_trip_action_v1';
  if strpos(v_sql, 'driver_has_active_trip(v_trip.driver_id)') > 0 then return; end if;
  if (length(v_sql) - length(replace(v_sql, v_anchor, ''))) / length(v_anchor) <> 1 then
    raise exception 'admin_trip_action_v1 changed: review before applying';
  end if;
  execute replace(v_sql, v_anchor, v_new);
end
$migration$;
