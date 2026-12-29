#!/bin/sh
# Reproduce con dos sesiones reales el deadlock entre «liberar el viaje» y la ubicación del
# conductor, en un PostgreSQL 16 local y desechable. No toca ninguna base real.
# Uso: sh supabase/tests/punto_sin_bloqueo/correr.sh   (como root usa el usuario postgres)
set -e
aqui=$(cd "$(dirname "$0")" && pwd); m="$aqui/../../migrations"; bin=${PGBIN:-/usr/lib/postgresql/16/bin}
d=$(mktemp -d); chmod 755 "$d"; como=""
[ "$(id -u)" = 0 ] && { chown postgres "$d"; como="runuser -u postgres --"; }
{
  cat "$aqui/apoyo.sql"
  python3 -I "$aqui/../formas_de_pedir/extraer.py" "$m/20261123280000_trip_integrity_phase1_2.sql" record_driver_trip_point
  echo "create trigger record_driver_trip_point after update of latitude, longitude, updated_at"
  echo "  on public.driver_profiles for each row execute function public.record_driver_trip_point();"
} > "$d/todo.sql"
cp "$m/20270212000000_punto_del_recorrido_sin_bloqueo.sql" "$d/nueva.sql"
chmod 644 "$d/todo.sql" "$d/nueva.sql"
$como "$bin/initdb" -D "$d/datos" -A trust >/dev/null
$como "$bin/pg_ctl" -D "$d/datos" -o "-k $d -h ''" -l "$d/registro" -w start >/dev/null
trap '$como "$bin/pg_ctl" -D "$d/datos" -w stop >/dev/null; rm -rf "$d"' EXIT
sql() { $como psql -X -q -At -h "$d" -v ON_ERROR_STOP=1 -d postgres "$@"; }
falla() { echo "FALLA: $1"; exit 1; }
ubicacion="update public.driver_profiles set latitude = latitude + 0.001, updated_at = now();"
puntos() { sql -c "select count(*) from public.trip_location_points"; }

# Sesión A: como admin_service_action_v1, bloquea el viaje y después toca al conductor.
# Sesión B: el teléfono del conductor, que llega en medio.
cruce() {
  sql >"$d/a.log" 2>&1 <<SQL &
begin;
select 1 from public.trips for update;
select pg_advisory_xact_lock(1);
select pg_sleep(2.5);
update public.driver_profiles set updated_at = now();
commit;
SQL
  a=$!
  i=0
  until [ "$(sql -c "select count(*) from pg_locks where locktype = 'advisory'")" = 1 ]; do
    i=$((i + 1)); [ $i -lt 50 ] || falla "la sesión A no arrancó"; sleep 0.1
  done
  ini=$(date +%s%N)
  sql -c "$ubicacion" -c "select count(*) from public.trip_location_points" >"$d/b.log" 2>&1 && b_ok=1 || b_ok=0
  ms_b=$(( ($(date +%s%N) - ini) / 1000000 ))
  wait $a && a_ok=1 || a_ok=0
}

sql -f "$d/todo.sql"

cruce
grep -q "deadlock detected" "$d/a.log" || falla "con la función vieja no apareció el deadlock: $(cat "$d/a.log")"
[ $a_ok = 0 ] || falla "con la función vieja A no debía terminar"
echo "OK función vieja: deadlock reproducido (A se deshace; B esperó ${ms_b} ms)"

sql -f "$d/nueva.sql"
sql -c "delete from public.trip_location_points"

cruce
[ $a_ok = 1 ] || falla "con la función nueva A falló: $(cat "$d/a.log")"
[ $b_ok = 1 ] || falla "con la función nueva B falló: $(cat "$d/b.log")"
[ $ms_b -lt 1000 ] || falla "B esperó ${ms_b} ms"
[ "$(cat "$d/b.log")" = 0 ] || falla "con el viaje bloqueado no debía guardarse el punto"
echo "OK función nueva: nadie falla y B no espera (${ms_b} ms)"
# A, que tiene el bloqueo, sí guarda su propio punto al tocar al conductor.
sql -c "delete from public.trip_location_points"

sql -c "$ubicacion"
[ "$(puntos)" = 1 ] || falla "sin bloqueo el punto no se guardó"
echo "OK sin bloqueo: el punto se guarda"

# Un cambio normal del viaje (sin FOR UPDATE) no impide guardar el punto.
sql -c "delete from public.trip_location_points"
sql >"$d/a.log" 2>&1 <<SQL &
begin;
update public.trips set status = 'in_progress';
select pg_advisory_xact_lock(1);
select pg_sleep(1.5);
commit;
SQL
a=$!
sleep 0.5
sql -c "$ubicacion"
[ "$(puntos)" = 1 ] || falla "un update normal del viaje hizo perder el punto"
wait $a
echo "OK update normal del viaje: el punto se guarda"
echo "TODO OK"
