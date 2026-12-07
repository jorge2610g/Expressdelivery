-- Pasajeros: no hay aprobación de administrador. Todo caso que antes iba a «revisión manual» pasa a
-- «volver a pedir» (retry), cuenta como intento fallido (3 por 24 h) y al agotarse espera 24 horas.
create or replace function public.passenger_identity_no_manual_review()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.status = 'manual_review' then
    new.status := 'retry';
  end if;
  return new;
end;
$$;
revoke all on function public.passenger_identity_no_manual_review() from public, anon, authenticated;
drop trigger if exists a0_passenger_identity_no_manual_review on public.passenger_identity;
create trigger a0_passenger_identity_no_manual_review
  before insert or update of status on public.passenger_identity
  for each row execute function public.passenger_identity_no_manual_review();

-- Los que ya estaban en revisión pasan a «volver a pedir» sin contar un fallo de más.
update public.passenger_identity set status = 'retry', updated_at = now() where status = 'manual_review';
delete from public.passenger_identity_failures f
 where f.created_at >= now() - interval '1 minute'
   and exists (select 1 from public.passenger_identity i where i.user_id = f.user_id and i.status = 'retry' and i.updated_at >= now() - interval '1 minute');
