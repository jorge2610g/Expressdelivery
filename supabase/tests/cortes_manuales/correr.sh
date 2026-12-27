#!/usr/bin/env bash
# Prueba real de los cortes en un PostgreSQL 16 temporal. No toca ninguna base existente.
#   supabase/tests/cortes_manuales/correr.sh [carpeta-temporal]
# Variables: PGBIN (binarios), PGPORT (puerto), PGUSUARIO (usuario del sistema si se corre como root).
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$AQUI/../../.." && pwd)"
MIG="$REPO/supabase/migrations"
PGBIN="${PGBIN:-/usr/lib/postgresql/16/bin}"
export PGPORT="${PGPORT:-55439}"
if [ $# -ge 1 ]; then BASE="$1"; mkdir -p "$BASE"; else BASE="$(mktemp -d)"; TEMPORAL=1; fi
DATOS="$BASE/datos"
if [ "$(id -u)" = 0 ]; then
  USUARIO="${PGUSUARIO:-postgres}"
  chown "$USUARIO" "$BASE"
  como() { runuser -u "$USUARIO" -- "$@"; }
else
  como() { "$@"; }
fi
cd /
como "$PGBIN/initdb" -D "$DATOS" -U postgres --auth=trust -E UTF8 --locale=C.UTF-8 >/dev/null
como "$PGBIN/pg_ctl" -D "$DATOS" -l "$BASE/postgres.log" -w \
  -o "-p $PGPORT -k $BASE -c listen_addresses='' -c fsync=off" start >/dev/null
trap 'como "$PGBIN/pg_ctl" -D "$DATOS" -m immediate stop >/dev/null; rm -rf "$DATOS"; [ -z "${TEMPORAL:-}" ] || rmdir "$BASE" 2>/dev/null || true' EXIT
export PGHOST="$BASE" PGUSER=postgres PGOPTIONS='-c client_min_messages=warning'
q() { local db="$1"; shift; "$PGBIN/psql" -X -q -v ON_ERROR_STOP=1 -d "$db" "$@"; }
crear() { "$PGBIN/createdb" -T "$2" "$1"; }

"$PGBIN/createdb" base
q base -f "$AQUI/apoyo.sql" >/dev/null
for m in 20261012211500_marketplace_weekly_merchant_liquidations \
         20261225110000_admin_liquidaciones_y_secciones \
         20261225140000_pagos_express_a_locales_bolivia; do
  q base -f "$MIG/$m.sql" >/dev/null
done
q base -f "$AQUI/datos.sql" -f "$AQUI/antes.sql" >/dev/null
NUEVA=20270101010000_cortes_configurables_y_manuales
crear previa base
q base -1 -f "$MIG/$NUEVA.sql" >/dev/null
q base -f "$AQUI/vista.sql" >/dev/null

crear casos base
q casos -f "$AQUI/pruebas.sql"

# Dos sesiones a la vez, en los dos modos y en los dos órdenes.
UID_SUPER="select t.como('super');"
for z in cl bo; do
  for orden in manual_primero automatico_primero; do
    db="conc_${z}_$orden"; crear "$db" base
    q "$db" >/dev/null <<SQL
select t.limpiar();
select t.venta('$z-a',now()-interval '1 hour',100), t.venta('$z-a',now()-interval '2 hours',20),
       t.venta('$z-b',now()-interval '1 hour',50);
SQL
    RESUMEN="$UID_SUPER
select r->>'as_of' as as_of, t.esperado(r,array['$z-a']) as esperado from (select t.resumen('$z') r) x \\gset"
    MANUAL="select public.admin_marketplace_make_cut_v1(t.id('$z'),'production',:'as_of',:'esperado');"
    AUTO="select public.marketplace_generate_due_cuts_v1(now()+interval '8 days');"
    if [ "$orden" = manual_primero ]; then
      q "$db" >"$BASE/a.log" 2>&1 <<SQL &
$RESUMEN
begin;
$MANUAL
select pg_sleep(1.5);
commit;
SQL
      A=$!
      sleep 0.5
      q "$db" -t -c "$AUTO" >"$BASE/b.log" 2>&1
      wait "$A"
      MANUALES=1; AUTOMATICOS=1
    else
      # El panel abre el resumen, el automático se adelanta y después llega el botón.
      q "$db" >"$BASE/b.log" 2>&1 <<SQL &
$RESUMEN
select pg_sleep(1);
$MANUAL
SQL
      B=$!
      sleep 0.4
      q "$db" >"$BASE/a.log" 2>&1 <<SQL
begin;
$AUTO
select pg_sleep(1.5);
commit;
SQL
      if wait "$B"; then echo "FALLA: el manual debía rechazarse"; exit 1; fi
      grep -q 'Ese corte ya se hizo' "$BASE/b.log" || { cat "$BASE/b.log"; exit 1; }
      MANUALES=0; AUTOMATICOS=2
    fi
    q "$db" >/dev/null <<SQL
select t.ok((select count(*) from t.cortes where origin='manual')=$MANUALES
  and (select count(*) from t.cortes where origin='automatic')=$AUTOMATICOS,'cortes de cada tipo');
select t.ok((select sum(pedidos) from t.cortes)=3 and (select sum(amount) from t.cortes)=170,'ni duplicados ni perdidos');
SQL
    echo "ok 10 $z dos sesiones a la vez ($orden)"
  done
done

# Rollback: sin cortes manuales vuelve todo; con dos cortes en la misma semana no cambia nada.
ROLL="$REPO/supabase/rollbacks/${NUEVA}_rollback.sql"
crear vuelta base
q vuelta -f "$ROLL" >/dev/null
q vuelta >/dev/null <<'SQL'
select t.ok((select schedule from cron.job)='0 5 * * 1','cron de los lunes');
select t.ok(public.marketplace_generate_closed_weekly_cuts()=0,'función anterior');
SQL
crear vuelta_manual conc_cl_manual_primero
q vuelta_manual -c "update public.marketplace_weekly_cuts set week_start=date '2026-01-05', week_end=date '2026-01-12';
  insert into public.marketplace_weekly_cuts(merchant_id,zone_id,channel,week_start,week_end,amount,currency_code,origin)
  select merchant_id,zone_id,channel,week_start,week_end,1,currency_code,'manual' from public.marketplace_weekly_cuts limit 1" >/dev/null
if q vuelta_manual -f "$ROLL" >"$BASE/r.log" 2>&1; then echo "FALLA: el rollback debía detenerse"; exit 1; fi
grep -q 'No se puede revertir' "$BASE/r.log"
q vuelta_manual -c "select t.ok(to_regprocedure('public.admin_marketplace_make_cut_v1(uuid,text,timestamptz,jsonb)') is not null,'nada cambió')" >/dev/null
echo "ok 11 rollback"

# La migración se puede volver a aplicar encima.
q base -1 -f "$MIG/$NUEVA.sql" >/dev/null
echo "ok 12 reaplicar la migración"
# Si la carpeta la creó este script, se borra; si algo falló queda con los registros.
[ -n "${TEMPORAL:-}" ] && rm -f "$BASE"/*.log
echo "TODO CORRECTO"
