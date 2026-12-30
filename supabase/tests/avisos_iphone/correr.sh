#!/bin/sh
# Aplica la migración de iPhone sobre las funciones reales, en un PostgreSQL 16 local y
# desechable. No toca ninguna base real.
# Uso: sh supabase/tests/avisos_iphone/correr.sh   (como root usa el usuario postgres)
set -e
aqui=$(cd "$(dirname "$0")" && pwd); m="$aqui/../../migrations"; bin=${PGBIN:-/usr/lib/postgresql/16/bin}
d=$(mktemp -d); chmod 755 "$d"; como=""
[ "$(id -u)" = 0 ] && { chown postgres "$d"; como="runuser -u postgres --"; }
extraer="python3 -I $aqui/../formas_de_pedir/extraer.py"
{
  cat "$aqui/apoyo.sql"
  $extraer "$m/20261218090000_passenger_trip_tracking_push.sql" send_trip_tracking_push
  $extraer "$m/20261230080000_llamadas_stream_app_cerrada.sql" call_route_for_counterpart
  cat "$m/20270217000000_avisos_y_llamadas_en_iphone.sql"
  cat "$aqui/prueba.sql"
} > "$d/todo.sql"
chmod 644 "$d/todo.sql"
$como "$bin/initdb" -D "$d/datos" -A trust >/dev/null
$como "$bin/pg_ctl" -D "$d/datos" -o "-k $d -h ''" -l "$d/registro" -w start >/dev/null
trap '$como "$bin/pg_ctl" -D "$d/datos" -w stop >/dev/null; rm -rf "$d"' EXIT
$como psql -X -q -At -h "$d" -v ON_ERROR_STOP=1 -d postgres -f "$d/todo.sql"
echo "TODO OK"
