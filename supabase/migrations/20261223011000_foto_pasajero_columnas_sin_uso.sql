-- Devuelve dos columnas vacías de passenger_identity que se habían quitado en el servidor el 2026-12-22.
-- El repositorio no permite borrar columnas sin una revisión aparte. Ya no se usan: las fotos del pasajero no
-- quedan pendientes de revisión.
alter table public.passenger_identity
  add column if not exists pending_photo_path text,
  add column if not exists pending_photo_at timestamptz;
comment on column public.passenger_identity.pending_photo_path is 'Sin uso: las fotos del pasajero no quedan en revisión.';
comment on column public.passenger_identity.pending_photo_at is 'Sin uso: las fotos del pasajero no quedan en revisión.';
