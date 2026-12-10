-- Editor del panel para las secciones del inicio de Delivery (marketplace_home_sections).
-- Solo funciones nuevas; no cambia datos ni la lectura que hace la app.

create or replace function public.admin_marketplace_list_home_sections()
returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  return coalesce((
    select jsonb_agg(to_jsonb(s) order by s.sort_order, s.created_at)
    from (
      select h.id,h.zone_id,h.country_code,h.section_key,h.title,h.subtitle,
             h.section_type,h.source_rule,h.sort_order,h.active,
             h.preview_visible,h.production_visible,z.name as zone_name,h.created_at
      from public.marketplace_home_sections h
      left join public.service_zones z on z.id=h.zone_id
    ) s
  ), '[]'::jsonb);
end;
$function$;

create or replace function public.admin_marketplace_upsert_home_section(
  p_id uuid,
  p_zone_id uuid,
  p_section_key text,
  p_title text,
  p_subtitle text,
  p_section_type text,
  p_source_rule text,
  p_sort_order integer,
  p_active boolean,
  p_preview_visible boolean,
  p_production_visible boolean
)
returns uuid
language plpgsql
security definer
set search_path = public
as $function$
declare
  v_id uuid;
  v_country text;
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  if nullif(trim(p_title),'') is null then raise exception 'Falta el título'; end if;

  if p_id is null then
    if nullif(trim(p_section_key),'') is null then raise exception 'Falta la clave'; end if;
    select country_code into v_country from public.service_zones where id=p_zone_id;
    insert into public.marketplace_home_sections(
      zone_id,country_code,section_key,title,subtitle,section_type,source_rule,
      sort_order,active,preview_visible,production_visible,updated_at
    ) values(
      p_zone_id,v_country,trim(p_section_key),trim(p_title),nullif(trim(p_subtitle),''),
      coalesce(p_section_type,'merchants'),coalesce(p_source_rule,'popular'),
      coalesce(p_sort_order,100),coalesce(p_active,true),
      coalesce(p_preview_visible,true),coalesce(p_production_visible,false),now()
    ) returning id into v_id;
  else
    update public.marketplace_home_sections
    set title=trim(p_title),
        subtitle=nullif(trim(p_subtitle),''),
        section_type=coalesce(p_section_type,section_type),
        source_rule=coalesce(p_source_rule,source_rule),
        sort_order=coalesce(p_sort_order,sort_order),
        active=coalesce(p_active,active),
        preview_visible=coalesce(p_preview_visible,preview_visible),
        production_visible=coalesce(p_production_visible,production_visible),
        updated_at=now()
    where id=p_id
    returning id into v_id;
  end if;
  return v_id;
end;
$function$;

create or replace function public.admin_marketplace_delete_home_section(p_id uuid)
returns void
language plpgsql
security definer
set search_path = public
as $function$
begin
  if not public.is_admin() then raise exception 'No autorizado'; end if;
  delete from public.marketplace_home_sections where id=p_id;
end;
$function$;

revoke all on function public.admin_marketplace_list_home_sections() from public, anon;
revoke all on function public.admin_marketplace_upsert_home_section(uuid,uuid,text,text,text,text,text,integer,boolean,boolean,boolean) from public, anon;
revoke all on function public.admin_marketplace_delete_home_section(uuid) from public, anon;
grant execute on function public.admin_marketplace_list_home_sections() to authenticated;
grant execute on function public.admin_marketplace_upsert_home_section(uuid,uuid,text,text,text,text,text,integer,boolean,boolean,boolean) to authenticated;
grant execute on function public.admin_marketplace_delete_home_section(uuid) to authenticated;
