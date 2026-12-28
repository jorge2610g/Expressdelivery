-- El aviso «Actualización disponible» ya no se enciende solo cuando Google Play
-- muestra una versión nueva en Producción (propietario, 2026-12-28): la app
-- todavía podía estar en revisión. La versión queda anotada, apagada, y el
-- aviso se enciende en el panel (admin_save_android_update_distribution).
create or replace function public.publish_verified_play_build(p_job_id uuid)
returns void
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  insert into public.app_update_distributions (
    build_job_id, channel, platform, version_name, build_number,
    is_current, is_critical, notes, changed_by, updated_at
  )
  select j.id, 'production', 'android', j.version_name, j.build_number,
    false, false, '', null, now()
  from public.build_jobs j
  where j.id = p_job_id
    and j.platform = 'android'
    and j.status = 'ready'
    and j.signing_mode = 'production'
    and j.apk_url is not null
    and j.aab_url is not null
  on conflict (build_job_id, channel) do nothing;
end;
$$;
revoke all on function public.publish_verified_play_build(uuid) from public, anon, authenticated;
