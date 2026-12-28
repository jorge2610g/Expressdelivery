-- `cobros_por_entorno` se aplicó borrando esta columna; las reglas del repositorio
-- no permiten borrar columnas, así que se conserva, sin uso.
alter table public.fare_time_rules
  add column if not exists applies_in_preview boolean not null default true;
comment on column public.fare_time_rules.applies_in_preview is
  'Sin uso desde cobros_por_entorno: cada entorno tiene sus filas (columna channel).';
