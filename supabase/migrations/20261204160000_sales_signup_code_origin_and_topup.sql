-- Asesor de ventas: código opcional en el registro (correo y Google), origen del
-- registro y pago por diferencia (una persona se cuenta una sola vez).
--   Pasajero Bs 1; si luego es conductor aprobado, se suma la diferencia (Bs 1);
--   si entra directo como conductor, Bs 2.

-- 1) Origen del registro: 'qr' (enlace/QR) o 'codigo' (escrito por la persona)
alter table public.sales_attributions
  add column if not exists origin text not null default 'codigo'
  check (origin in ('qr', 'codigo'));

-- 2) Un pago por etapa: «registro» y «diferencia al ser conductor»
alter table public.sales_payouts
  add column if not exists stage text not null default 'registro'
  check (stage in ('registro', 'diferencia_conductor'));
alter table public.sales_payouts drop constraint if exists sales_payouts_attribution_id_key;
create unique index if not exists sales_payouts_attribution_stage_uidx
  on public.sales_payouts (attribution_id, stage);

-- 3) Validación del código antes de crear la cuenta (solo devuelve el nombre de pila)
create or replace function public.sales_code_preview(p_code text)
returns text
language sql
stable
security definer
set search_path to 'public'
as $$
  select split_part(trim(a.full_name), ' ', 1)
  from public.sales_advisors a
  where a.code = upper(trim(coalesce(p_code, ''))) and a.active
$$;
revoke all on function public.sales_code_preview(text) from public;
grant execute on function public.sales_code_preview(text) to anon, authenticated;

-- 4) Registro con correo: el origen viaja en los metadatos
create or replace function public.sales_attribute_on_signup()
returns trigger
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_code text := upper(trim(coalesce(new.raw_user_meta_data->>'sales_code', '')));
  v_origin text := case when new.raw_user_meta_data->>'sales_origin' = 'qr' then 'qr' else 'codigo' end;
  v_advisor uuid;
begin
  if v_code = '' then
    return new;
  end if;
  select id into v_advisor from public.sales_advisors where code = v_code and active;
  if v_advisor is null then
    return new;
  end if;
  insert into public.sales_attributions (user_id, advisor_id, role, origin)
    values (new.id, v_advisor, 'passenger', v_origin)
    on conflict (user_id) do nothing;
  return new;
exception when others then
  return new;
end
$$;

-- 5) Registro con Google / app: el código se envía después, con su origen
create or replace function public.sales_attach_my_code(p_code text, p_origin text default 'codigo')
returns jsonb
language plpgsql
security definer
set search_path to 'public', 'auth'
as $$
declare
  v_uid uuid := auth.uid();
  v_code text := upper(trim(coalesce(p_code, '')));
  v_advisor uuid;
  v_created timestamptz;
begin
  if v_uid is null then
    raise exception 'No autorizado';
  end if;
  if exists (select 1 from public.sales_attributions where user_id = v_uid) then
    return jsonb_build_object('status', 'already_attributed');
  end if;
  select au.created_at into v_created from auth.users au where au.id = v_uid;
  if v_created is null or v_created < now() - interval '3 days' then
    return jsonb_build_object('status', 'account_too_old');
  end if;
  select a.id into v_advisor from public.sales_advisors a where a.code = v_code and a.active;
  if v_advisor is null then
    return jsonb_build_object('status', 'invalid_code');
  end if;
  insert into public.sales_attributions (user_id, advisor_id, role, origin)
    values (v_uid, v_advisor,
            case when exists (select 1 from public.driver_profiles dp where dp.id = v_uid)
                 then 'driver' else 'passenger' end,
            case when p_origin = 'qr' then 'qr' else 'codigo' end)
    on conflict (user_id) do nothing;
  perform public.sales_refresh_registration(v_uid);
  return jsonb_build_object('status', 'attached');
end
$$;
revoke all on function public.sales_attach_my_code(text, text) from public, anon;
grant execute on function public.sales_attach_my_code(text, text) to authenticated;

-- 6) Evaluación del registro con pago por diferencia
create or replace function public.sales_refresh_registration(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path to 'public', 'auth'
as $$
declare
  a public.sales_attributions%rowtype;
  v_has_driver boolean;
  v_role text;
  v_driver_approved boolean;
  v_name text;
  v_phone text;
  v_email_ok boolean;
  v_dups integer := 0;
  v_rule public.sales_payout_rules%rowtype;
  v_pass_rule public.sales_payout_rules%rowtype;
  v_first public.sales_payouts%rowtype;
  v_diff numeric;
begin
  select * into a from public.sales_attributions where user_id = p_user_id;
  if a.id is null or a.flag_reason is not null then
    return;
  end if;

  select exists (select 1 from public.driver_profiles dp where dp.id = p_user_id) into v_has_driver;
  v_role := case when v_has_driver then 'driver' else 'passenger' end;

  -- Ya terminó el registro: solo puede faltar la diferencia por ser conductor aprobado.
  if a.registered_at is not null then
    if v_role <> 'driver' then
      return;
    end if;
    select exists (
      select 1 from public.driver_profiles dp
      where dp.id = p_user_id and dp.approval_status = 'approved'
    ) into v_driver_approved;
    if not v_driver_approved then
      return;
    end if;
    update public.sales_attributions set role = 'driver' where id = a.id;
    select * into v_rule from public.sales_payout_rules where role = 'driver' and active;
    select * into v_pass_rule from public.sales_payout_rules where role = 'passenger' and active;
    if v_rule.role is null then
      return;
    end if;
    select * into v_first from public.sales_payouts
      where attribution_id = a.id and stage = 'registro';
    if v_first.id is null or v_first.status = 'cancelado' then
      return;
    end if;
    if exists (select 1 from public.sales_payouts
               where attribution_id = a.id and stage = 'diferencia_conductor') then
      return;
    end if;
    if v_first.status = 'esperando_evidencia' then
      -- Aún no se pagó nada: un solo pago con el monto de conductor.
      update public.sales_payouts set amount = v_rule.amount, role = 'driver'
        where id = v_first.id;
    else
      v_diff := v_rule.amount - v_first.amount;
      if v_diff > 0 then
        insert into public.sales_payouts
          (attribution_id, advisor_id, role, amount, currency, status, stage, approved_at)
          values (a.id, a.advisor_id, 'driver', v_diff, v_rule.currency,
                  'por_pagar', 'diferencia_conductor', now())
          on conflict (attribution_id, stage) do nothing;
      end if;
    end if;
    return;
  end if;

  update public.sales_attributions set role = v_role where id = a.id;

  if v_role = 'driver' then
    select exists (
      select 1 from public.driver_profiles dp
      where dp.id = p_user_id and dp.approval_status = 'approved'
    ) into v_driver_approved;
    if not v_driver_approved then
      return;
    end if;
  else
    select u.full_name, u.phone, au.email_confirmed_at is not null
      into v_name, v_phone, v_email_ok
    from public.users u
    join auth.users au on au.id = u.id
    where u.id = p_user_id;
    if not (coalesce(v_email_ok, false)
            and nullif(trim(coalesce(v_name, '')), '') is not null
            and nullif(trim(coalesce(v_phone, '')), '') is not null) then
      return;
    end if;
    select count(*) into v_dups
    from public.users u2
    where u2.phone = v_phone and u2.id <> p_user_id;
    if v_dups > 0 then
      update public.sales_attributions
        set flag_reason = 'Teléfono repetido en otra cuenta'
        where id = a.id;
      return;
    end if;
  end if;

  update public.sales_attributions set registered_at = now() where id = a.id;

  insert into public.sales_verification_codes (user_id, code)
    values (p_user_id, lpad(floor(random() * 10000)::int::text, 4, '0'))
    on conflict (user_id) do nothing;

  select * into v_rule from public.sales_payout_rules where role = v_role and active;
  if v_rule.role is not null then
    insert into public.sales_payouts (attribution_id, advisor_id, role, amount, currency, status, stage)
      values (a.id, a.advisor_id, v_role, v_rule.amount, v_rule.currency, 'esperando_evidencia', 'registro')
      on conflict (attribution_id, stage) do nothing;
  end if;
end
$$;
