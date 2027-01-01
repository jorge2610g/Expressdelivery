#!/bin/sh
# Prueba el borrado de fotos de cuentas eliminadas, en un PostgreSQL 16 local y desechable. No toca ninguna base real.
# Uso: sh supabase/tests/fotos_cuenta_eliminada/correr.sh   (como root usa el usuario postgres)
set -e
aqui=$(cd "$(dirname "$0")" && pwd); bin=${PGBIN:-/usr/lib/postgresql/16/bin}
d=$(mktemp -d); chmod 755 "$d"; como=""
[ "$(id -u)" = 0 ] && { chown postgres "$d"; como="runuser -u postgres --"; }
cat "$aqui/apoyo.sql" "$aqui/../../migrations/20270302000000_fotos_de_cuentas_eliminadas.sql" \
  "$aqui/prueba.sql" > "$d/todo.sql"
chmod 644 "$d/todo.sql"
cd "$d"
$como "$bin/initdb" -D "$d/pg" -A trust -U postgres >/dev/null
trap '$como "$bin/pg_ctl" -D "$d/pg" -m immediate stop >/dev/null 2>&1; rm -rf "$d"' EXIT
$como "$bin/pg_ctl" -D "$d/pg" -o "-k $d -c listen_addresses=''" -l "$d/log" -w start >/dev/null
$como "$bin/psql" -h "$d" -U postgres -v ON_ERROR_STOP=1 -q -f "$d/todo.sql"
