#!/bin/sh
# Prueba qué viajes cuentan en el campeonato, en un PostgreSQL 16 local y desechable. No toca ninguna base real.
# Uso: sh supabase/tests/campeonato/correr.sh   (como root usa el usuario postgres)
set -e
aqui=$(cd "$(dirname "$0")" && pwd); m="$aqui/../../migrations"; bin=${PGBIN:-/usr/lib/postgresql/16/bin}
d=$(mktemp -d); chmod 755 "$d"; como=""
[ "$(id -u)" = 0 ] && { chown postgres "$d"; como="runuser -u postgres --"; }
def() { python3 -I "$aqui/../formas_de_pedir/extraer.py" "$m/$1" "$2"; }
{
  cat "$aqui/apoyo.sql"
  def 20261203170000_championship_service_groups.sql championship_service_keys
  def 20261203170000_championship_service_groups.sql championship_service_matches
  # Como está viva: con el grupo «moto» y sin contar «Pedir sin destino».
  def 20261130180000_championship_goals_and_finalize.sql championship_standings_v1 \
    | sed -E "s/r\.category = v_champ\.service_key\)/public.championship_service_matches(v_champ.service_key, r.category)) and r.pricing_mode is distinct from 'agreed'/"
  cat "$m/20270301010000_campeonato_cuenta_todos_los_viajes.sql" "$aqui/prueba.sql"
} > "$d/todo.sql"
chmod 644 "$d/todo.sql"
cd "$d"
$como "$bin/initdb" -D "$d/pg" -A trust -U postgres >/dev/null
trap '$como "$bin/pg_ctl" -D "$d/pg" -m immediate stop >/dev/null 2>&1; rm -rf "$d"' EXIT
$como "$bin/pg_ctl" -D "$d/pg" -o "-k $d -c listen_addresses=''" -l "$d/log" -w start >/dev/null
$como "$bin/psql" -h "$d" -U postgres -v ON_ERROR_STOP=1 -q -o /dev/null -f "$d/todo.sql"
echo "Todo bien"
