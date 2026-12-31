#!/bin/sh
# Prueba las migraciones del operador de zona en un PostgreSQL 16 local y desechable.
# No toca ninguna base real. Necesita una base local con la estructura actual (sin datos),
# incluidos el catálogo de permisos y admin_operator_module_capabilities:
#   PLANTILLA=express PGHOST=/ruta/del/socket sh supabase/tests/operador_modulos/correr.sh
set -e
aqui=$(cd "$(dirname "$0")" && pwd); m="$aqui/../../migrations"; bin=${PGBIN:-/usr/lib/postgresql/16/bin}
plantilla=${PLANTILLA:-express}; como=""
[ "$(id -u)" = 0 ] && como="runuser -u postgres --"
d=$(mktemp -d); chmod 755 "$d"; cp "$aqui"/*.sql "$d/"; cp "$m"/2027022[2-9]*.sql "$d/"; chmod 644 "$d"/*.sql
for prueba in "$d"/prueba_*.sql; do
  [ -e "$prueba" ] || continue
  nombre=$(basename "$prueba" .sql); modulo=${nombre#prueba_}; base="t_$modulo"
  $como $bin/psql -U postgres -d postgres -q -c "drop database if exists $base" -c "create database $base template $plantilla"
  P="$como $bin/psql -U postgres -d $base -q -v ON_ERROR_STOP=1 -o /dev/null"
  $P -f "$d/apoyo.sql"
  # «antes_<módulo>.sql» siembra datos y guarda lo que ve el principal antes de migrar.
  [ -e "$d/antes_$modulo.sql" ] && $P -f "$d/antes_$modulo.sql"
  for f in "$d"/2027022[2-9]*.sql; do $P -f "$f"; done
  $P -f "$prueba"
  echo "OK $modulo"
  $como $bin/psql -U postgres -d postgres -q -c "drop database $base"
done
