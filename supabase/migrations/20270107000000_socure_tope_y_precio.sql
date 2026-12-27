-- Tope y precio de Socure indicados por el propietario (2026-12-27): US$ 10 al mes y US$ 0,80 por verificación.
-- Solo cuenta Producción, que sigue apagada. Requiere 20270105000000_socure_conductores_chile.
alter table public.app_settings
  alter column socure_monthly_cap_usd set default 10.00,
  alter column socure_eval_cost_usd set default 0.80;
update public.app_settings set socure_monthly_cap_usd = 10.00, socure_eval_cost_usd = 0.80 where id = true;
