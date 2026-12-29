#!/bin/sh
# Prueba la migración en un PostgreSQL 16 local y desechable. No toca ninguna base real.
# Uso: sh supabase/tests/envios_solos/correr.sh   (como root usa el usuario postgres)
set -e
aqui=$(cd "$(dirname "$0")" && pwd); m="$aqui/../../migrations"; bin=${PGBIN:-/usr/lib/postgresql/16/bin}
d=$(mktemp -d); chmod 755 "$d"; como=""
[ "$(id -u)" = 0 ] && { chown postgres "$d"; como="runuser -u postgres --"; }
def() { python3 -I "$aqui/../formas_de_pedir/extraer.py" "$m/$1" "$2"; }
{
  cat "$aqui/apoyo.sql"
  def 20261208240000_service_coming_soon_per_service.sql app_zone_context_v2
  def 20261218010000_zone_service_catalog_per_environment.sql admin_zone_service_list_env_v1
  def 20261218010000_zone_service_catalog_per_environment.sql admin_set_zone_service_env_v1
  cat "$aqui/antes.sql"
  cat "$m/20270210000000_envios_encendidos_llegan_a_todos.sql"
  cat "$aqui/despues.sql"
} > "$d/todo.sql"
chmod 644 "$d/todo.sql"
$como "$bin/initdb" -D "$d/datos" -A trust >/dev/null
$como "$bin/pg_ctl" -D "$d/datos" -o "-k $d -h ''" -l "$d/registro" -w start >/dev/null
trap '$como "$bin/pg_ctl" -D "$d/datos" -w stop >/dev/null; rm -rf "$d"' EXIT
$como psql -X -q -h "$d" -v ON_ERROR_STOP=1 -d postgres -f "$d/todo.sql"
echo "TODO OK"
