-- Permite los servicios 'moto' (Moto Express + Moto Plus) y 'motorcycle_comfort'
-- (solo Moto Plus) en driver_championships.service_key.
alter table public.driver_championships
  drop constraint if exists driver_championships_service_key_check;

alter table public.driver_championships
  add constraint driver_championships_service_key_check
  check (service_key = any (array['*','economy','motorcycle','motorcycle_comfort','moto','comfort','xl']));

-- Campeonato Express Diciembre (produccion, Trinidad): cuenta Moto Express y Moto Plus.
update public.driver_championships
   set service_key = 'moto', updated_at = now()
 where id = '37e423d6-4657-49e7-b1b1-ea6b4adf7d57'
   and channel = 'production'
   and finalized_at is null;
