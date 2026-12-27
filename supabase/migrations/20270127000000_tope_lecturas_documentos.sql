-- Pedido por el propietario: 2.000 lecturas de documentos al mes (antes 300). Cada carnet usa ahora 3 lecturas y la
-- licencia 1. El tope diario por conductor sube de 8 a 20 para que quepan los 3 intentos; con 8, el tercero esperaba 24 horas.
alter table public.app_settings
  alter column doc_review_monthly_cap set default 2000,
  alter column doc_review_max_per_driver_day set default 20;
update public.app_settings set doc_review_monthly_cap = 2000, doc_review_max_per_driver_day = 20 where id = true;
