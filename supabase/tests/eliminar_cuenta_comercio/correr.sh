#!/bin/sh
# «Eliminar mi cuenta» de comercios: la migración sobre las funciones reales de saldo y envíos,
# en un PostgreSQL 16 local y desechable. No toca ninguna base real.
# Uso: sh supabase/tests/eliminar_cuenta_comercio/correr.sh   (como root usa el usuario postgres)
set -e
aqui=$(cd "$(dirname "$0")" && pwd); m="$aqui/../../migrations"; bin=${PGBIN:-/usr/lib/postgresql/16/bin}
d=$(mktemp -d); chmod 755 "$d"; como=""
[ "$(id -u)" = 0 ] && { chown postgres "$d"; como="runuser -u postgres --"; }
extraer="python3 -I $aqui/../formas_de_pedir/extraer.py"
{
  cat "$aqui/apoyo.sql"
  $extraer "$m/20261225140000_pagos_express_a_locales_bolivia.sql" marketplace_express_open_orders_v1
  $extraer "$m/20270101010000_cortes_configurables_y_manuales.sql" marketplace_merchant_open_orders_v1
  $extraer "$m/20261226100000_modulo_envios_empresas.sql" marketplace_shipment_stage_internal
  cat "$m/20270218000000_eliminar_cuenta_de_comercio.sql"
  cat "$aqui/prueba.sql"
} > "$d/todo.sql"
chmod 644 "$d/todo.sql"
$como "$bin/initdb" -D "$d/datos" -A trust >/dev/null
$como "$bin/pg_ctl" -D "$d/datos" -o "-k $d -h ''" -l "$d/registro" -w start >/dev/null
trap '$como "$bin/pg_ctl" -D "$d/datos" -w stop >/dev/null; rm -rf "$d"' EXIT
$como psql -X -q -At -h "$d" -v ON_ERROR_STOP=1 -d postgres -f "$d/todo.sql"
echo "TODO OK"
