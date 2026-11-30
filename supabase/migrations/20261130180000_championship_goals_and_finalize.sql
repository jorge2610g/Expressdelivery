-- Campeonato Express: metas de viajes editables, cierre con ganadores y aviso a
-- los conductores. Los campeonatos existentes conservan el comportamiento actual
-- (metas 50 / 30 / 10).
alter table public.driver_championships
  add column if not exists goal_first integer not null default 50,
  add column if not exists goal_second integer not null default 30,
  add column if not exists goal_third integer not null default 10,
  add column if not exists finalized_at timestamptz,
  add column if not exists winners jsonb;

alter table public.driver_championships
  drop constraint if exists driver_championships_goals_check;
alter table public.driver_championships
  add constraint driver_championships_goals_check
  check (goal_first between 1 and 1000 and goal_second between 1 and 1000 and goal_third between 1 and 1000);

-- Clasificación completa hasta p_end (interna; la usan la vista previa y el cierre).
create or replace function public.championship_standings_v1(p_champ_id uuid, p_end timestamptz)
returns table(pos integer, driver_id uuid, full_name text, rides integer)
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_champ public.driver_championships%rowtype;
begin
  select * into v_champ from public.driver_championships where id = p_champ_id;
  if v_champ.id is null then raise exception 'Campeonato no encontrado'; end if;
  return query
  with eligible as (
    select dp.id, u.full_name
    from public.driver_profiles dp
    join public.users u on u.id = dp.id
    join public.account_runtime_bindings arb on arb.user_id = dp.id and arb.environment = v_champ.channel
    where dp.zone_id = v_champ.zone_id and dp.approval_status = 'approved'
      and u.account_status = 'active'
      and (v_champ.channel <> 'preview' or exists (
        select 1 from public.audit_test_group_members mem
        join public.audit_test_groups grp on grp.id = mem.group_id
        where mem.user_id = dp.id and mem.enabled = true and grp.active = true))
  ), counts as (
    select e.id, e.full_name, count(t.id)::integer as rides
    from eligible e left join public.trips t on t.driver_id = e.id
      and t.status = 'completed' and t.channel = v_champ.channel
      and not exists (select 1 from public.trip_integrity_flags f where f.trip_id = t.id and f.review_status in ('open','confirmed'))
      and t.completed_at >= v_champ.starts_at and t.completed_at < p_end
      and exists (select 1 from public.ride_requests r where r.id = t.ride_request_id
          and r.zone_id = v_champ.zone_id and r.channel = v_champ.channel
          and (v_champ.service_key = '*' or r.category = v_champ.service_key))
    group by e.id, e.full_name
  )
  select (row_number() over (order by c.rides desc, c.full_name asc, c.id))::integer,
         c.id, c.full_name, c.rides
  from counts c;
end $$;
revoke all on function public.championship_standings_v1(uuid, timestamptz) from public, anon, authenticated;

-- Ganadores: el puesto k se entrega al k-ésimo de la clasificación solo si llega
-- a la meta de ese puesto («al menos N viajes válidos»).
create or replace function public.championship_winners_v1(p_champ_id uuid, p_end timestamptz)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_champ public.driver_championships%rowtype; v_out jsonb := '[]'::jsonb; r record; v_goal integer;
begin
  select * into v_champ from public.driver_championships where id = p_champ_id;
  for r in select * from public.championship_standings_v1(p_champ_id, p_end) s where s.pos <= 3 order by s.pos loop
    v_goal := case r.pos when 1 then v_champ.goal_first when 2 then v_champ.goal_second else v_champ.goal_third end;
    if r.rides >= v_goal then
      v_out := v_out || jsonb_build_object(
        'place', r.pos, 'driver_id', r.driver_id,
        'name', coalesce(nullif(trim(r.full_name), ''), 'Conductor'),
        'rides', r.rides,
        'prize', case r.pos when 1 then v_champ.first_prize when 2 then v_champ.second_prize else v_champ.third_prize end);
    end if;
  end loop;
  return v_out;
end $$;
revoke all on function public.championship_winners_v1(uuid, timestamptz) from public, anon, authenticated;

-- Vista previa del cierre (no cambia nada).
create or replace function public.admin_driver_championship_finalize_preview(p_id uuid, p_closed_at timestamptz default null)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare v_champ public.driver_championships%rowtype; v_context jsonb; v_end timestamptz;
begin
  v_context := public.admin_access_context();
  select * into v_champ from public.driver_championships where id = p_id;
  if v_champ.id is null then raise exception 'Campeonato no encontrado'; end if;
  if auth.uid() is null or not public.is_admin()
     or not public.admin_environment_allowed(v_champ.channel)
     or v_context->>'role' <> 'super_admin' then
    raise exception 'Solo el superadministrador autorizado puede finalizar campeonatos';
  end if;
  if v_context->>'zone_id' is not null and (v_context->>'zone_id')::uuid <> v_champ.zone_id then
    raise exception 'Zona administrativa no autorizada';
  end if;
  v_end := least(coalesce(p_closed_at, now()), v_champ.ends_at);
  return jsonb_build_object(
    'championship_id', v_champ.id, 'title', v_champ.title, 'closed_at', v_end,
    'already_finalized', v_champ.finalized_at is not null,
    'goals', jsonb_build_object('first', v_champ.goal_first, 'second', v_champ.goal_second, 'third', v_champ.goal_third),
    'winners', public.championship_winners_v1(p_id, v_end),
    'top', (select coalesce(jsonb_agg(jsonb_build_object('position', s.pos, 'name', coalesce(nullif(trim(s.full_name), ''), 'Conductor'), 'rides', s.rides) order by s.pos), '[]'::jsonb)
              from public.championship_standings_v1(p_id, v_end) s where s.pos <= 10),
    'participants', (select count(*) from public.championship_standings_v1(p_id, v_end) s where s.rides > 0));
end $$;

-- Finalizar: congela la clasificación a la hora de cierre, guarda los ganadores,
-- cierra el campeonato y avisa a los conductores.
create or replace function public.admin_driver_championship_finalize(
  p_id uuid, p_closed_at timestamptz default null, p_notify boolean default true)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare
  v_champ public.driver_championships%rowtype; v_context jsonb; v_end timestamptz;
  v_winners jsonb; v_names text; v_sent integer := 0; w jsonb; r record; v_body text; v_place text;
begin
  v_context := public.admin_access_context();
  select * into v_champ from public.driver_championships where id = p_id for update;
  if v_champ.id is null then raise exception 'Campeonato no encontrado'; end if;
  if auth.uid() is null or not public.is_admin()
     or not public.admin_environment_allowed(v_champ.channel)
     or v_context->>'role' <> 'super_admin' then
    raise exception 'Solo el superadministrador autorizado puede finalizar campeonatos';
  end if;
  if v_context->>'zone_id' is not null and (v_context->>'zone_id')::uuid <> v_champ.zone_id then
    raise exception 'Zona administrativa no autorizada';
  end if;
  if v_champ.finalized_at is not null then raise exception 'Este campeonato ya fue finalizado'; end if;
  v_end := least(coalesce(p_closed_at, now()), v_champ.ends_at);
  if v_end <= v_champ.starts_at then raise exception 'La hora de cierre debe ser posterior al inicio'; end if;

  v_winners := public.championship_winners_v1(p_id, v_end);
  update public.driver_championships
     set state = 'closed', ends_at = v_end, finalized_at = now(), winners = v_winners, updated_at = now()
   where id = p_id;

  if p_notify then
    select string_agg(
             case (x->>'place')::int when 1 then '🥇' when 2 then '🥈' else '🥉' end || ' '
             || (split_part(trim(x->>'name'), ' ', 1) || case when position(' ' in trim(x->>'name')) > 0
                  then ' ' || left(split_part(trim(x->>'name'), ' ', 2), 1) || '.' else '' end)
             || ' (' || (x->>'rides') || ' viajes)', ' · ' order by (x->>'place')::int)
      into v_names from jsonb_array_elements(v_winners) x;
    for w in select * from jsonb_array_elements(v_winners) loop
      v_place := case (w->>'place')::int when 1 then '1.er lugar' when 2 then '2.º lugar' else '3.er lugar' end;
      insert into public.notifications(user_id, title, body, type, metadata)
      values ((w->>'driver_id')::uuid,
        '🏆 ¡Ganaste el ' || v_place || '!',
        'Terminaste el ' || v_champ.title || ' con ' || (w->>'rides') || ' viajes. Tu premio: '
          || coalesce(nullif(w->>'prize', ''), 'lo coordinamos contigo') || '. ¡Felicitaciones!',
        'championship_result',
        jsonb_build_object('championship_id', p_id, 'place', (w->>'place')::int, 'channel', v_champ.channel));
      v_sent := v_sent + 1;
    end loop;
    for r in select s.driver_id from public.championship_standings_v1(p_id, v_end) s
             where s.rides > 0
               and not exists (select 1 from jsonb_array_elements(v_winners) x where (x->>'driver_id')::uuid = s.driver_id) loop
      v_body := 'El ' || v_champ.title || ' finalizó.'
        || case when v_names is null then '' else ' Ganadores: ' || v_names || '.' end
        || ' ¡Gracias por participar!';
      insert into public.notifications(user_id, title, body, type, metadata)
      values (r.driver_id, '🏁 Campeonato finalizado', v_body, 'championship_result',
        jsonb_build_object('championship_id', p_id, 'channel', v_champ.channel));
      v_sent := v_sent + 1;
    end loop;
  end if;

  perform public.admin_log_action('finalize', 'driver_championship', p_id::text,
    jsonb_build_object('channel', v_champ.channel, 'zone_id', v_champ.zone_id, 'closed_at', v_end,
                       'winners', v_winners, 'notified', v_sent));
  return jsonb_build_object('championship_id', p_id, 'closed_at', v_end, 'winners', v_winners, 'notified', v_sent);
end $$;

grant execute on function public.admin_driver_championship_finalize_preview(uuid, timestamptz) to authenticated;
grant execute on function public.admin_driver_championship_finalize(uuid, timestamptz, boolean) to authenticated;

-- Guardar: ahora también guarda las metas y no deja editar un campeonato finalizado.
drop function if exists public.admin_driver_championship_save(uuid, uuid, text, text, text, timestamptz, timestamptz, text, text, text, text, text);
create or replace function public.admin_driver_championship_save(
  p_id uuid, p_zone_id uuid, p_channel text, p_service_key text, p_title text,
  p_starts_at timestamptz, p_ends_at timestamptz, p_state text,
  p_first_prize text, p_second_prize text, p_third_prize text, p_rules text,
  p_goal_first integer default null, p_goal_second integer default null, p_goal_third integer default null)
returns jsonb
language plpgsql
security definer
set search_path to 'public'
as $$
declare v_context jsonb; v_record public.driver_championships%rowtype; v_old public.driver_championships%rowtype;
        g1 integer; g2 integer; g3 integer;
begin
  v_context := public.admin_access_context();
  if auth.uid() is null or not public.is_admin()
     or not public.admin_environment_allowed(p_channel)
     or v_context->>'role' <> 'super_admin' then
    raise exception 'Solo el superadministrador autorizado puede configurar campeonatos';
  end if;
  if v_context->>'zone_id' is not null and (v_context->>'zone_id')::uuid <> p_zone_id then
    raise exception 'Zona administrativa no autorizada';
  end if;
  if not exists (select 1 from public.service_zones z where z.id = p_zone_id and z.active)
    then raise exception 'Zona inexistente o inactiva'; end if;
  if p_service_key is null or p_service_key not in ('*','economy','motorcycle','comfort','xl')
     or (p_service_key <> '*' and not exists (
       select 1 from public.zone_service_catalog zs where zs.zone_id = p_zone_id and zs.service_key = p_service_key
     )) then raise exception 'Servicio no disponible'; end if;
  if p_channel not in ('preview','production') or p_state not in ('draft','active','closed')
     or trim(coalesce(p_title,'')) = '' or length(trim(p_title)) > 100
     or p_starts_at is null or p_ends_at is null
     or p_ends_at <= p_starts_at or p_ends_at > p_starts_at + interval '366 days'
     or length(coalesce(p_first_prize,'')) > 180 or length(coalesce(p_second_prize,'')) > 180
     or length(coalesce(p_third_prize,'')) > 180 or length(coalesce(p_rules,'')) > 1000 then
    raise exception 'Configuración del campeonato inválida';
  end if;
  if p_id is not null then
    select * into v_old from public.driver_championships where id = p_id;
    if v_old.id is null or v_old.channel <> p_channel or v_old.zone_id <> p_zone_id then
      raise exception 'No se puede modificar un campeonato ajeno';
    end if;
    if v_old.finalized_at is not null then
      raise exception 'Este campeonato ya fue finalizado y no se puede editar';
    end if;
  end if;
  g1 := coalesce(p_goal_first, v_old.goal_first, 50);
  g2 := coalesce(p_goal_second, v_old.goal_second, 30);
  g3 := coalesce(p_goal_third, v_old.goal_third, 10);
  if g1 < 1 or g2 < 1 or g3 < 1 or g1 > 1000 or g2 > 1000 or g3 > 1000 then
    raise exception 'Las metas deben estar entre 1 y 1000 viajes';
  end if;
  if p_state = 'active' and exists (
    select 1 from public.driver_championships c
    where c.channel = p_channel and c.zone_id = p_zone_id and c.state = 'active'
      and c.id is distinct from p_id
      and (c.service_key = '*' or p_service_key = '*' or c.service_key = p_service_key)
      and tstzrange(c.starts_at, c.ends_at, '[)') && tstzrange(p_starts_at, p_ends_at, '[)')
  ) then raise exception 'Ya existe un campeonato activo que se superpone en esta zona y servicio'; end if;

  insert into public.driver_championships(
    id, channel, zone_id, service_key, title, starts_at, ends_at, state,
    first_prize, second_prize, third_prize, rules, goal_first, goal_second, goal_third
  ) values (
    coalesce(p_id, gen_random_uuid()), p_channel, p_zone_id, p_service_key, trim(p_title),
    p_starts_at, p_ends_at, p_state, coalesce(p_first_prize,''), coalesce(p_second_prize,''),
    coalesce(p_third_prize,''), coalesce(p_rules,'Solo cuentan viajes completados y válidos.'), g1, g2, g3
  )
  on conflict (id) do update set
    service_key = excluded.service_key, title = excluded.title,
    starts_at = excluded.starts_at, ends_at = excluded.ends_at, state = excluded.state,
    first_prize = excluded.first_prize, second_prize = excluded.second_prize,
    third_prize = excluded.third_prize, rules = excluded.rules,
    goal_first = excluded.goal_first, goal_second = excluded.goal_second, goal_third = excluded.goal_third,
    updated_at = now()
  returning * into v_record;
  perform public.admin_log_action('upsert', 'driver_championship', v_record.id::text,
    jsonb_build_object('channel', p_channel, 'zone_id', p_zone_id, 'service', p_service_key,
      'state', p_state, 'title', p_title, 'goals', jsonb_build_array(g1, g2, g3)));
  return to_jsonb(v_record);
end $$;
grant execute on function public.admin_driver_championship_save(uuid, uuid, text, text, text, timestamptz, timestamptz, text, text, text, text, text, integer, integer, integer) to authenticated;

-- Conductor: usa las metas guardadas y, tras el cierre, sigue mostrando el
-- campeonato como «Finalizado» con los ganadores durante 7 días.
create or replace function public.driver_championships_for_driver(p_channel text default 'production')
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public'
as $$
declare
 v_uid uuid := auth.uid(); v_runtime jsonb; v_zone uuid;
 v_champ public.driver_championships%rowtype; v_myrank integer; v_mytrips integer; v_top_ten jsonb;
 v_final boolean := false; v_rules text; v_title text; v_results text := ''; w jsonb; v_myplace integer;
begin
 if v_uid is null or not public.is_account_active() then raise exception 'No autorizado'; end if;
 v_runtime := public.resolve_current_runtime_environment();
 if coalesce((v_runtime->>'allowed')::boolean, false) = false
    or (v_runtime->>'environment') is distinct from p_channel
    or p_channel not in ('preview','production') then
   raise exception 'Entorno de datos no autorizado';
 end if;
 select dp.zone_id into v_zone
 from public.driver_profiles dp join public.service_zones z on z.id = dp.zone_id
 where dp.id = v_uid and dp.approval_status = 'approved' and z.active;
 if v_zone is null then
   return jsonb_build_object('available', false, 'message', 'El conductor debe estar aprobado y tener una zona activa');
 end if;
 select * into v_champ from public.driver_championships c
 where c.zone_id = v_zone and c.channel = p_channel and c.state = 'active'
   and c.starts_at <= now() and c.ends_at > now()
 order by c.created_at desc limit 1;
 if v_champ.id is null then
   select * into v_champ from public.driver_championships c
   where c.zone_id = v_zone and c.channel = p_channel and c.state = 'closed'
     and c.finalized_at is not null and c.finalized_at > now() - interval '7 days'
   order by c.finalized_at desc limit 1;
   v_final := v_champ.id is not null;
 end if;
 if v_champ.id is null then
   return jsonb_build_object('available', false, 'message', 'Aún no hay un campeonato activo en tu zona');
 end if;

 select
  coalesce(jsonb_agg(jsonb_build_object(
    'position', o.pos,
    'name', case when o.driver_id = v_uid then 'Tú'
      else coalesce(nullif(split_part(trim(o.full_name), ' ', 1), ''), 'Conductor') ||
        case when position(' ' in trim(o.full_name)) > 0
          then ' ' || left(split_part(trim(o.full_name), ' ', 2), 1) || '.' else '' end end,
    'rides', o.rides, 'is_me', o.driver_id = v_uid
  ) order by o.pos) filter (where o.pos <= 10), '[]'::jsonb),
  max(o.pos) filter (where o.driver_id = v_uid),
  max(o.rides) filter (where o.driver_id = v_uid)
 into v_top_ten, v_myrank, v_mytrips
 from public.championship_standings_v1(v_champ.id, v_champ.ends_at) o;

 v_title := v_champ.title; v_rules := v_champ.rules;
 if v_final then
   for w in select * from jsonb_array_elements(coalesce(v_champ.winners, '[]'::jsonb)) loop
     v_results := v_results || E'\n' || case (w->>'place')::int when 1 then '🥇' when 2 then '🥈' else '🥉' end || ' '
       || (split_part(trim(w->>'name'), ' ', 1) || case when position(' ' in trim(w->>'name')) > 0
            then ' ' || left(split_part(trim(w->>'name'), ' ', 2), 1) || '.' else '' end)
       || ' · ' || (w->>'rides') || ' viajes';
     if (w->>'driver_id')::uuid = v_uid then v_myplace := (w->>'place')::int; end if;
   end loop;
   v_title := '🏁 FINALIZADO · ' || v_champ.title;
   v_rules := case when v_myplace is not null then '🏆 ¡Ganaste el ' || v_myplace || '.º lugar! ' else '' end
     || 'El campeonato finalizó.' || case when v_results = '' then ' No hubo ganadores que alcanzaran las metas.' else E'\nGanadores:' || v_results end
     || E'\n\n' || coalesce(v_champ.rules, '');
 end if;

 return jsonb_build_object(
   'available', true, 'id', v_champ.id, 'title', v_title, 'finalized', v_final,
   'winners', coalesce(v_champ.winners, '[]'::jsonb), 'my_place', v_myplace,
   'service_key', v_champ.service_key,
   'zone_name', (select name from public.service_zones where id = v_zone),
   'currency', (select currency_code from public.service_zones where id = v_zone),
   'starts_at', v_champ.starts_at, 'ends_at', v_champ.ends_at,
   'first_prize', v_champ.first_prize, 'second_prize', v_champ.second_prize, 'third_prize', v_champ.third_prize,
   'rules', v_rules, 'top_ten', v_top_ten, 'my_position', v_myrank, 'my_rides', coalesce(v_mytrips, 0),
   'goals', jsonb_build_object('first', v_champ.goal_first, 'second', v_champ.goal_second, 'third', v_champ.goal_third),
   'rules_accepted', v_final or exists (select 1 from public.championship_rule_acceptances a where a.championship_id = v_champ.id and a.driver_id = v_uid),
   'my_notices', (select count(*) from public.notifications n where n.user_id = v_uid and n.type = 'ride_request' and n.metadata->>'zone_id' = v_champ.zone_id::text and n.created_at >= v_champ.starts_at and n.created_at < v_champ.ends_at),
   'my_viewed', (select count(distinct v.ride_request_id) from public.ride_request_views v join public.ride_requests rr on rr.id = v.ride_request_id where v.driver_id = v_uid and rr.zone_id = v_champ.zone_id and v.viewed_at >= v_champ.starts_at and v.viewed_at < v_champ.ends_at)
 );
end $$;

revoke execute on function public.admin_driver_championship_finalize_preview(uuid, timestamptz) from public, anon;
revoke execute on function public.admin_driver_championship_finalize(uuid, timestamptz, boolean) from public, anon;
revoke execute on function public.admin_driver_championship_save(uuid, uuid, text, text, text, timestamptz, timestamptz, text, text, text, text, text, integer, integer, integer) from public, anon;
