-- Probar Socure de Producción solo con cuentas elegidas (pedido del propietario, 2026-12-27).
-- La cuenta sigue siendo de Prueba y con sus interruptores de Prueba; solo cambia a qué Socure se llama.
-- Gasta el crédito real y cuenta para su tope. No enciende nada: Producción sigue apagada para los demás.
create table if not exists public.socure_docv_production_testers (
  user_id uuid primary key references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);
alter table public.socure_docv_production_testers enable row level security;
revoke all on public.socure_docv_production_testers from public, anon, authenticated;
grant all on public.socure_docv_production_testers to service_role;

create or replace function public.socure_docv_env_v1(p_user uuid)
returns text language sql stable security definer set search_path to 'public' as $$
  select case when exists (select 1 from public.socure_docv_production_testers t where t.user_id = p_user)
              then 'production' else public.feature_switch_env_v1(p_user) end
$$;
revoke all on function public.socure_docv_env_v1(uuid) from public, anon, authenticated;
grant execute on function public.socure_docv_env_v1(uuid) to service_role;

do $$
declare f text; v_def text;
begin
  foreach f in array array['public.socure_docv_current_v1(uuid)', 'public.socure_docv_reserve_v1(uuid,uuid)',
                           'public.my_socure_docv_state_v1(uuid)'] loop
    v_def := pg_get_functiondef(f::regprocedure);
    if position('public.socure_docv_env_v1(' in v_def) = 0 then
      if position('public.feature_switch_env_v1(' in v_def) = 0 then
        raise exception 'No se encontró el entorno en %', f;
      end if;
      execute replace(v_def, 'public.feature_switch_env_v1(', 'public.socure_docv_env_v1(');
    end if;
  end loop;
end $$;
