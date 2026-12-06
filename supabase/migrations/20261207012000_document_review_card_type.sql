-- Tipo de carnet boliviano (nuevo / antiguo): se guarda al elegirlo, se lee con frente y reverso y se muestra en el panel.
-- El carnet nuevo trae todos los datos en el frente; el antiguo reparte los datos entre frente y reverso.
create table if not exists public.document_review_card_types (
  driver_id uuid primary key references public.users(id) on delete cascade,
  card_type text not null check (card_type in ('new', 'old')),
  updated_at timestamptz not null default now()
);
alter table public.document_review_card_types enable row level security;
revoke all on public.document_review_card_types from public, anon, authenticated;
grant all on public.document_review_card_types to service_role;

alter table public.document_review_cases add column if not exists card_type text check (card_type in ('new', 'old'));

create or replace function public.set_my_identity_card_type_v1(p_type text)
returns void
language plpgsql security definer set search_path to 'public' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null or p_type not in ('new', 'old') then return; end if;
  if public.doc_review_access_v1(v_uid) is not null then return; end if;
  insert into public.document_review_card_types(driver_id, card_type) values (v_uid, p_type)
    on conflict (driver_id) do update set card_type = excluded.card_type, updated_at = now();
end $$;
revoke all on function public.set_my_identity_card_type_v1(text) from public, anon;
grant execute on function public.set_my_identity_card_type_v1(text) to authenticated;

create or replace function public.trg_document_review_case_card_type()
returns trigger
language plpgsql security definer set search_path to 'public' as $$
begin
  if new.kind = 'identity_card' and new.card_type is null then
    select t.card_type into new.card_type from public.document_review_card_types t where t.driver_id = new.driver_id;
  end if;
  return new;
exception when others then
  return new;
end $$;
revoke all on function public.trg_document_review_case_card_type() from public, anon, authenticated;
drop trigger if exists trg_document_review_case_card_type on public.document_review_cases;
create trigger trg_document_review_case_card_type before insert on public.document_review_cases
  for each row execute function public.trg_document_review_case_card_type();

create or replace function public.document_review_claim_v1(p_driver uuid, p_limit integer default 2)
returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare
  s record; j record; v_used integer; v_day integer; v_out jsonb := '[]'::jsonb; v_taken integer := 0;
  v_name text; v_ct text; v_typed record; v_capped boolean := false;
begin
  perform pg_advisory_xact_lock(hashtext('document_review_claim'));
  select * into s from public.app_settings where id = true;
  select coalesce(sum(case when status = 'running' then 1 else calls_spent end), 0)
    into v_used from public.document_review_jobs where created_at >= date_trunc('month', now())
      or started_at >= date_trunc('month', now());
  -- Trabajos abandonados que ya agotaron sus intentos: se cierran como «no se pudo leer».
  for j in
    select * from public.document_review_jobs
    where status = 'running' and started_at < now() - interval '5 minutes'
      and attempts >= coalesce(s.doc_review_max_attempts, 3)
    for update skip locked
  loop
    update public.document_review_jobs set status = 'error', error = 'abandoned', finished_at = now() where id = j.id;
    perform public.document_review_upsert_case_v1(j.id, array['unreadable'], null, 0, null, null, null);
  end loop;
  for j in
    select * from public.document_review_jobs
    where (status = 'pending' or (status = 'running' and started_at < now() - interval '5 minutes'))
      and attempts < coalesce(s.doc_review_max_attempts, 3)
      and next_attempt_at <= now()
      and (p_driver is null or driver_id = p_driver)
    order by created_at
    limit greatest(1, least(coalesce(p_limit, 2), 10))
    for update skip locked
  loop
    if public.doc_review_access_v1(j.driver_id) is not null then continue; end if;
    if v_used + v_taken + 1 > coalesce(s.doc_review_monthly_cap, 300) then v_capped := true; exit; end if;
    select coalesce(sum(case when status = 'running' then 1 else calls_spent end), 0) into v_day
      from public.document_review_jobs
      where driver_id = j.driver_id and started_at >= now() - interval '24 hours' and id <> j.id;
    if v_day >= coalesce(s.doc_review_max_per_driver_day, 8) then continue; end if;

    select d.document_number, d.expires_at, d.front_object_path, d.back_object_path into v_typed
      from public.driver_documents d where d.id = j.document_id;
    if v_typed.front_object_path is null then
      update public.document_review_jobs set status = 'error', error = 'missing_photos', finished_at = now()
        where id = j.id;
      continue;
    end if;
    select nullif(trim(full_name), '') into v_name from public.users where id = j.driver_id;
    select card_type into v_ct from public.document_review_card_types where driver_id = j.driver_id;
    update public.document_review_jobs
      set status = 'running', attempts = attempts + 1, started_at = now()
      where id = j.id;
    v_taken := v_taken + 1;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'job_id', j.id, 'driver_id', j.driver_id, 'kind', j.kind, 'front_path', v_typed.front_object_path,
      'back_path', case when j.kind = 'identity_card' and v_typed.back_object_path is distinct from v_typed.front_object_path then v_typed.back_object_path end,
      'card_type', case when j.kind = 'identity_card' then v_ct end,
      'typed_number', v_typed.document_number, 'typed_expires_at', v_typed.expires_at, 'full_name', v_name));
  end loop;
  return jsonb_build_object('jobs', v_out, 'capped', v_capped);
end $$;
revoke all on function public.document_review_claim_v1(uuid, integer) from public, anon, authenticated;
grant execute on function public.document_review_claim_v1(uuid, integer) to service_role;

create or replace function public.admin_document_review_overview_v1(p_status text default 'pending', p_limit integer default 100)
returns jsonb
language plpgsql stable security definer set search_path to 'public' as $$
declare
  v_ctx jsonb; s record; v_env text; v_enf boolean; v_used integer; v_cost numeric; v_pending integer;
  v_zone uuid; v_allow_prev boolean; v_allow_prod boolean;
begin
  if not public.document_review_admin_ok_v1(false) then raise exception 'No autorizado'; end if;
  v_ctx := public.admin_access_context();
  v_env := public.admin_current_runtime_environment();
  v_zone := nullif(v_ctx->>'zone_id', '')::uuid;
  v_allow_prev := coalesce((v_ctx->>'allow_preview')::boolean, false);
  v_allow_prod := coalesce((v_ctx->>'allow_production')::boolean, false);
  select * into s from public.app_settings where id = true;
  v_enf := coalesce(s.doc_review_shadow_enabled, false) and coalesce(s.doc_review_enforce_enabled, false);
  select coalesce(sum(case when status = 'running' then 1 else calls_spent end), 0), coalesce(sum(estimated_cost_usd), 0)
    into v_used, v_cost from public.document_review_jobs
    where created_at >= date_trunc('month', now()) or started_at >= date_trunc('month', now());
  select count(*) into v_pending from public.document_review_jobs j
    join public.account_runtime_bindings b on b.user_id = j.driver_id and b.environment = v_env
    where j.status = 'pending' and j.attempts < coalesce(s.doc_review_max_attempts, 3);
  return jsonb_build_object(
    'shadow_enabled', coalesce(s.doc_review_shadow_enabled, false),
    'enforce_enabled', v_enf,
    'monthly_cap', s.doc_review_monthly_cap,
    'reads_this_month', v_used,
    'cost_this_month_usd', v_cost,
    'pending_reads', v_pending,
    'counts', coalesce((
      select jsonb_object_agg(st, n) from (
        select c.status st, count(*) n from public.document_review_cases c
        join public.account_runtime_bindings b on b.user_id = c.driver_id and b.environment = v_env
        group by c.status) q), '{}'::jsonb),
    'cases', coalesce((
      select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (
        select c.id, c.created_at, c.status, c.kind, c.reasons, c.blocks_online, c.country,
               c.min_confidence, c.linked_count, c.card_type,
               upper(left(replace(c.driver_id::text, '-', ''), 6)) as account_code,
               -- Terminación del número tecleado, solo para distinguir casos (nunca completo).
               nullif(right(regexp_replace(coalesce(d.document_number, ''), '[^0-9A-Za-z]', '', 'g'), 3), '') as number_tail,
               (c.blocks_online and c.status in ('pending', 'rejected') and v_enf) as is_blocking,
               case
                 when c.linked_driver_id is null then null
                 when lb.environment = 'preview' and v_allow_prev then
                   jsonb_build_object('code', upper(left(replace(c.linked_driver_id::text, '-', ''), 6)), 'environment', 'preview')
                 when lb.environment = 'production' and v_allow_prod then
                   jsonb_build_object('code', upper(left(replace(c.linked_driver_id::text, '-', ''), 6)), 'environment', 'production')
                 else jsonb_build_object('code', null, 'environment', coalesce(lb.environment, 'unknown'))
               end as linked
        from public.document_review_cases c
        join public.account_runtime_bindings b on b.user_id = c.driver_id and b.environment = v_env
        left join public.driver_profiles dp on dp.id = c.driver_id
        left join public.driver_documents d on d.id = c.document_id
        left join public.account_runtime_bindings lb on lb.user_id = c.linked_driver_id
        where (p_status is null or p_status = 'all' or c.status = p_status)
          and (v_zone is null or dp.zone_id = v_zone)
        order by c.created_at desc
        limit greatest(1, least(coalesce(p_limit, 100), 300))) x), '[]'::jsonb));
end $$;
revoke all on function public.admin_document_review_overview_v1(text, integer) from public, anon;
grant execute on function public.admin_document_review_overview_v1(text, integer) to authenticated;
