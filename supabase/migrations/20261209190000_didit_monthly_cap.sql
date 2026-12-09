-- Tope mensual de Didit (lector de carnets, ~US$0.20 por carnet).
-- Al llegar al tope, el lector pasa directo a Gemini (el de antes) hasta el mes siguiente.
-- No es un interruptor nuevo: cuelga de «didit_id_reader_enabled» (que sigue mandando).

alter table public.app_settings
  add column if not exists didit_monthly_cap_usd numeric(8,2) not null default 9.00;

comment on column public.app_settings.didit_monthly_cap_usd is
  'Gasto mensual máximo (US$) en lecturas de carnet con Didit. Al llegar, lee Gemini.';

-- Gasto de Didit del mes en curso (UTC), sumando lo que costó cada carnet leído con Didit.
create or replace function public.didit_month_usage_v1()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'month', to_char(date_trunc('month', now() at time zone 'utc'), 'YYYY-MM'),
    'reads', count(*),
    'spent_usd', coalesce(sum(j.estimated_cost_usd), 0),
    'cap_usd', (select s.didit_monthly_cap_usd from public.app_settings s where s.id = true),
    'within_budget',
      coalesce(sum(j.estimated_cost_usd), 0)
        < (select s.didit_monthly_cap_usd from public.app_settings s where s.id = true)
  )
  from public.document_review_jobs j
  where j.model = 'didit-id-verification'
    and j.created_at >= date_trunc('month', now() at time zone 'utc') at time zone 'utc';
$$;

revoke all on function public.didit_month_usage_v1() from public, anon, authenticated;
grant execute on function public.didit_month_usage_v1() to service_role;
