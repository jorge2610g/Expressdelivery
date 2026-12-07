-- La verificación de identidad del pasajero, mientras se prueba, solo corre para cuentas de Prueba.
-- El interruptor del panel es uno solo; esta función decide por cuenta. Producción no cambia aunque esté encendido.
-- Cuando se quiera abrir a Producción se reemplaza esta función en otra migración.
create or replace function public.passenger_identity_enabled_for_v1(p_user uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select p_user is not null
    and coalesce((select s.passenger_identity_verification_enabled from public.app_settings s where s.id = true), false)
    and exists (
      select 1 from public.account_runtime_bindings b
      where b.user_id = p_user and b.environment = 'preview'
    );
$$;

create or replace function public.passenger_identity_enabled_v1()
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.passenger_identity_enabled_for_v1(auth.uid());
$$;

revoke all on function public.passenger_identity_enabled_for_v1(uuid) from public, anon, authenticated;
grant execute on function public.passenger_identity_enabled_for_v1(uuid) to service_role;
