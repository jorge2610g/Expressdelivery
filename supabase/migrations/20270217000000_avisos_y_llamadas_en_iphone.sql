-- Express en iPhone: dos funciones exigían un teléfono Android.
--   * send_trip_tracking_push: en iPhone no hay notificación fija, así que solo se llama cuando
--     el cambio merece sonar (p_alert), sin versión mínima (iOS numera sus compilaciones aparte).
--   * call_route_for_counterpart: con Stream, un iPhone con la app cerrada también recibe el aviso.
-- Para Android no cambia nada. Se cambia solo la condición de cada función y se conserva el resto.
do $do$
declare
  v_def text;
  v_new text;
begin
  v_def := pg_get_functiondef('public.send_trip_tracking_push(uuid,boolean)'::regprocedure);
  v_new := regexp_replace(v_def,
    't\.platform = ''android''\s+and coalesce\(t\.app_build, 0\) >= 203',
    '((t.platform = ''android'' and coalesce(t.app_build, 0) >= 203)' || E'\n' ||
    '        or (t.platform = ''ios'' and p_alert))');
  if v_new = v_def then raise exception 'send_trip_tracking_push cambió'; end if;
  execute v_new;

  v_def := pg_get_functiondef('public.call_route_for_counterpart(uuid)'::regprocedure);
  v_new := regexp_replace(v_def,
    'n\.platform = ''android''\s+and n\.app_build >= 212',
    '(n.platform = ''ios'' or (n.platform = ''android'' and n.app_build >= 212))');
  if v_new = v_def then raise exception 'call_route_for_counterpart cambió'; end if;
  execute v_new;
end;
$do$;
