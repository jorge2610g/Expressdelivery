-- Si el administrador ya validó un documento (vigente), la app no vuelve a pedir
-- el número o las fotos que falten. Solo para el conductor dueño del documento.
do $mig$
declare
  v_def text := pg_get_functiondef('public.driver_onboarding_catalog(text,uuid,numeric,numeric)'::regprocedure);
  v_old text := 'jsonb_agg(to_jsonb(r) order by r.sort_order,r.label)';
  v_new text := 'jsonb_agg(to_jsonb(r) || public.driver_verified_requirement_overrides_v1(r.id) order by r.sort_order,r.label)';
begin
  create or replace function public.driver_verified_requirement_overrides_v1(p_requirement uuid)
  returns jsonb
  language sql
  stable security definer
  set search_path to 'public'
  as $function$
    select coalesce((
      select jsonb_strip_nulls(jsonb_build_object(
        'require_number', case when nullif(trim(coalesce(d.document_number,'')),'') is null then false end,
        'require_front',  case when nullif(trim(coalesce(d.front_object_path,'')),'') is null then false end,
        'require_back',   case when nullif(trim(coalesce(d.back_object_path,'')),'') is null then false end,
        'require_selfie', case when nullif(trim(coalesce(d.selfie_object_path,'')),'') is null then false end))
      from public.driver_documents d
      where d.driver_id=auth.uid() and d.requirement_id=p_requirement
        and d.status='verified'
        and (d.expires_at is null or d.expires_at>now())
      limit 1
    ),'{}'::jsonb);
  $function$;
  revoke all on function public.driver_verified_requirement_overrides_v1(uuid) from public, anon, authenticated;
  if position('driver_verified_requirement_overrides_v1' in v_def)=0 then
    if (length(v_def)-length(replace(v_def,v_old,'')))/length(v_old)<>1 then
      raise exception 'driver_onboarding_catalog cambió: revisar a mano';
    end if;
    execute replace(v_def,v_old,v_new);
  end if;
end;
$mig$;
