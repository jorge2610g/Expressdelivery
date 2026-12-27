-- Zonas: c1 = Iquique (CL), b0 = Trinidad (BO). Interruptor de Socure encendido en TODA la Prueba.
insert into public.service_zones values ('00000000-0000-0000-0000-0000000000c1','CL'),
  ('00000000-0000-0000-0000-0000000000b0','BO');
insert into public.feature_switch_scopes(switch_key, environment, enabled)
  select k, 'preview', true from unnest(public.feature_switch_scoped_keys_v1()) k;
insert into public.feature_switch_scopes(switch_key, environment, enabled)
  select k, 'production', true from unnest(public.feature_switch_scoped_keys_v1()) k where k <> 'socure_docv_enabled';
insert into public.driver_document_requirements(id, code, country_code, require_back, require_selfie) values
  ('00000000-0000-0000-0000-00000000000a','identity_card','CL',true,true),
  ('00000000-0000-0000-0000-00000000000b','driver_license','CL',true,false);

-- Un conductor con documentos enviados. n = dos cifras hexadecimales.
create function t.uid(n text) returns uuid language sql as $$ select ('00000000-0000-0000-0000-0000000001' || n)::uuid $$;
create function t.alta(n text, p_env text default 'preview', p_zone text default 'c1') returns void language plpgsql as $$
begin
  insert into auth.users values (t.uid(n));
  insert into public.users values (t.uid(n), 'Juan Perez Soto', ('00000000-0000-0000-0000-0000000000' || p_zone)::uuid);
  insert into public.account_runtime_bindings values (t.uid(n), p_env);
  insert into public.driver_profiles(id, zone_id, country_code, profile_photo_path)
    values (t.uid(n), ('00000000-0000-0000-0000-0000000000' || p_zone)::uuid,
            case p_zone when 'c1' then 'CL' else 'BO' end, n || '/foto');
  insert into storage.objects values ('driver-onboarding', n || '/foto', jsonb_build_object('eTag', 'f' || n)),
    ('driver-onboarding', n || '/carnet', jsonb_build_object('eTag', 'c' || n));
end $$;
create function t.carnet(n text, p_number text) returns uuid language sql as $$
  insert into public.driver_documents(driver_id, requirement_id, document_type, document_number, front_object_path,
      back_object_path, selfie_object_path)
    values (t.uid(n), '00000000-0000-0000-0000-00000000000a', 'identity_card', p_number, n || '/carnet', n || '/r', n || '/foto')
    returning id $$;
-- Licencia leída por el lector de siempre, con las huellas del mismo nombre.
create function t.licencia(n text) returns void language plpgsql as $$
declare v_doc uuid;
begin
  insert into public.driver_documents(driver_id, requirement_id, document_type, document_number, front_object_path)
    values (t.uid(n), '00000000-0000-0000-0000-00000000000b', 'driver_license', '222' || n, n || '/lic') returning id into v_doc;
  insert into public.document_review_jobs(driver_id, document_id, kind, signature, status, is_identity_document,
      name_token_hashes, read_document_type, matches_typed, expired, confidence, country, calls_spent)
    values (t.uid(n), v_doc, 'driver_license', public.doc_review_signature_v1(n || '/lic', '222' || n, null), 'done', true,
      array['h1','h2','h3'], 'licencia_conducir', 'coincide', false,
      '{"number":1,"surnames":1,"given_names":1,"expiry_date":1,"document_type":1}', 'CL', 1)
    on conflict (document_id, signature) do update set status = 'done', is_identity_document = true,
      name_token_hashes = excluded.name_token_hashes, read_document_type = 'licencia_conducir',
      matches_typed = 'coincide', expired = false, confidence = excluded.confidence, country = 'CL';
end $$;
create function t.socure(n text, p_status text, p_env text default 'preview', p_hmac text default null) returns void language sql as $$
  insert into public.socure_docv_checks(user_id, role, eval_id, status, environment, number_hmac, name_token_hashes,
      document_expires_on, completed_at)
    values (t.uid(n), 'driver', gen_random_uuid()::text, p_status, p_env, coalesce(p_hmac, 'hmac' || n),
      array['h1','h2','h3'], current_date + 400, clock_timestamp()) $$;
create function t.numero(n text, p_match boolean) returns void language sql as $$
  select public.socure_docv_number_result_v1((x->>'check_id')::uuid, x->>'number', p_match)
    from public.socure_docv_number_pending_v1(t.uid(n)) x where x is not null $$;
create function t.cara(n text) returns void language sql as $$
  insert into public.driver_auto_approval_face_checks(driver_id, photos_signature, liveness_live, liveness_score,
      similarity_score, document_face_found)
    values (t.uid(n), public.driver_auto_approval_photos_v1(t.uid(n))->>'sig', true, 0.9, 0.95, true) $$;
create function t.evalua(n text) returns jsonb language sql as $$ select public.driver_auto_approval_evaluate_v1(t.uid(n)) $$;
create function t.lecturas(n text, p_kind text) returns integer language sql as $$
  select count(*)::int from public.document_review_jobs where driver_id = t.uid(n) and kind = p_kind $$;

-- El disparador real pide la lectura al enviar documentos.
create function t.encolar() returns trigger language plpgsql as $$
begin perform public.document_review_enqueue_v1(new.id, 'submit', null); return new; end $$;
create trigger encolar after insert on public.driver_documents for each row execute function t.encolar();

-- 1. Aceptado en Prueba: sin lectura del carnet, pide la cara de la foto de perfil y aprueba.
select t.alta('01'); select t.socure('01', 'accepted');
select t.carnet('01', '11111111-1'); select t.licencia('01');
select t.ok(t.lecturas('01','identity_card') = 0, 'con Socure aceptado no se encola el carnet');
select t.ok(t.lecturas('01','driver_license') = 1, 'la licencia se sigue leyendo');
select t.ok(t.evalua('01')->>'status' = 'pending_data', 'sin comparar el número no decide');
select t.numero('01', true);
select t.ok(t.evalua('01')->>'status' = 'needs_face', 'la foto de perfil se sigue comparando');
select t.cara('01');
select t.ok(t.evalua('01')->>'decision' = 'approved', 'aprobado');
select t.ok((select approval_status from public.driver_profiles where id = t.uid('01')) = 'approved', 'perfil aprobado');

-- 2. Sin licencia no se aprueba.
select t.alta('02'); select t.socure('02', 'accepted'); select t.carnet('02', '22222222-2'); select t.numero('02', true);
select t.ok(t.evalua('02')->>'status' = 'pending_data' and t.evalua('02')->'missing' ? 'license_document', 'falta licencia');

-- 3. Número distinto, rechazado y en revisión: llegan a una persona (no «vuelve a subir»).
select t.alta('03'); select t.socure('03', 'accepted'); select t.carnet('03', '33333333-3'); select t.licencia('03');
select t.numero('03', false);
select t.ok(t.evalua('03') @> '{"decision":"manual_review","reasons":["socure_number_mismatch"]}', 'número distinto');
select t.alta('04'); select t.socure('04', 'rejected'); select t.carnet('04', '44444444-4'); select t.licencia('04');
select t.ok(t.evalua('04') @> '{"decision":"manual_review","reasons":["socure_rejected"]}', 'rechazado al administrador');
select t.ok(t.lecturas('04','identity_card') = 1, 'rechazado sí se lee para el administrador');
select t.alta('05'); select t.socure('05', 'review'); select t.carnet('05', '55555555-5'); select t.licencia('05');
select t.ok(t.evalua('05') @> '{"decision":"manual_review","reasons":["socure_review"]}', 'revisión al administrador');

-- 4. Un resultado del sandbox no aprueba a Producción; en Producción apagado no hay acceso.
select t.alta('06', 'production'); select t.socure('06', 'accepted', 'preview'); select t.carnet('06', '66666666-6');
select t.ok(t.lecturas('06','identity_card') = 1, 'sandbox no salta la lectura en Producción');
select t.ok((public.socure_docv_identity_check_v1((select id from public.driver_documents where driver_id = t.uid('06')))) is null,
  'sandbox no sirve en Producción');
select t.ok(public.socure_docv_access_v1(t.uid('06')) = 'feature_off', 'Producción apagada');

-- 5. Bolivia aunque el interruptor de Prueba sea para todos.
select t.alta('07', 'preview', 'b0');
select t.ok(public.socure_docv_access_v1(t.uid('07'), '00000000-0000-0000-0000-0000000000c1') = 'feature_off',
  'Bolivia no, aunque mande una zona de Chile');

-- 6. Interruptor apagado después de aceptar: vuelve el camino de siempre (se pide la lectura).
select t.alta('08'); select t.socure('08', 'accepted'); select t.carnet('08', '88888888-8'); select t.licencia('08');
update public.feature_switch_scopes set enabled = false where switch_key = 'socure_docv_enabled' and environment = 'preview';
select t.ok(t.evalua('08')->'missing' ? 'read_identity', 'apagado: falta la lectura');
select t.ok(t.lecturas('08','identity_card') = 1, 'apagado: la lectura queda pedida');
update public.feature_switch_scopes set enabled = true where switch_key = 'socure_docv_enabled' and environment = 'preview';

-- 7. El mismo carnet en otra cuenta va a una persona.
select t.alta('09'); select t.socure('09', 'accepted', 'preview', 'hmac01'); select t.carnet('09', '99999999-9');
select t.licencia('09'); select t.numero('09', true);
select t.ok(t.evalua('09') @> '{"decision":"manual_review","reasons":["identity_number_duplicate"]}', 'carnet repetido');

-- 8. Un intento con error no cuenta.
select t.alta('10'); select t.socure('10', 'error'); select t.carnet('10', '10101010-1');
select t.ok(t.lecturas('10','identity_card') = 1, 'error: camino de siempre');

-- 9. Reserva: límite diario, tope del crédito solo en Producción y estado para la app.
select t.alta('11');
select t.ok((public.socure_docv_reserve_v1(t.uid('11'))->>'environment') = 'preview', 'reserva en Prueba');
select t.ok(public.socure_docv_reserve_v1(t.uid('11'))->>'ok' = 'true', 'reserva 2') from generate_series(1,4);
select t.ok(public.socure_docv_reserve_v1(t.uid('11'))->>'error' = 'too_many', 'límite diario');
insert into public.feature_switch_scopes(switch_key, environment, zone_id, enabled)
  values ('socure_docv_enabled', 'production', '00000000-0000-0000-0000-0000000000c1', true);
select t.alta('12', 'production'); select t.alta('13', 'production');
select t.ok((select socure_monthly_cap_usd is null and socure_total_credit_usd = 1000 and socure_eval_cost_usd = 0.80
  from public.app_settings), 'sin tope mensual y crédito de 1000');
select set_config('test.uid', t.uid('13')::text, false);
select t.ok(public.my_socure_docv_state_v1() = '{"available": true, "status": null}', 'con crédito se ofrece');
update public.app_settings set socure_total_credit_usd = 1, socure_eval_cost_usd = 1;
select t.ok(public.socure_docv_reserve_v1(t.uid('12'))->>'ok' = 'true', 'primera de Producción');
select t.ok(public.socure_docv_reserve_v1(t.uid('13'))->>'error' = 'monthly_cap', 'crédito agotado');
select t.ok(public.my_socure_docv_state_v1() = '{"available": false}', 'crédito agotado: fotos a mano');
update public.socure_docv_checks set eval_id = 'eval-12' where user_id = t.uid('12');
select set_config('test.uid', t.uid('12')::text, false);
select t.ok(public.my_socure_docv_state_v1() = '{"available": true, "status": "pending"}', 'la que está en curso sigue');
update public.socure_docv_checks set created_at = now() - interval '70 days' where user_id = t.uid('12');
select t.ok(not public.socure_docv_within_budget_v1(), 'el crédito cuenta todos los meses');
update public.app_settings set socure_total_credit_usd = 100, socure_monthly_cap_usd = 1;
select t.ok(public.socure_docv_within_budget_v1(), 'el tope mensual opcional solo cuenta el mes');
select t.ok(not has_function_privilege('authenticated', 'public.socure_docv_within_budget_v1()', 'execute'), 'gasto privado');
select set_config('test.uid', t.uid('07')::text, false);
select t.ok(public.my_socure_docv_state_v1() = '{"available": false}', 'no disponible en Bolivia');
select t.ok(not has_table_privilege('authenticated', 'public.socure_docv_checks', 'select')
  and has_column_privilege('authenticated', 'public.socure_docv_checks', 'status', 'select')
  and not has_column_privilege('authenticated', 'public.socure_docv_checks', 'number_hmac', 'select'),
  'el conductor no ve las huellas');

-- 10. Fotos de Socure: se ofrecen hasta que envía su carnet, solo con las tres y solo a su dueño.
select t.alta('21'); select t.socure('21', 'accepted'); select set_config('test.uid', t.uid('21')::text, false);
select t.ok(not public.my_socure_docv_state_v1() ? 'photos', 'sin fotos guardadas');
update public.socure_docv_checks set photo_front_path = 'f', photo_back_path = 'r' where user_id = t.uid('21');
select t.ok(not public.my_socure_docv_state_v1() ? 'photos', 'faltando una no se ofrecen');
update public.socure_docv_checks set photo_selfie_path = 's', completed_at = now() - interval '1 minute' where user_id = t.uid('21');
select t.ok(public.my_socure_docv_state_v1()->'photos' @> '{"front":"f","back":"r","selfie":"s"}', 'fotos listas');
select t.ok(public.my_socure_docv_state_v1()->>'status' = 'accepted', 'con fotos sigue el estado');
select t.carnet('21', '21212121-2');
update public.driver_documents set updated_at = now() where driver_id = t.uid('21');
select t.ok(not public.my_socure_docv_state_v1() ? 'photos', 'ya enviado: no se ofrecen otra vez');
select t.ok(not has_column_privilege('authenticated', 'public.socure_docv_checks', 'photo_front_path', 'select'), 'rutas privadas');

-- 11. Probar con Socure de Producción: solo la cuenta elegida; el resto de la Prueba sigue en el sandbox.
update public.feature_switch_scopes set enabled = false where switch_key = 'socure_docv_enabled' and environment = 'production';
select t.alta('22'); select t.alta('23'); select t.alta('24', 'production');
insert into public.socure_docv_production_testers(user_id) values (t.uid('22'));
select t.ok(public.socure_docv_reserve_v1(t.uid('22'))->>'environment' = 'production', 'la elegida llama a Producción');
select t.ok(public.socure_docv_reserve_v1(t.uid('23'))->>'environment' = 'preview', 'las demás siguen en el sandbox');
select t.ok(public.socure_docv_reserve_v1(t.uid('24'))->>'error' = 'feature_off', 'Producción sigue apagada');
select t.socure('22', 'accepted', 'preview');
select t.ok((public.socure_docv_current_v1(t.uid('22'))).id is null, 'un resultado del sandbox no le sirve');
select t.socure('22', 'accepted', 'production', 'hmacp');
select t.ok((public.socure_docv_current_v1(t.uid('22'))).environment = 'production', 'su resultado de Producción sí');
select set_config('test.uid', t.uid('22')::text, false);
select t.ok(public.my_socure_docv_state_v1()->>'status' = 'accepted', 'la app ve ese resultado');
select t.ok(not has_table_privilege('authenticated', 'public.socure_docv_production_testers', 'select')
  and not has_function_privilege('authenticated', 'public.socure_docv_env_v1(uuid)', 'execute'), 'lista privada');

-- 12. Corrigió la licencia con el carnet rechazado: se verifica con Socure, pero lo aprueba una persona.
select t.alta('25'); select t.alta('26'); select t.alta('27');
update public.driver_profiles set manual_review_required = true where id = t.uid('25');
select t.ok(public.socure_docv_access_v1(t.uid('25')) is null, 'en manos de una persona también va a Socure');
select t.socure('25', 'accepted'); select t.carnet('25', '25252525-2');
select t.ok(coalesce(t.evalua('25')->>'decision', '') not in ('approved', 'would_approve'), 'y no se aprueba solo');
update public.driver_profiles set approval_status = 'approved' where id = t.uid('26');
update public.driver_profiles set approval_status = 'suspended' where id = t.uid('27');
select t.ok(public.socure_docv_access_v1(t.uid('26')) = 'not_allowed' and public.socure_docv_access_v1(t.uid('27')) = 'not_allowed',
  'aprobado y suspendido siguen sin Socure');
