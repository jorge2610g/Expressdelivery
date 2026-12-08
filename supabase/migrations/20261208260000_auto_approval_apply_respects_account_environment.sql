-- driver_auto_approval_apply_v1 escribía siempre canal/entorno 'preview' (aviso, historial y auditoría).
-- Para una cuenta de Producción el aviso fallaba («No se puede notificar por Preview a un usuario real») y la
-- aprobación automática quedaba en revisión manual. Ahora usa el entorno de la cuenta (account_runtime_bindings).
-- Aplicada en la base como `auto_approval_apply_respects_account_environment`.
do $mig$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('public.driver_auto_approval_apply_v1(uuid,uuid)'::regprocedure);
  if position('v_ver integer; v_old text;' in v_def) = 0
     or position('perform set_config(''app.auto_approval'', ''on'', true);' in v_def) = 0
     or position('v_ver - 1, v_ver, null, ''preview'')' in v_def) = 0
     or position('''driver_approval'', ''preview'');' in v_def) = 0
     or position('''environment'', ''preview''' in v_def) = 0 then
    raise exception 'texto esperado no encontrado';
  end if;
  v_def := replace(v_def, 'v_ver integer; v_old text;', 'v_ver integer; v_env text; v_old text;');
  v_def := replace(v_def, 'perform set_config(''app.auto_approval'', ''on'', true);',
    'perform set_config(''app.auto_approval'', ''on'', true);
  select coalesce((select b.environment from public.account_runtime_bindings b where b.user_id = p_driver limit 1), ''production'') into v_env;');
  v_def := replace(v_def, 'v_ver - 1, v_ver, null, ''preview'')', 'v_ver - 1, v_ver, null, v_env)');
  v_def := replace(v_def, '''driver_approval'', ''preview'');', '''driver_approval'', v_env);');
  v_def := replace(v_def, '''environment'', ''preview''', '''environment'', v_env');
  execute v_def;
end
$mig$;
