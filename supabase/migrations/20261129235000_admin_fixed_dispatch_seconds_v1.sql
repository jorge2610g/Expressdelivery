-- Precio fijo uno a uno: 30 segundos por conductor y ajustable desde el panel administrativo.
update public.app_settings set fixed_dispatch_seconds = 30 where id = true;

create or replace function public.admin_fixed_dispatch_seconds_set_v1(p_seconds integer)
returns integer
language plpgsql
security definer
set search_path to 'public'
as $$
begin
  if not public.is_admin() then
    raise exception 'No autorizado';
  end if;
  if p_seconds is null or p_seconds < 10 or p_seconds > 120 then
    raise exception 'Los segundos deben estar entre 10 y 120';
  end if;
  update public.app_settings set fixed_dispatch_seconds = p_seconds where id = true;
  return p_seconds;
end;
$$;
revoke all on function public.admin_fixed_dispatch_seconds_set_v1(integer) from public, anon;
grant execute on function public.admin_fixed_dispatch_seconds_set_v1(integer) to authenticated;
