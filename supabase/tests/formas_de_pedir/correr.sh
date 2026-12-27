#!/bin/sh
# Prueba la migración en un PostgreSQL 16 local y desechable. No toca ninguna base real.
# Uso: sh supabase/tests/formas_de_pedir/correr.sh   (como root usa el usuario postgres)
set -e
aqui=$(cd "$(dirname "$0")" && pwd); m="$aqui/../../migrations"; bin=${PGBIN:-/usr/lib/postgresql/16/bin}
d=$(mktemp -d); chmod 755 "$d"; como=""
[ "$(id -u)" = 0 ] && { chown postgres "$d"; como="runuser -u postgres --"; }
def() { python3 -I "$aqui/extraer.py" "$m/$1" "$2"; }
{
  cat "$aqui/apoyo.sql"
  def 20261208240000_service_coming_soon_per_service.sql feature_switch_enabled_v1
  def 20261012153000_currency_fare_rounding.sql fare_round_value
  def 20261205210000_moto_express_unico_pasajero.sql moto_plus_request_becomes_express
  def 20261223190000_envio_precio_fijo.sql apply_service_fixed_price
  def 20261123140000_special_zones_base_fare_all_services.sql enforce_ride_recommended_fare_floor
  def 20261203220000_extra_moto_trips_preview_test.sql guard_extra_moto_trip
  def 20261207201000_rain_surcharge_preview_only.sql apply_rain_surcharge
  def 20261112160000_driver_offers_require_online.sql select_ride_offer
  def 036_audit_sandbox_admin_dispatch.sql admin_assign_ride
  cat "$aqui/triggers.sql" "$m/20270103000000_formas_de_pedir.sql" "$aqui/prueba.sql"
} > "$d/todo.sql"
chmod 644 "$d/todo.sql"
$como "$bin/initdb" -D "$d/datos" -A trust >/dev/null
$como "$bin/pg_ctl" -D "$d/datos" -o "-k $d -h ''" -l "$d/registro" -w start >/dev/null
trap '$como "$bin/pg_ctl" -D "$d/datos" -w stop >/dev/null; rm -rf "$d"' EXIT
$como psql -X -q -h "$d" -d postgres -v ON_ERROR_STOP=1 -f "$d/todo.sql"
echo "TODO OK"
