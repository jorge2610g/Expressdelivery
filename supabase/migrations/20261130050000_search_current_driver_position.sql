-- Búsqueda de conductor (precio fijo): el bloque «current» del estado del pasajero
-- incluye la posición del conductor al que se le ofrece el viaje, para dibujarlo
-- en el mapa (radar). Solo lo ve el pasajero dueño de la solicitud.
-- Copia previa de la función: backup_20261129.function_defs (@20261130).
do $migration$
declare
  v_sql text;
  v_a1 text := 'dp.completed_trips,';
  v_n1 text := 'dp.completed_trips, dp.latitude as driver_latitude, dp.longitude as driver_longitude, dp.heading_degrees as driver_heading,';
  v_a2 text := '''rank'', v_cur.rank, ''expires_at'', v_cur.expires_at,';
  v_n2 text := '''latitude'', v_cur.driver_latitude, ''longitude'', v_cur.driver_longitude, ''heading_degrees'', v_cur.driver_heading, ''rank'', v_cur.rank, ''expires_at'', v_cur.expires_at,';
begin
  select pg_get_functiondef('public.passenger_fixed_dispatch_state_v1(uuid)'::regprocedure) into v_sql;
  if strpos(v_sql, 'driver_latitude') > 0 then return; end if;
  if (length(v_sql) - length(replace(v_sql, v_a1, ''))) / length(v_a1) <> 1
     or (length(v_sql) - length(replace(v_sql, v_a2, ''))) / length(v_a2) <> 1 then
    raise exception 'passenger_fixed_dispatch_state_v1 changed: review before applying';
  end if;
  execute replace(replace(v_sql, v_a1, v_n1), v_a2, v_n2);
end
$migration$;
