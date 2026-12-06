-- Verificación por WhatsApp: exigencia del servidor (parte B).
-- Requiere la migración 20261206140000. Respeta whatsapp_verification_enabled:
-- apagado = no se exige ni se bloquea nada.
--
-- IMPORTANTE: aplicar SOLO cuando la app Android de los usuarios ya incluya la
-- pantalla de verificación (APK posterior a 1.6.9+188). Con el APK anterior, un
-- pasajero o conductor sin verificar no tendría cómo verificar desde la app.
--
-- Se exige a la propia persona (auth.uid() = la cuenta):
--  * pasajero: al crear un ride_request (insert directo, RPC o cualquier ruta);
--  * conductor: al pasar offline -> online (no corta a quien ya está en línea ni
--    bloquea busy -> online al terminar un viaje).
-- Quedan fuera: service role, cron, panel admin y procesos internos (auth.uid()
-- nulo o de otra cuenta), conductores simulados (sim-%@example.invalid) y los
-- pedidos de restaurantes (merchant_courier).
-- Error: mensaje claro en español; el código estable va en hint y detail:
--   whatsapp_verification_required  (teléfono sin verificar)
--   whatsapp_phone_required         (no hay teléfono guardado)

create or replace function public.whatsapp_raise_if_required(p_user uuid)
returns void
language plpgsql stable security definer set search_path to '' as $$
declare v_req text;
begin
  v_req := public.whatsapp_requirement_v1(p_user);
  if v_req = 'no_phone' then
    raise exception 'Agrega tu número de WhatsApp para continuar.'
      using errcode = 'P0001', hint = 'whatsapp_phone_required', detail = 'whatsapp_phone_required';
  elsif v_req = 'unverified' then
    raise exception 'Verifica tu número de WhatsApp para continuar.'
      using errcode = 'P0001', hint = 'whatsapp_verification_required', detail = 'whatsapp_verification_required';
  end if;
end $$;
revoke all on function public.whatsapp_raise_if_required(uuid) from public, anon, authenticated;

create or replace function public.guard_ride_whatsapp_verification()
returns trigger
language plpgsql security definer set search_path to '' as $$
begin
  if auth.uid() is null or auth.uid() is distinct from new.passenger_id then return new; end if;
  if coalesce(new.merchant_courier, false) then return new; end if;
  perform public.whatsapp_raise_if_required(new.passenger_id);
  return new;
end $$;
revoke all on function public.guard_ride_whatsapp_verification() from public, anon, authenticated;
drop trigger if exists a1_whatsapp_verification_guard on public.ride_requests;
create trigger a1_whatsapp_verification_guard
  before insert on public.ride_requests
  for each row execute function public.guard_ride_whatsapp_verification();

create or replace function public.guard_driver_whatsapp_online()
returns trigger
language plpgsql security definer set search_path to '' as $$
begin
  if new.online_status = 'online'
     and coalesce(old.online_status, 'offline') not in ('online', 'busy')
     and auth.uid() is not distinct from new.id then
    perform public.whatsapp_raise_if_required(new.id);
  end if;
  return new;
end $$;
revoke all on function public.guard_driver_whatsapp_online() from public, anon, authenticated;
-- El prefijo zz_ la deja después de los guardas que reescriben online_status.
drop trigger if exists zz_whatsapp_verification_online_guard on public.driver_profiles;
create trigger zz_whatsapp_verification_online_guard
  before update of online_status on public.driver_profiles
  for each row execute function public.guard_driver_whatsapp_online();
