-- Selfie del pasajero en Trinidad sin afectar a las apps anteriores a la 1.6.17 (build 206).
-- Pedido del propietario (2026-12-30): solo rostro, sin carnet; las apps viejas siguen pidiendo sin foto.
-- * Las apps 1.6.9 a 1.6.16 pedían carnet con passenger_identity_state_v1: en Trinidad ahora responde apagado.
--   Las apps nuevas no usan esa función (usan passenger_photo_state_v1).
-- * El servidor solo exige la foto en Trinidad cuando el último build Android informado es 206 o más.
--   Las más viejas, web, iPhone y sin dato no se bloquean (web e iPhone igual piden la selfie en pantalla).
-- * Iquique no cambia. Este cambio no enciende ningún interruptor.
-- Volver atrás: apagar el interruptor de Trinidad devuelve todo a como estaba.

create or replace function public.passenger_identity_trinidad_v1(p_user uuid)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select coalesce(public.feature_switch_zone_v1(p_user) = 'a6a6b163-77ee-454e-bc24-494748f6653d'::uuid, false);
$$;
revoke all on function public.passenger_identity_trinidad_v1(uuid) from public, anon, authenticated;

create or replace function public.passenger_identity_old_app_v1(p_user uuid)
returns boolean language sql stable security definer set search_path to 'public' as $$
  select public.passenger_identity_trinidad_v1(p_user) and coalesce((
    select t.app_build from public.native_push_tokens t
     where t.user_id = p_user and t.platform = 'android'
     order by t.last_seen_at desc nulls last limit 1), 0) < 206;
$$;
revoke all on function public.passenger_identity_old_app_v1(uuid) from public, anon, authenticated;

-- Cambios sobre funciones actuales: si el texto esperado no está una sola vez, no se aplica nada.
create or replace function pg_temp.cambiar(p_fn text, p_antes text, p_despues text)
returns void language plpgsql as $t$
declare v text;
begin
  select pg_get_functiondef(p.oid) into strict v from pg_proc p
   where p.pronamespace = 'public'::regnamespace and p.proname = p_fn;
  if (length(v) - length(replace(v, p_antes, ''))) <> length(p_antes) then
    raise exception 'No se encontró una sola vez el texto a cambiar en %', p_fn;
  end if;
  execute replace(v, p_antes, p_despues);
end $t$;

select pg_temp.cambiar('guard_ride_passenger_identity',
  'if not public.passenger_identity_enabled_for_v1(new.passenger_id) then return new; end if;',
  'if not public.passenger_identity_enabled_for_v1(new.passenger_id) then return new; end if;
  if public.passenger_identity_old_app_v1(new.passenger_id) then return new; end if;');

select pg_temp.cambiar('passenger_identity_state_v1',
  'if not public.passenger_identity_enabled_v1() then',
  'if not public.passenger_identity_enabled_v1() or public.passenger_identity_trinidad_v1(v_uid) then');
