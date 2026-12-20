-- Pantalla «¿Cómo quieres usar Express?»: se muestra una sola vez a usuarios nuevos.
-- Todos los usuarios existentes quedan marcados (no la ven).
alter table public.users add column if not exists mode_chosen_at timestamptz;

update public.users
   set mode_chosen_at = coalesce(created_at, now())
 where mode_chosen_at is null;

create or replace function public.mark_mode_chosen_v1()
returns void
language plpgsql
security definer
set search_path = public
as $$
begin
  if auth.uid() is null then
    raise exception 'No autorizado';
  end if;
  update public.users
     set mode_chosen_at = coalesce(mode_chosen_at, now())
   where id = auth.uid();
end;
$$;

revoke all on function public.mark_mode_chosen_v1() from public, anon;
grant execute on function public.mark_mode_chosen_v1() to authenticated;
