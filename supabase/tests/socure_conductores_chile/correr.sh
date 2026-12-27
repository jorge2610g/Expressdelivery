#!/bin/sh
# Prueba la migración en un PostgreSQL 16 local y desechable. No toca ninguna base real.
# Uso: sh supabase/tests/socure_conductores_chile/correr.sh   (como root usa el usuario postgres)
set -e
aqui=$(cd "$(dirname "$0")" && pwd); m="$aqui/../../migrations"; bin=${PGBIN:-/usr/lib/postgresql/16/bin}
d=$(mktemp -d); chmod 755 "$d"; como=""
[ "$(id -u)" = 0 ] && { chown postgres "$d"; como="runuser -u postgres --"; }
def() { python3 -I "$aqui/extraer.py" "$m/$1" "$2"; }
{
  cat "$aqui/apoyo.sql"
  def 20261221120000_socure_docv.sql feature_switch_scoped_keys_v1 >/dev/null
  sed -n '/create table if not exists public.socure_docv_checks/,/using (user_id = auth.uid());/p' "$m/20261221120000_socure_docv.sql"
  def 20261208150000_feature_switch_scopes.sql feature_switch_env_v1
  def 20261208150000_feature_switch_scopes.sql feature_switch_zone_v1
  def 20261208240000_service_coming_soon_per_service.sql feature_switch_enabled_v1
  def 20261208160000_feature_switch_scopes_readers.sql doc_review_access_v1
  def 20261208160000_feature_switch_scopes_readers.sql driver_auto_approval_access_v1
  def 20261206230000_document_read_pilot.sql document_number_keys_v1
  def 20261207010000_document_review_phase2.sql doc_review_signature_v1
  def 20261207010000_document_review_phase2.sql document_review_enqueue_v1
  def 20261207020000_driver_auto_approval.sql driver_auto_approval_code_kind_v1
  def 20261207020000_driver_auto_approval.sql driver_auto_approval_mode_v1
  # El cambio posterior de «driver_auto_approval_mode_v1»: el modo real sale del interruptor por alcance.
  cat <<'PARCHE'
do $$ begin execute replace(pg_get_functiondef('public.driver_auto_approval_mode_v1(uuid)'::regprocedure),
  'select coalesce(auto_approval_real_enabled, false) into v_real from public.app_settings where id = true;',
  'v_real := public.feature_switch_enabled_v1(''auto_approval_real_enabled'', p_driver);'); end $$;
PARCHE
  def 20261207020000_driver_auto_approval.sql driver_auto_approval_read_check_v1
  def 20261226050000_driver_renewal_auto_verification.sql driver_auto_approval_photos_v1
  # La evaluación vigente: su última definición completa y los cambios puntuales posteriores.
  def 20261208130000_driver_photo_retry_three_attempts.sql driver_auto_approval_evaluate_v1
  cat "$m/20261208200000_driver_document_retry_three_attempts.sql" \
      "$m/20261208250000_auto_approval_license_only_if_required.sql" \
      "$m/20261208270000_auto_approval_number_mismatch_manual_review.sql"
  python3 -I "$aqui/extraer.py" "$m/20261226050000_driver_renewal_auto_verification.sql" --bloque 'v_renewal boolean'
  sed -n '/^alter function public.driver_auto_approval_evaluate_v1(uuid, boolean)$/,/^grant execute on function public.driver_auto_approval_evaluate_v1/p' \
      "$m/20261226050000_driver_renewal_auto_verification.sql"
  # Dos veces: la migración se puede volver a aplicar encima.
  cat "$m/20270105000000_socure_conductores_chile.sql" "$m/20270105000000_socure_conductores_chile.sql"
  # Tope: la definición vigente es la del crédito total (también se puede volver a aplicar).
  cat "$m/20270107000000_socure_tope_y_precio.sql"
  cat "$m/20270108000000_socure_tope_credito_total.sql" "$m/20270108000000_socure_tope_credito_total.sql"
  cat "$m/20270109000000_socure_fotos_carnet.sql" "$m/20270109000000_socure_fotos_carnet.sql"
  cat "$m/20270110000000_socure_probar_con_produccion.sql" "$m/20270110000000_socure_probar_con_produccion.sql"
  cat "$m/20270111000000_socure_tras_rechazo.sql" "$m/20270111000000_socure_tras_rechazo.sql"
  cat "$m/20270112000000_verificar_con_todo_corregido.sql" "$m/20270112000000_verificar_con_todo_corregido.sql"
  cat "$m/20270114000000_socure_guarda_carnet.sql" "$m/20270114000000_socure_guarda_carnet.sql"
  cat "$m/20270115000000_socure_rechazo_repite.sql" "$m/20270115000000_socure_rechazo_repite.sql"
  cat "$m/20270116000000_calidad_foto_conductor.sql" "$m/20270116000000_calidad_foto_conductor.sql"
  cat "$m/20270117000000_socure_retomar_pendiente.sql" "$m/20270117000000_socure_retomar_pendiente.sql"
  cat "$aqui/prueba.sql"
} > "$d/todo.sql"
chmod 644 "$d/todo.sql"
$como "$bin/initdb" -D "$d/datos" -A trust >/dev/null
$como "$bin/pg_ctl" -D "$d/datos" -o "-k $d -h ''" -l "$d/registro" -w start >/dev/null
trap '$como "$bin/pg_ctl" -D "$d/datos" -w stop >/dev/null; rm -rf "$d"' EXIT
$como psql -X -q -t -A -h "$d" -d postgres -v ON_ERROR_STOP=1 -f "$d/todo.sql" >"$d/salida" 2>"$d/errores" || { grep -v NOTICE "$d/errores"; grep "^ok" "$d/salida"; exit 1; }
grep "^ok" "$d/salida"
echo "TODO OK"
