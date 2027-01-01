#!/bin/sh
# Prueba la comisión de los viajes ofertados sin plan, en un PostgreSQL 16 local y desechable. No toca ninguna base real.
# Uso: sh supabase/tests/ofertado_comision/correr.sh   (como root usa el usuario postgres)
set -e
aqui=$(cd "$(dirname "$0")" && pwd); m="$aqui/../../migrations"; bin=${PGBIN:-/usr/lib/postgresql/16/bin}
d=$(mktemp -d); chmod 755 "$d"; como=""
[ "$(id -u)" = 0 ] && { chown postgres "$d"; como="runuser -u postgres --"; }
def() { python3 -I "$aqui/../formas_de_pedir/extraer.py" "$m/$1" "$2"; }
{
  cat "$aqui/apoyo.sql"
  def 20261231235800_limite_de_deuda_bs_5.sql driver_work_settings_v1
  def 20261231180000_ofertado_y_precio_fijo.sql driver_ride_is_fixed_v1
  def 20261231235000_plan_sin_comision_o_deuda.sql driver_work_choice_v1
  def 20261231235000_plan_sin_comision_o_deuda.sql driver_ride_money_v1
  cat "$m/20270301000000_ofertado_con_comision_sin_plan.sql"
  def 20261231180000_ofertado_y_precio_fijo.sql driver_commission_on_trip_v1
  def 20261231180000_ofertado_y_precio_fijo.sql driver_commission_on_request_v1
  def 20261231180000_ofertado_y_precio_fijo.sql settle_trip_commission_for_payment
  cat "$aqui/prueba.sql"
} > "$d/todo.sql"
chmod 644 "$d/todo.sql"
cd "$d"
$como "$bin/initdb" -D "$d/pg" -A trust -U postgres >/dev/null
trap '$como "$bin/pg_ctl" -D "$d/pg" -m immediate stop >/dev/null 2>&1; rm -rf "$d"' EXIT
$como "$bin/pg_ctl" -D "$d/pg" -o "-k $d -c listen_addresses=''" -l "$d/log" -w start >/dev/null
$como "$bin/psql" -h "$d" -U postgres -v ON_ERROR_STOP=1 -q -o /dev/null -f "$d/todo.sql"
echo "Todo bien"
