-- Un conductor suspendido que ya está en un viaje debe poder finalizarlo.
-- Al completar, advance_trip pasa su estado de «busy» a «online», y el bloqueo de
-- suspensión lo rechazaba («No se pudo finalizar: Estás suspendido…»).
-- Ahora, si venía de un servicio («busy»), termina el viaje y queda fuera de línea;
-- conectarse desde «offline» sigue bloqueado mientras dure la suspensión.
create or replace function public.block_suspended_driver_online()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_until timestamptz;
begin
  if new.online_status = 'online' and old.online_status is distinct from 'online' then
    select suspended_until into v_until from public.driver_integrity_state
     where driver_id = new.id;
    if v_until is not null and v_until > now() then
      if old.online_status = 'busy' then
        new.online_status := 'offline';
        return new;
      end if;
      raise exception 'Estás suspendido por irregularidad en tu cuenta. Podrás conectarte de nuevo el %.',
        to_char(v_until at time zone 'America/La_Paz', 'DD/MM/YYYY HH24:MI');
    end if;
  end if;
  return new;
end $$;
revoke all on function public.block_suspended_driver_online() from public, anon, authenticated;
