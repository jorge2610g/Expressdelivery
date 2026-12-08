-- Verificacion diaria del pasajero: la foto de referencia queda FIJA (la selfie aprobada al verificar el carnet,
-- que es su foto de perfil). La selfie de cada dia solo se compara con esa referencia y no se guarda:
-- la Edge la borra al terminar. Antes la referencia avanzaba a la ultima selfie aprobada.
-- No hay interruptor nuevo: depende de passenger_identity_verification_enabled (apagado en produccion).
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

select pg_temp.patch_fn('public.passenger_identity_apply_v1(uuid,uuid,text,jsonb)',
  'reference_path = case when v_status = ''approved'' then selfie_path else reference_path end',
  'reference_path = case when v_status = ''approved'' and p_kind = ''identity'' then selfie_path else reference_path end');
