-- Las dos tarjetas antiguas ("Probar mi telefono" y "Varios mototaxis a la vez") escribian la
-- columna global. Ahora solo mueven la regla de PRUEBA; para produccion se usa el panel por alcance.
create or replace function pg_temp.patch_fn(p_sig text, p_old text, p_new text)
returns void language plpgsql as $$
declare v_def text;
begin
  select pg_get_functiondef(p_sig::regprocedure) into v_def;
  if position(p_old in v_def) = 0 then
    raise exception 'No se encontro el texto a cambiar en %: %', p_sig, p_old;
  end if;
  execute replace(v_def, p_old, p_new);
end $$;

select pg_temp.patch_fn('public.admin_driver_phone_test_set_v1(boolean)',
  E'update public.app_settings\n     set driver_phone_test_enabled = coalesce(p_enabled, false)\n   where id = true;',
  'perform public.admin_feature_switch_scope_set_v1(''driver_phone_test_enabled'', ''preview'', null, null, coalesce(p_enabled, false));');
select pg_temp.patch_fn('public.admin_driver_phone_tests_v1(text,integer)',
  'coalesce((select driver_phone_test_enabled from public.app_settings where id = true), false)',
  'public.feature_switch_enabled_v1(''driver_phone_test_enabled'', null, null, ''preview'')');

select pg_temp.patch_fn('public.admin_extra_moto_trips_set_v1(boolean,integer,boolean)',
  E'update public.app_settings\n     set extra_moto_trips_enabled = coalesce(p_enabled, false),\n         extra_moto_trips_max',
  E'perform public.admin_feature_switch_scope_set_v1(''extra_moto_trips_enabled'', ''preview'', null, null, coalesce(p_enabled, false));\n  update public.app_settings\n     set extra_moto_trips_max');
select pg_temp.patch_fn('public.admin_extra_moto_trips_v1(text,integer)',
  'coalesce((select extra_moto_trips_enabled from public.app_settings where id = true), false)',
  'public.feature_switch_enabled_v1(''extra_moto_trips_enabled'', null, null, ''preview'')');
