-- Tutoriales: la app recibe el «orden» del panel (sort_order) y la lista conserva
-- su orden (obligatorios primero), para que «Siguiente» siga la misma secuencia que ve el conductor.
create or replace function public.driver_tutorials_v1()
 returns jsonb
 language plpgsql
 stable security definer
 set search_path to ''
as $function$
declare v_uid uuid := auth.uid(); v_zone uuid; v_items jsonb;
begin
  if v_uid is null then return jsonb_build_object('items','[]'::jsonb,'new_count',0); end if;
  select dp.zone_id into v_zone from public.driver_profiles dp where dp.id = v_uid;
  if not found then return jsonb_build_object('items','[]'::jsonb,'new_count',0); end if;
  select coalesce(jsonb_agg(jsonb_build_object(
      'id', t.id, 'title', t.title, 'description', t.description, 'steps', to_jsonb(t.steps),
      'category', t.category, 'video_path', t.video_path, 'thumbnail_path', t.thumbnail_path,
      'duration_seconds', t.duration_seconds, 'created_at', t.created_at,
      'sort_order', t.sort_order,
      'progress_seconds', coalesce(v.progress_seconds, 0), 'completed', coalesce(v.completed, false),
      'is_new', v.user_id is null, 'required', t.required
    ) order by t.required desc, t.sort_order, t.created_at desc), '[]'::jsonb)
  into v_items
  from public.driver_tutorials t
  left join public.driver_tutorial_views v on v.tutorial_id = t.id and v.user_id = v_uid
  where t.published and (cardinality(t.zone_ids) = 0 or v_zone = any(t.zone_ids));
  return jsonb_build_object('items', v_items,
    'new_count', (select count(*) from jsonb_array_elements(v_items) e where (e->>'is_new')::boolean));
end; $function$;
