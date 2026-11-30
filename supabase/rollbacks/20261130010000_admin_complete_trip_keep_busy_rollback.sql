-- Reversión de 20261130010000_admin_complete_trip_keep_busy.
do $rollback$
declare
  v_sql text;
  v_new text := 'completed_trips = completed_trips + 1, online_status = ''online'', updated_at = now() where id = v_trip.driver_id';
  v_anchor text := 'completed_trips = completed_trips + 1, online_status = case when public.driver_has_active_trip(v_trip.driver_id) then ''busy'' else ''online'' end, updated_at = now() where id = v_trip.driver_id';
begin
  select pg_get_functiondef(p.oid) into v_sql
  from pg_proc p join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'admin_trip_action_v1';
  execute replace(v_sql, v_anchor, v_new);
end
$rollback$;
