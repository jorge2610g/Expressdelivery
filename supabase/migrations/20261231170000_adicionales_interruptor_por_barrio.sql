-- Interruptor por barrio en «Adicionales»: un barrio apagado no paga ni por horario ni por
-- demanda y conserva su dibujo y su monto. Se guarda al momento, sin «Guardar» ni versión nueva.
-- «admin_zone_extras_save_v1» no cambia: no toca esta columna, así que guardar no enciende nada.

alter table public.driver_zone_extra_places
  add column if not exists active boolean not null default true;

-- Cambia solo el fragmento indicado de cada función y se detiene si no aparece una única vez.
-- La demanda del pago no se filtra: al apagar se cierra su evento, y quien pidió mientras
-- estaba encendido conserva lo que el conductor vio.
do $patch$
declare
  c record; v_def text;
begin
  for c in select * from (values
    ('driver_zone_extra_quote_v1(uuid,uuid,boolean)',
     $a$driver_zone_extra_places p on p.id = a.place_id$a$,
     $b$driver_zone_extra_places p on p.id = a.place_id and p.active$b$),
    ('driver_zone_extra_demand_tick_v1()',
     $a$where x.channel = r.channel and x.zone_id = r.zone_id
         order by x.sort$a$,
     $b$where x.channel = r.channel and x.zone_id = r.zone_id and x.active
         order by x.sort$b$),
    ('driver_zone_extra_slots_json_v1(uuid,text)',
     $a$driver_zone_extra_places p on p.id = a.place_id$a$,
     $b$driver_zone_extra_places p on p.id = a.place_id and p.active$b$),
    ('my_driver_zone_extras_v1(text)',
     $a$join public.driver_zone_extra_areas a on a.slot_id = t.id$a$,
     $b$join public.driver_zone_extra_areas a on a.slot_id = t.id
    join public.driver_zone_extra_places p on p.id = a.place_id and p.active$b$),
    ('my_driver_zone_extras_v1(text)',
     $a$where a.slot_id = v_current and a.place_id = p.id$a$,
     $b$where a.slot_id = v_current and a.place_id = p.id and p.active$b$),
    ('admin_zone_extras_get_v1(uuid,text)',
     $a$'polygon', p.polygon)$a$,
     $b$'polygon', p.polygon,
                  'active', p.active)$b$),
    ('admin_zone_extras_demand_v1(uuid,text)',
     $a$where p.channel = v_channel and p.zone_id = p_zone_id$a$,
     $b$where p.channel = v_channel and p.zone_id = p_zone_id and p.active$b$)
  ) x(fn, old, new) loop
    v_def := pg_get_functiondef(('public.' || c.fn)::regprocedure);
    if (length(v_def) - length(replace(v_def, c.old, ''))) <> length(c.old) then
      raise exception 'No se encontró una sola vez el fragmento esperado en %', c.fn;
    end if;
    execute replace(v_def, c.old, c.new);
  end loop;
end $patch$;

create or replace function public.admin_zone_extras_place_set_v1(p_place_id uuid, p_active boolean)
returns boolean
language plpgsql
security definer
set search_path to 'public'
as $function$
declare
  p public.driver_zone_extra_places%rowtype;
  v_channel text;
begin
  if auth.uid() is null or not public.is_admin()
     or coalesce(public.admin_access_context()->>'role','') <> 'super_admin' then
    raise exception 'Solo el administrador central puede encender o apagar un barrio';
  end if;
  if p_active is null then raise exception 'Falta decir si se enciende o se apaga'; end if;
  select * into p from public.driver_zone_extra_places x where x.id = p_place_id;
  if not found then raise exception 'Ese barrio ya no existe. Vuelve a cargar.'; end if;
  v_channel := public.admin_assert_environment(p.channel);
  if public.admin_scope_zone(p.zone_id) is distinct from p.zone_id then
    raise exception 'No tienes acceso a esa ciudad';
  end if;
  -- El mismo candado que «Guardar» y la revisión de cada minuto.
  perform pg_advisory_xact_lock(hashtextextended('zone_extra:'||p.zone_id::text||':'||v_channel, 0));
  update public.driver_zone_extra_places x set active = p_active where x.id = p_place_id;
  if not found then raise exception 'Ese barrio ya no existe. Vuelve a cargar.'; end if;
  if not p_active then
    update public.driver_zone_extra_demand_events x
       set ended_at = now(), end_reason = 'admin', stopped_by = auth.uid()
     where x.place_id = p_place_id and x.ended_at is null;
  end if;
  perform public.admin_log_action('zone_extras_place_set', 'service_zone', p.zone_id::text,
    jsonb_build_object('channel', v_channel, 'place_id', p_place_id, 'place', p.name,
      'active', p_active, 'previous', p.active));
  return p_active;
end;
$function$;
revoke all on function public.admin_zone_extras_place_set_v1(uuid,boolean) from public, anon;
grant execute on function public.admin_zone_extras_place_set_v1(uuid,boolean) to authenticated;
