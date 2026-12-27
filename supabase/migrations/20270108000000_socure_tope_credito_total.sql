-- Pedido del propietario (2026-12-27): sin tope mensual; el tope es el crédito total de Socure (US$ 1.000).
-- Al agotarse, el conductor sigue con las fotos a mano y la revisión de siempre.
-- Solo cuenta Producción (el sandbox es gratis), que sigue apagada.
alter table public.app_settings
  add column if not exists socure_total_credit_usd numeric(10,2) not null default 1000.00;
alter table public.app_settings
  alter column socure_monthly_cap_usd drop not null,
  alter column socure_monthly_cap_usd set default null;
update public.app_settings set socure_monthly_cap_usd = null where id = true;
comment on column public.app_settings.socure_total_credit_usd is
  'Crédito total (US$) de Socure para Producción. Al agotarse salen las fotos a mano. Subirlo si se compra más.';
comment on column public.app_settings.socure_monthly_cap_usd is
  'Tope mensual opcional (US$) de Socure en Producción. Vacío = sin tope mensual.';

-- ¿Queda dinero para una verificación más de Producción?
create or replace function public.socure_docv_within_budget_v1()
returns boolean
language sql stable security definer set search_path to 'public' as $$
  select (u.total + 1) * s.socure_eval_cost_usd <= s.socure_total_credit_usd
     and (s.socure_monthly_cap_usd is null or (u.mes + 1) * s.socure_eval_cost_usd <= s.socure_monthly_cap_usd)
    from public.app_settings s,
         (select count(*) as total,
                 count(*) filter (where created_at >= date_trunc('month', now() at time zone 'utc') at time zone 'utc') as mes
            from public.socure_docv_checks
           where environment = 'production' and not (eval_id like 'reserva-%' and status = 'error')) u
   where s.id = true
$$;
revoke all on function public.socure_docv_within_budget_v1() from public, anon, authenticated;
grant execute on function public.socure_docv_within_budget_v1() to service_role;

-- Sin crédito la app ni ofrece Socure (salvo que ya tenga una verificación hecha o en curso).
create or replace function public.my_socure_docv_state_v1(p_zone uuid default null)
returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare v_env text; v_status text;
begin
  if public.socure_docv_access_v1(auth.uid(), p_zone) is not null then
    return jsonb_build_object('available', false);
  end if;
  v_env := public.feature_switch_env_v1(auth.uid());
  select c.status into v_status from public.socure_docv_checks c
   where c.user_id = auth.uid() and c.environment = v_env and c.eval_id not like 'reserva-%'
   order by c.created_at desc limit 1;
  if v_env = 'production' and coalesce(v_status, 'error') = 'error'
     and public.socure_docv_within_budget_v1() is not true then
    return jsonb_build_object('available', false);
  end if;
  return jsonb_build_object('available', true, 'status', v_status);
end $$;
revoke all on function public.my_socure_docv_state_v1(uuid) from public, anon;
grant execute on function public.my_socure_docv_state_v1(uuid) to authenticated, service_role;

create or replace function public.socure_docv_reserve_v1(p_user uuid, p_zone uuid default null)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare v_error text; v_env text; v_id uuid := gen_random_uuid();
begin
  v_error := public.socure_docv_access_v1(p_user, p_zone);
  if v_error is not null then return jsonb_build_object('ok', false, 'error', v_error); end if;
  perform pg_advisory_xact_lock(hashtext('socure_docv_reserve'));
  v_env := public.feature_switch_env_v1(p_user);
  if (select count(*) from public.socure_docv_checks
       where user_id = p_user and created_at >= now() - interval '24 hours') >= 5 then
    return jsonb_build_object('ok', false, 'error', 'too_many');
  end if;
  -- El código sigue siendo «monthly_cap»: es el que ya entienden la función y la app.
  if v_env = 'production' and public.socure_docv_within_budget_v1() is not true then
    return jsonb_build_object('ok', false, 'error', 'monthly_cap');
  end if;
  insert into public.socure_docv_checks(id, user_id, role, eval_id, status, environment)
  values (v_id, p_user, 'driver', 'reserva-' || v_id, 'pending', v_env);
  return jsonb_build_object('ok', true, 'check_id', v_id, 'environment', v_env);
end $$;
revoke all on function public.socure_docv_reserve_v1(uuid, uuid) from public, anon, authenticated;
grant execute on function public.socure_docv_reserve_v1(uuid, uuid) to service_role;
