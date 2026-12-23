-- Las cuentas de comercio las crea solo el administrador en el panel (propietario, 2026-12-23).
-- Nadie puede enviar solicitudes de restaurante, tampoco llamando directo al servidor.
-- Para reabrir el registro: grant execute ... to authenticated en una migración nueva.
revoke execute on function public.marketplace_submit_merchant_application_v2(
  text, text, text, text, text, text, numeric, numeric, uuid, jsonb
) from public, anon, authenticated;
