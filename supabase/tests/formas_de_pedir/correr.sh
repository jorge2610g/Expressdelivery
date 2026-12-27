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
  cat "$aqui/admin_assign_ride_viva.sql"
  # Fase B
  def 094_zone_ride_payments_phone_verification.sql validate_ride_payment_method
  def 20261215090000_driver_payment_methods_enforced_everywhere.sql driver_accepts_ride_payment_v1
  def 20261231180000_ofertado_y_precio_fijo.sql driver_ride_is_fixed_v1
  def 20261231235000_plan_sin_comision_o_deuda.sql driver_work_choice_v1
  def 20261231235000_plan_sin_comision_o_deuda.sql driver_ride_block_v1
  def 20261231180000_ofertado_y_precio_fijo.sql driver_ride_counts_v1
  def 023_trip_live_route_and_pickup_wait.sql acknowledge_driver_waiting
  def 20261013072000_parcel_trip_milestone_labels.sql advance_trip
  def 20261218090000_passenger_trip_tracking_push.sql trip_tracking_money
  def 20261218090000_passenger_trip_tracking_push.sql trip_tracking_distance_label
  def 20261218090000_passenger_trip_tracking_push.sql trip_tracking_payload
  def 20261123280000_trip_integrity_phase1_2.sql trip_integrity_on_complete
  def 20261231140000_adicionales_barrios_y_demanda.sql driver_zone_extra_quote_v1
  def 20261223100000_ganancia_del_dia_con_cupon.sql my_driver_daily_income
  # Como están vivas: 20261203170000 les cambió la comparación del servicio.
  def 20261203170000_championship_service_groups.sql championship_service_keys
  def 20261203170000_championship_service_groups.sql championship_service_matches
  {
  def 20261130180000_championship_goals_and_finalize.sql championship_standings_v1
  def 20261123250000_admin_driver_championship_ranking.sql admin_driver_championship_ranking
  def 20261123270000_admin_driver_championship_driver_trips.sql admin_driver_championship_driver_trips
  } | sed -E 's/r\.category = (v_service|v_champ\.service_key)/public.championship_service_matches(\1, r.category)/g'
  cat "$aqui/driver_level_compute_viva.sql"
  cat "$aqui/triggers.sql" "$aqui/triggers_b.sql"
} > "$d/base.sql"
# Fase A sola y después con la fase B encima: las pruebas de la A tienen que seguir pasando.
cat "$d/base.sql" "$m/20270103000000_formas_de_pedir.sql" "$aqui/prueba.sql" > "$d/todo.sql"
{ sed "/^create role /d" "$d/base.sql"
  cat "$m/20270103000000_formas_de_pedir.sql" "$m/20270104000000_pedir_sin_destino.sql" \
    "$aqui/prueba.sql" "$aqui/prueba_sin_destino.sql"; } > "$d/todo_b.sql"
# Las funciones del panel, como están vivas, con la migración que las adapta.
{ sed "/^create role anon/d;/^create role authenticated/d" "$d/base.sql"
  cat "$aqui/apoyo_panel.sql" "$aqui/panel_vivas.sql"
  cat "$m/20270103000000_formas_de_pedir.sql" "$m/20270104000000_pedir_sin_destino.sql" \
    "$m/20270106000000_panel_formas_de_pedir.sql"
  # Ayudas y datos inventados de las pruebas anteriores, sin sus casos.
  sed '/^select t\.ok(enabled/,$d' "$aqui/prueba.sql"
  sed -n '/^create function t.sin_destino(/,/^end \$\$;/p' "$aqui/prueba_sin_destino.sql"
  cat "$aqui/prueba_panel.sql"; } > "$d/todo_c.sql"
chmod 644 "$d/todo.sql" "$d/todo_b.sql" "$d/todo_c.sql"
$como "$bin/initdb" -D "$d/datos" -A trust >/dev/null
$como "$bin/pg_ctl" -D "$d/datos" -o "-k $d -h ''" -l "$d/registro" -w start >/dev/null
trap '$como "$bin/pg_ctl" -D "$d/datos" -w stop >/dev/null; rm -rf "$d"' EXIT
sql() { $como psql -X -q -h "$d" -v ON_ERROR_STOP=1 "$@"; }
sql -d postgres -f "$d/todo.sql"
sql -d postgres -c "create database fase_b"
sql -d fase_b -f "$d/todo_b.sql"
sql -d postgres -c "create database panel"
sql -d panel -f "$d/todo_c.sql"
# Dos conductores aceptan a la vez: el primero queda asignado y el segundo recibe error.
acepta() { echo "begin; select set_config('test.uid','00000000-0000-0000-0000-0000000000$1',true); select public.driver_accept_agreed_ride_v1((select id from t.dos),'preview'); select pg_sleep($2); commit;"; }
acepta c1 2 | sql -d fase_b >/dev/null & uno=$!
sleep 1
if acepta c2 0 | sql -d fase_b >/dev/null 2>"$d/dos.log"; then echo "FALLA: dos conductores aceptaron"; exit 1; fi
wait $uno
grep -q "no disponible" "$d/dos.log" || { cat "$d/dos.log"; exit 1; }
sql -d fase_b -c "select t.ok(count(*) = 1 and min(driver_id::text) like '%c1', 'dos a la vez: solo uno') from public.trips where ride_request_id = (select id from t.dos)"
echo "TODO OK"
