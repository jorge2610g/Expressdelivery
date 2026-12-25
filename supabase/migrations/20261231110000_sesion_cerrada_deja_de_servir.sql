-- Una sesión cerrada deja de servir al momento, no cuando caduca su permiso (1 h).
--
-- Al cerrar la sesión de una cuenta desde el servidor se borra auth.sessions, pero el
-- permiso (JWT) que ya tenía el teléfono seguía valiendo: podía tomar o pedir viajes.
-- PostgREST llama a esta función antes de cada petición. Si el permiso trae un
-- session_id que ya no existe, responde 401 con el mensaje «session_closed»; la app
-- lo reconoce y sale a la pantalla de entrada.
--
-- Las llamadas sin sesión (anónimas, service_role) no cambian. Un error inesperado al
-- comprobar deja pasar la petición: este control nunca puede tumbar la API.

create or replace function public.reject_closed_session_v1()
returns void
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  v_session text;
  v_closed boolean := false;
begin
  begin
    v_session := nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'session_id';
    if v_session is not null and v_session <> '' then
      v_closed := not exists (
        select 1 from auth.sessions s where s.id = v_session::uuid
      );
    end if;
  exception when others then
    v_closed := false;
  end;

  if v_closed then
    raise sqlstate 'PT401' using
      message = 'session_closed',
      detail = 'Tu sesión se cerró. Vuelve a entrar.';
  end if;
end;
$function$;

revoke all on function public.reject_closed_session_v1() from public;
grant execute on function public.reject_closed_session_v1() to anon, authenticated, service_role;

-- Para preguntar con la app quieta: si la sesión está cerrada, responde el control de arriba.
create or replace function public.session_alive_v1()
returns boolean
language sql
stable
set search_path to ''
as $function$ select auth.uid() is not null $function$;

revoke all on function public.session_alive_v1() from public, anon;
grant execute on function public.session_alive_v1() to authenticated;

-- Para apagarlo: alter role authenticator reset pgrst.db_pre_request; notify pgrst, 'reload config';
alter role authenticator set pgrst.db_pre_request = 'public.reject_closed_session_v1';
notify pgrst, 'reload schema';
notify pgrst, 'reload config';
