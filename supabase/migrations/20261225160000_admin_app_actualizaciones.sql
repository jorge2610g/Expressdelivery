-- Actualizaciones de la app Android del panel: el flujo oficial guarda aquí cada APK y la app lo ofrece.
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types)
values ('admin-app', 'admin-app', false, 104857600, array['application/vnd.android.package-archive'])
on conflict (id) do nothing;

create table if not exists public.admin_app_releases (
  build integer primary key check (build > 0),
  version text not null,
  path text not null unique,
  sha256 text not null check (sha256 ~ '^[0-9a-f]{64}$'),
  size_bytes bigint not null check (size_bytes > 0),
  notes text not null default '',
  created_at timestamptz not null default now()
);
alter table public.admin_app_releases enable row level security;
revoke all on public.admin_app_releases from public, anon, authenticated;
grant select, insert, update on public.admin_app_releases to service_role;

-- La última versión, solo para quien entra al panel (administrador u operador activo).
create or replace function public.admin_app_latest_v1() returns jsonb
language sql stable security definer set search_path to 'public' as $$
  select case when public.admin_has_panel_access() then (
    select jsonb_build_object('build', r.build, 'version', r.version, 'path', r.path, 'sha256', r.sha256,
      'size_bytes', r.size_bytes, 'notes', r.notes, 'created_at', r.created_at)
    from public.admin_app_releases r order by r.build desc limit 1) end;
$$;
revoke all on function public.admin_app_latest_v1() from public, anon;
grant execute on function public.admin_app_latest_v1() to authenticated;

drop policy if exists admin_app_read on storage.objects;
create policy admin_app_read on storage.objects for select to authenticated
  using (bucket_id = 'admin-app' and public.admin_has_panel_access());
