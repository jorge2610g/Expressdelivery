-- Socure da US$ 1.000 de crédito CADA MES (confirmado en su documentación), no una sola vez, y cobra lo que pase de ahí.
-- El tope deja de ser total y pasa a ser mensual, con US$ 50 de margen. Al llegar, el conductor sube las fotos a mano.
alter table public.app_settings alter column socure_total_credit_usd drop not null, alter column socure_total_credit_usd drop default;
update public.app_settings set socure_total_credit_usd = null, socure_monthly_cap_usd = 950 where id = true;
create or replace function public.socure_docv_within_budget_v1() returns boolean
language sql stable security definer set search_path to 'public' as $$
  select (u.mes + 1) * s.socure_eval_cost_usd <= coalesce(s.socure_monthly_cap_usd, 950)
     and (s.socure_total_credit_usd is null or (u.total + 1) * s.socure_eval_cost_usd <= s.socure_total_credit_usd)
    from public.app_settings s,
         (select count(*) as total,
                 count(*) filter (where created_at >= date_trunc('month', now() at time zone 'utc') at time zone 'utc') as mes
            from public.socure_docv_checks
           where environment = 'production' and not (eval_id like 'reserva-%' and status = 'error')) u
   where s.id = true
$$;
