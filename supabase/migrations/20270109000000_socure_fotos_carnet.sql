-- Fotos del carnet y la selfie tomadas en Socure (pedido del propietario, 2026-12-27).
-- El webhook las guarda en la carpeta privada del conductor (`driver-onboarding`) y aquí quedan sus rutas.
-- La app las propone ya cargadas: el conductor solo revisa su RUT y guarda. Luxand compara la cara con ese frente.
-- No enciende nada: Producción sigue apagada.
alter table public.socure_docv_checks
  add column if not exists photo_front_path text,
  add column if not exists photo_back_path text,
  add column if not exists photo_selfie_path text;

create or replace function public.my_socure_docv_state_v1(p_zone uuid default null)
returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare v_env text; c public.socure_docv_checks%rowtype; v_photos jsonb;
begin
  if public.socure_docv_access_v1(auth.uid(), p_zone) is not null then
    return jsonb_build_object('available', false);
  end if;
  v_env := public.feature_switch_env_v1(auth.uid());
  select x.* into c from public.socure_docv_checks x
   where x.user_id = auth.uid() and x.environment = v_env and x.eval_id not like 'reserva-%'
   order by x.created_at desc limit 1;
  if v_env = 'production' and coalesce(c.status, 'error') = 'error'
     and public.socure_docv_within_budget_v1() is not true then
    return jsonb_build_object('available', false);
  end if;
  -- Solo mientras no haya enviado su carnet después de esta verificación.
  if c.photo_front_path is not null and c.photo_back_path is not null and c.photo_selfie_path is not null
     and c.status in ('accepted', 'review', 'rejected')
     and not exists (select 1 from public.driver_documents d
                       join public.driver_document_requirements r on r.id = d.requirement_id
                      where d.driver_id = auth.uid() and d.updated_at > c.completed_at
                        and public.driver_auto_approval_code_kind_v1(r.code) = 'identity') then
    v_photos := jsonb_build_object('front', c.photo_front_path, 'back', c.photo_back_path, 'selfie', c.photo_selfie_path,
      'expires_on', c.document_expires_on);
  end if;
  return jsonb_strip_nulls(jsonb_build_object('photos', v_photos))
      || jsonb_build_object('available', true, 'status', c.status);
end $$;
revoke all on function public.my_socure_docv_state_v1(uuid) from public, anon;
grant execute on function public.my_socure_docv_state_v1(uuid) to authenticated, service_role;
