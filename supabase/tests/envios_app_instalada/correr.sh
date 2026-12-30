#!/bin/sh
# Prueba la migración en un PostgreSQL 16 local y desechable. No toca ninguna base real.
# Uso: sh supabase/tests/envios_app_instalada/correr.sh   (como root usa el usuario postgres)
set -e
aqui=$(cd "$(dirname "$0")" && pwd); m="$aqui/../../migrations"; bin=${PGBIN:-/usr/lib/postgresql/16/bin}
d=$(mktemp -d); chmod 755 "$d"; como=""
[ "$(id -u)" = 0 ] && { chown postgres "$d"; como="runuser -u postgres --"; }
{
  cat "$aqui/apoyo.sql"
  python3 -I "$aqui/../formas_de_pedir/extraer.py" "$m/20261224010000_vehiculos_envio_y_permiso_pedidos.sql" app_zone_context_v3
  cat "$aqui/antes.sql" "$m/20270213000000_envios_en_app_instalada.sql" "$aqui/despues.sql" "$aqui/volver_atras.sql" "$aqui/final.sql"
} > "$d/todo.sql"
chmod 644 "$d/todo.sql"
$como "$bin/initdb" -D "$d/datos" -A trust >/dev/null
$como "$bin/pg_ctl" -D "$d/datos" -o "-k $d -h ''" -l "$d/registro" -w start >/dev/null
trap '$como "$bin/pg_ctl" -D "$d/datos" -w stop >/dev/null; rm -rf "$d"' EXIT
$como psql -X -q -h "$d" -v ON_ERROR_STOP=1 -d postgres -f "$d/todo.sql"
echo "TODO OK"
