-- Cuando la verificación automática pide otra vez los documentos, quedan «Rechazado» con su motivo: antes solo salía
-- el aviso y la app no dejaba cambiarlos (seguían «En revisión» o «Verificado»). Una licencia que su país o
-- ciudad no pide (o de otro país) tampoco frena: el conductor no la ve en la app. Solo donde está activa la revisión de la foto (Prueba).
create or replace function public.driver_document_retry_open_v1(p_driver uuid, p_reasons text[]) returns integer
language plpgsql security definer set search_path to 'public' as $$
declare d record; v_pref text; r text; v_text text; v_n integer := 0;
begin
  if not public.driver_photo_quality_enabled_v1(p_driver)
     or not exists (select 1 from public.driver_profiles where id = p_driver and approval_status = 'pending') then return 0; end if;
  for d in
    select x.id, public.driver_auto_approval_code_kind_v1(q.code) as kind
      from public.driver_documents x join public.driver_document_requirements q on q.id = x.requirement_id and q.active
      join public.driver_profiles p on p.id = x.driver_id
     where x.driver_id = p_driver and (q.country_code is null or upper(q.country_code) = upper(p.country_code))
       and (q.zone_id is null or q.zone_id = p.zone_id) and x.status in ('pending', 'verified')
       and public.driver_auto_approval_code_kind_v1(q.code) in ('identity', 'license')
     for update of x
  loop
    v_pref := d.kind || '\_%';
    select x into r from unnest(p_reasons) x where x like v_pref or x in ('names_differ', 'names_unreadable')
     order by x like 'names%', x limit 1;
    if r is null then continue; end if;
    v_text := case
      when r ~ '_(not_document|wrong_type)$' then 'La foto no muestra este documento. Toma una del original.'
      when r ~ '_number_mismatch$' then 'El número que escribiste no coincide con el del documento.'
      when r ~ '_expired$' then 'El documento está vencido.'
      when r = 'names_differ' then 'El nombre no coincide con el de tu otro documento.'
      else 'No se lee bien. Toma la foto con buena luz, completa y sin reflejos.' end;
    update public.driver_documents x set updated_at = now(), reviewed_at = now(), review_parts = x.review_parts ||
        (select jsonb_object_agg(k, e || jsonb_build_object('status', 'rejected', 'reason', v_text,
            'version', coalesce((e->>'version')::integer, 0) + 1, 'reviewed_at', now()))
           from jsonb_each(x.review_parts) p(k, e) where k in ('front', 'back') and nullif(e->>'path', '') is not null)
      where x.id = d.id and coalesce(x.review_parts->'front'->>'path', '') <> '';
    if found then v_n := v_n + 1; end if;
  end loop;
  return v_n;
end $$;
revoke all on function public.driver_document_retry_open_v1(uuid, text[]) from public, anon, authenticated;
grant execute on function public.driver_document_retry_open_v1(uuid, text[]) to service_role;

do $do$
declare
  f text := pg_get_functiondef('public.driver_auto_approval_evaluate_v1(uuid, boolean)'::regprocedure);
  a text := $a$  return v_out;
end$a$;
  g text := pg_get_functiondef('public.driver_auto_approval_evaluate_core_v1(uuid, boolean)'::regprocedure);
  b text := $b$public.driver_auto_approval_code_kind_v1(r.code) = 'license'$b$;
begin
  if position('driver_document_retry_open_v1' in f) = 0 then
    if length(f) - length(replace(f, a, '')) <> length(a) then raise exception 'driver_auto_approval_evaluate_v1 cambió'; end if;
    execute replace(f, a, $n$  if v_out->>'mode' = 'real' and v_out->>'decision' = 'document_retry' then
    perform public.driver_document_retry_open_v1(p_driver, array(select jsonb_array_elements_text(v_out->'reasons')));
  end if;
$n$ || a);
  end if;
  if position('driver_photo_quality_enabled_v1(p_driver) or (r.active' in g) = 0 then
    if length(g) - length(replace(g, b, '')) <> length(b) then raise exception 'driver_auto_approval_evaluate_core_v1 cambió'; end if;
    execute replace(g, b, b || $n$
      and (not public.driver_photo_quality_enabled_v1(p_driver) or (r.active
        and (r.country_code is null or upper(r.country_code) = upper(coalesce(v_prof.country_code, '')))
        and (r.zone_id is null or r.zone_id = v_prof.zone_id)))$n$);
  end if;
end $do$;
