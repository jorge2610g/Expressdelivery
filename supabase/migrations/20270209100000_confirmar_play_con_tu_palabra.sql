-- Lanzar la actualización crítica con la confirmación del administrador, sin
-- esperar a que el sondeo de Google Play registre la versión (propietario,
-- 2026-12-29). La compilación ya queda anotada sola al subir a Prueba interna
-- (build_jobs); el administrador solo confirma que ya está en Producción.
-- No toca app_release_gate: el sondeo sigue registrando lo que Google Play dice.
create or replace function public.admin_confirm_play_release_v1(
  p_build_id uuid,
  p_notes text default '',
  p_confirmed boolean default false
) returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_job public.build_jobs%rowtype;
  v_distribution_id uuid;
  v_release_id uuid;
  v_store_build integer;
  v_published_build integer;
  v_notes text := trim(coalesce(p_notes, ''));
  v_url text := 'https://play.google.com/store/apps/details?id=com.express.usuario1';
begin
  perform public.admin_assert_environment('production');
  if auth.uid() is null or not public.is_admin() then
    raise exception 'No autorizado para gestionar avisos de Producción';
  end if;
  if not coalesce(p_confirmed, false) then
    raise exception 'Confirma que la versión ya está en Producción de Play Store';
  end if;
  if length(v_notes) > 800 then
    raise exception 'Las notas pueden contener como máximo 800 caracteres';
  end if;

  select * into v_job from public.build_jobs b where b.id = p_build_id for share;
  if not found or v_job.platform is distinct from 'android'
    or v_job.status is distinct from 'ready'
    or v_job.signing_mode is distinct from 'production'
    or v_job.aab_url is null
    or v_job.artifact_type not in (
      'aab','single-app-candidate-apk+aab','candidate-apk+aab','apk+aab'
    ) then
    raise exception 'Se requiere un AAB Android oficial, listo y firmado';
  end if;

  -- Nunca volver a una versión anterior a la que ya está publicada.
  select g.production_store_build_number into v_store_build
  from public.app_release_gate g where g.platform = 'android';
  select max(r.build_number) into v_published_build
  from public.app_releases r
  where r.platform = 'android' and r.status = 'published';
  if v_job.build_number < greatest(coalesce(v_store_build, 0), coalesce(v_published_build, 0)) then
    raise exception 'Ya hay una versión más nueva publicada';
  end if;

  insert into public.app_update_distributions (
    build_job_id, channel, version_name, build_number,
    is_current, is_critical, notes, play_store_url, changed_by, updated_at
  ) values (
    v_job.id, 'production', v_job.version_name, v_job.build_number,
    true, true, v_notes, v_url, auth.uid(), now()
  ) on conflict (build_job_id, channel) do update set
    is_current = true,
    is_critical = true,
    notes = excluded.notes,
    play_store_url = excluded.play_store_url,
    changed_by = excluded.changed_by,
    updated_at = now()
  returning id into v_distribution_id;

  insert into public.app_releases (
    platform, version_name, build_number, apk_url, aab_url,
    play_store_url, changelog, mandatory, status,
    build_job_id, published_by, published_at, updated_at
  ) values (
    'android', v_job.version_name, v_job.build_number, v_job.apk_url,
    v_job.aab_url, v_url, v_notes, true, 'published',
    v_job.id, auth.uid(), now(), now()
  ) on conflict (platform, build_number) do update set
    version_name = excluded.version_name,
    apk_url = excluded.apk_url,
    aab_url = excluded.aab_url,
    play_store_url = excluded.play_store_url,
    changelog = excluded.changelog,
    mandatory = true,
    status = 'published',
    build_job_id = excluded.build_job_id,
    published_by = excluded.published_by,
    published_at = now(),
    updated_at = now()
  returning id into v_release_id;

  update public.app_releases
    set status = 'disabled', updated_at = now()
  where platform = 'android' and status = 'published' and id <> v_release_id;

  perform public.admin_log_action(
    'update', 'app_update_distribution', v_distribution_id::text,
    jsonb_build_object(
      'build_job_id', v_job.id, 'version_name', v_job.version_name,
      'build_number', v_job.build_number, 'is_critical', true,
      'confirmacion_manual', true
    )
  );
  return jsonb_build_object(
    'version_name', v_job.version_name,
    'build_number', v_job.build_number
  );
end;
$$;
revoke all on function public.admin_confirm_play_release_v1(uuid, text, boolean) from public, anon;
grant execute on function public.admin_confirm_play_release_v1(uuid, text, boolean) to authenticated;
