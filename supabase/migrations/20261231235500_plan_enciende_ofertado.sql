-- Comprar un plan enciende «Ofertado» solo (propietario, 2026-12-26).
-- Solo al pasar de no tener plan vigente a tenerlo; renovar con el plan vigente respeta la elección.
create or replace function public.driver_plan_turns_offered_on_v1()
returns trigger language plpgsql security definer set search_path to 'public' as $function$
begin
  if new.status = 'active' and new.expires_at > now()
     and (tg_op = 'INSERT' or old.status is distinct from 'active' or old.expires_at is null or old.expires_at <= now()) then
    update public.driver_work_modes set offered = true, updated_at = now()
     where driver_id = new.driver_id and not offered;
  end if;
  return null;
end;
$function$;
revoke all on function public.driver_plan_turns_offered_on_v1() from public, anon, authenticated;

drop trigger if exists driver_plan_turns_offered_on on public.driver_zone_subscriptions;
create trigger driver_plan_turns_offered_on
  after insert or update of status, expires_at on public.driver_zone_subscriptions
  for each row execute function public.driver_plan_turns_offered_on_v1();

-- Lo guardado hasta hoy se eligió con la regla anterior (precio fijo sin plan).
update public.driver_work_modes set offered = true, updated_at = now() where not offered;
