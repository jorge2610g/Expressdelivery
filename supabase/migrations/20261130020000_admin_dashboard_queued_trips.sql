-- Panel: admin_dashboard_state_v2 devuelve «queued_trips» (viajes en espera:
-- el conductor ya aceptó, pero todavía termina otro viaje). No son viajes
-- activos, así que no cambian 'active_trips' ni sus contadores.
-- Copia previa de la función: backup_20261129.function_defs.
do $migration$
declare
  v_sql text;
  v_anchor text := '''active_trips'',v_trips,';
  v_new text :=
    '''queued_trips'',(' || chr(10) ||
    '      select coalesce(jsonb_agg(jsonb_build_object(' || chr(10) ||
    '        ''id'',q.id,''ride_request_id'',q.id,''channel'',q.channel,''zone_id'',q.zone_id,' || chr(10) ||
    '        ''status'',''queued'',''created_at'',q.queued_at,''queued_at'',q.queued_at,' || chr(10) ||
    '        ''passenger_id'',q.passenger_id,''passenger_name'',pu.full_name,' || chr(10) ||
    '        ''driver_id'',q.queued_driver_id,''driver_name'',du.full_name,' || chr(10) ||
    '        ''current_trip_id'',q.queued_trip_id,' || chr(10) ||
    '        ''current_passenger_name'',cpu.full_name,' || chr(10) ||
    '        ''pickup_address'',q.pickup_address,''destination_address'',q.destination_address,' || chr(10) ||
    '        ''pickup_latitude'',q.pickup_latitude,''pickup_longitude'',q.pickup_longitude,' || chr(10) ||
    '        ''final_fare'',q.proposed_fare,''currency'',q.currency,''category'',q.category' || chr(10) ||
    '      ) order by q.queued_at),''[]''::jsonb)' || chr(10) ||
    '      from public.ride_requests q' || chr(10) ||
    '      left join public.users pu on pu.id=q.passenger_id' || chr(10) ||
    '      left join public.users du on du.id=q.queued_driver_id' || chr(10) ||
    '      left join public.trips ct on ct.id=q.queued_trip_id' || chr(10) ||
    '      left join public.users cpu on cpu.id=ct.passenger_id' || chr(10) ||
    '      where q.queued_driver_id is not null' || chr(10) ||
    '        and q.status in (''searching'',''offers_received'')' || chr(10) ||
    '        and q.channel=v_channel and q.zone_id=v_zone' || chr(10) ||
    '    ),' || chr(10) ||
    '    ' || v_anchor;
begin
  select pg_get_functiondef('public.admin_dashboard_state_v2(text,uuid)'::regprocedure) into v_sql;
  if strpos(v_sql, '''queued_trips''') > 0 then return; end if;
  if (length(v_sql) - length(replace(v_sql, v_anchor, ''))) / length(v_anchor) <> 1 then
    raise exception 'admin_dashboard_state_v2 changed: review before applying';
  end if;
  execute replace(v_sql, v_anchor, v_new);
end
$migration$;
