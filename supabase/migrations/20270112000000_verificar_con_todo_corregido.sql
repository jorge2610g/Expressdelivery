-- El orden al corregir no importa: con algo rechazado (carnet, licencia, otro documento o foto del vehículo)
-- el sistema espera, y decide una sola vez cuando el conductor corrigió lo último. Antes, corregir un documento
-- con otro todavía rechazado marcaba la cuenta para una persona y ya no se verificaba sola.
-- No se aprueba con menos comprobaciones: se suma una (nada rechazado, tampoco el vehículo). Un conductor
-- rechazado por completo sigue en manos de una persona. Sin interruptores.

-- ¿Queda algo rechazado o pedido sin responder? Solo documentos que su ciudad pide hoy.
create or replace function public.driver_has_open_rejection_v1(p_driver uuid)
returns boolean
language sql stable security definer set search_path to 'public' as $$
  select exists (
      select 1 from public.driver_documents d
      join public.driver_document_requirements r on r.id = d.requirement_id and r.active
      join public.driver_profiles p on p.id = d.driver_id
      where d.driver_id = p_driver and d.status = 'rejected'
        and (r.country_code is null or upper(r.country_code) = upper(coalesce(p.country_code, '')))
        and (r.zone_id is null or r.zone_id = p.zone_id))
    or exists (
      select 1 from public.driver_vehicle_photo_reviews v
      where v.driver_id = p_driver and v.status in ('rejected', 'requested') and v.resolved_at is null)
$$;
revoke all on function public.driver_has_open_rejection_v1(uuid) from public, anon, authenticated;
grant execute on function public.driver_has_open_rejection_v1(uuid) to service_role;

create or replace function public.driver_renewal_started_v1(p_driver uuid)
returns boolean
language plpgsql security definer set search_path to 'public' as $$
declare v_prof public.driver_profiles%rowtype; d record;
begin
  update public.driver_profiles set renewal_requested_at = now()
   where id = p_driver returning * into v_prof;
  if v_prof.approval_status is distinct from 'pending' or v_prof.manual_review_required
     or public.driver_auto_approval_mode_v1(p_driver) is distinct from 'real' then
    return false;
  end if;
  for d in select x.id from public.driver_documents x where x.driver_id = p_driver loop
    begin
      perform public.document_review_enqueue_v1(d.id, 'submit', null);
    exception when others then
      null; -- sin lectura queda en revisión manual, como antes
    end;
  end loop;
  -- Con algo rechazado sin corregir las lecturas quedan listas, pero se decide cuando esté todo.
  return not public.driver_has_open_rejection_v1(p_driver);
end $$;

create or replace function public.driver_auto_approval_candidates_v1(p_limit integer default 3)
returns uuid[]
language sql stable security definer set search_path to 'public' as $function$
  select (coalesce((select array_agg(r.driver_id order by r.created_at) from public.driver_renewals r
     where r.status = 'open' and public.driver_auto_approval_access_v1(r.driver_id) is null
       and not exists (select 1 from public.driver_auto_approval_decisions q
                       where q.driver_id = r.driver_id and q.updated_at >= r.created_at)), '{}')
   || coalesce(array_agg(x.id), '{}'))[1:greatest(1, least(coalesce(p_limit, 3), 10))] from (
    select dp.id from public.driver_profiles dp
    left join public.account_runtime_bindings b on b.user_id = dp.id
    where dp.approval_status = 'pending'
      and not dp.manual_review_required
      and not public.driver_has_open_rejection_v1(dp.id)
      and (b.environment = 'preview' or dp.renewal_requested_at > now() - interval '30 minutes')
      and public.driver_auto_approval_access_v1(dp.id) is null
      and exists (select 1 from public.driver_documents d where d.driver_id = dp.id)
      and not exists (select 1 from public.driver_auto_approval_decisions q
                      where q.driver_id = dp.id and q.created_at > now() - interval '10 minutes'
                        and q.created_at >= dp.updated_at)
    order by (dp.renewal_requested_at > now() - interval '30 minutes') desc nulls last, dp.updated_at desc
    limit greatest(1, least(coalesce(p_limit, 3), 10))) x
$function$;

-- La evaluación espera (no decide ni avisa) mientras quede algo por corregir.
do $do$
declare
  f text := pg_get_functiondef('public.driver_auto_approval_evaluate_core_v1(uuid, boolean)'::regprocedure);
  a text := $a$  if nullif(trim(coalesce(v_prof.country_code, '')), '') is null then v_reasons := array_append(v_reasons, 'country_missing'); end if;$a$;
begin
  if position('waiting_corrections' in f) > 0 then return; end if;
  if (length(f) - length(replace(f, a, ''))) <> length(a) then
    raise exception 'driver_auto_approval_evaluate_core_v1 cambió: revisar esta migración';
  end if;
  execute replace(f, a, $n$  if v_prof.approval_status = 'pending' and public.driver_has_open_rejection_v1(p_driver) then
    return jsonb_build_object('ok', true, 'status', 'waiting_corrections', 'mode', v_mode);
  end if;
$n$ || a);
end $do$;

-- Al responder la foto del vehículo, si era lo último, la verificación arranca sola (como con los documentos).
create or replace function public.trg_driver_vehicle_photo_answered_v1()
returns trigger
language plpgsql security definer set search_path to 'public' as $$
begin
  if not public.driver_has_open_rejection_v1(new.driver_id) then
    update public.driver_profiles set renewal_requested_at = now()
     where id = new.driver_id and approval_status = 'pending' and not manual_review_required;
  end if;
  return null;
end $$;
revoke all on function public.trg_driver_vehicle_photo_answered_v1() from public, anon, authenticated;
drop trigger if exists zz_driver_vehicle_photo_answered on public.driver_vehicle_photo_reviews;
create trigger zz_driver_vehicle_photo_answered
  after update of resolved_at on public.driver_vehicle_photo_reviews
  for each row when (old.resolved_at is null and new.resolved_at is not null)
  execute function public.trg_driver_vehicle_photo_answered_v1();
