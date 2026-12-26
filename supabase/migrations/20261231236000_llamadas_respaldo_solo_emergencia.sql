-- Stream es siempre el proveedor principal de llamadas. ZEGO entra solo en una emergencia grave
-- (Stream caído para todos), nunca porque una llamada no conectó, se rechazó o hubo mala señal.
-- La Edge zego-call anota aquí los fallos graves del proveedor y aquí se decide. No es un interruptor.

create table if not exists public.stream_call_health (
  id boolean primary key default true check (id),
  fail_count integer not null default 0,
  fail_users uuid[] not null default '{}',
  -- Alguno de esos fallos fue al crear una llamada (no solo al conectarse).
  fail_calls boolean not null default false,
  first_fail_at timestamptz,
  last_fail_at timestamptz,
  last_ok_at timestamptz,
  emergency_since timestamptz,
  last_probe_at timestamptz,
  last_error text
);
alter table public.stream_call_health enable row level security;
revoke all on public.stream_call_health from public, anon, authenticated;
grant select, insert, update on public.stream_call_health to service_role;
insert into public.stream_call_health (id) values (true) on conflict do nothing;

-- Historial de emergencias.
create table if not exists public.stream_call_emergencies (
  id bigint generated always as identity primary key,
  started_at timestamptz not null default now(),
  ended_at timestamptz,
  reason text
);
alter table public.stream_call_emergencies enable row level security;
revoke all on public.stream_call_emergencies from public, anon, authenticated;
grant select, insert, update on public.stream_call_emergencies to service_role;

create or replace function public.stream_call_report_v1(
  p_ok boolean,
  p_user uuid,
  p_error text default null,
  -- true: se creó (o no se pudo crear) una llamada; false: solo la conexión de la persona.
  p_call boolean default true
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $function$
declare
  -- Umbrales. Para abrir la emergencia deben cumplirse a la vez: 5 fallos graves, de al menos
  -- 2 personas, repartidos en 5 minutos o más y sin ninguna respuesta buena entre medias.
  c_min_fails constant integer := 5;
  c_min_users constant integer := 2;
  c_min_window constant interval := interval '5 minutes';
  -- Tras 30 minutos sin fallos la cuenta empieza de nuevo.
  c_reset_after constant interval := interval '30 minutes';
  -- Una emergencia dura como mínimo 5 minutos.
  c_min_emergency constant interval := interval '5 minutes';
  -- Con todo bien no se escribe en cada llamada.
  c_quiet_write constant interval := interval '5 minutes';
  h public.stream_call_health%rowtype;
  v_now timestamptz;
  v_changed boolean := false;
begin
  if p_ok then
    select * into h from public.stream_call_health where id;
    if h.emergency_since is null and h.fail_count = 0
       and h.last_ok_at > clock_timestamp() - c_quiet_write then
      return jsonb_build_object('emergency', false, 'changed', false);
    end if;
  end if;

  select * into h from public.stream_call_health where id for update;
  if not found then
    return jsonb_build_object('emergency', false, 'changed', false);
  end if;
  v_now := clock_timestamp();

  -- Que las personas se conecten no prueba que las llamadas funcionen: si lo que falla es
  -- crearlas, solo una llamada creada borra la cuenta.
  if p_ok and not p_call
     and (h.emergency_since is not null
          or (h.fail_calls and h.last_fail_at > v_now - c_reset_after)) then
    return jsonb_build_object('emergency', h.emergency_since is not null, 'changed', false);
  end if;

  if p_ok then
    h.last_ok_at := v_now;
    if h.emergency_since is null or h.emergency_since <= v_now - c_min_emergency then
      if h.emergency_since is not null then
        update public.stream_call_emergencies set ended_at = v_now where ended_at is null;
        h.emergency_since := null;
        v_changed := true;
      end if;
      h.fail_count := 0;
      h.fail_users := '{}';
      h.fail_calls := false;
      h.first_fail_at := null;
    end if;
  else
    if h.first_fail_at is null or h.last_fail_at < v_now - c_reset_after then
      h.fail_count := 0;
      h.fail_users := '{}';
      h.fail_calls := false;
      h.first_fail_at := v_now;
    end if;
    h.fail_count := h.fail_count + 1;
    h.fail_calls := h.fail_calls or p_call;
    if p_user is not null and not (p_user = any (h.fail_users)) then
      h.fail_users := array_append(h.fail_users, p_user);
    end if;
    h.last_fail_at := v_now;
    h.last_error := left(p_error, 200);
    if h.emergency_since is null
       and h.fail_count >= c_min_fails
       and cardinality(h.fail_users) >= c_min_users
       and h.first_fail_at <= v_now - c_min_window
       and (h.last_ok_at is null or h.last_ok_at < h.first_fail_at) then
      h.emergency_since := v_now;
      h.last_probe_at := null;
      v_changed := true;
      insert into public.stream_call_emergencies (started_at, reason)
      values (v_now, h.last_error);
    end if;
  end if;

  update public.stream_call_health set
    fail_count = h.fail_count,
    fail_users = h.fail_users,
    fail_calls = h.fail_calls,
    first_fail_at = h.first_fail_at,
    last_fail_at = h.last_fail_at,
    last_ok_at = h.last_ok_at,
    emergency_since = h.emergency_since,
    last_probe_at = h.last_probe_at,
    last_error = h.last_error
  where id;

  return jsonb_build_object('emergency', h.emergency_since is not null, 'changed', v_changed);
end;
$function$;

create or replace function public.stream_call_mode_v1()
returns jsonb
language plpgsql
volatile
security definer
set search_path = public
as $function$
declare
  -- A los 5 minutos de emergencia se prueba Stream, como mucho una vez cada 60 segundos.
  c_min_emergency constant interval := interval '5 minutes';
  c_probe_every constant interval := interval '60 seconds';
  v_probe boolean;
  v_emergency boolean;
begin
  -- Un solo update: entre varias peticiones a la vez, solo una se lleva la prueba.
  update public.stream_call_health set last_probe_at = now()
  where id
    and emergency_since <= now() - c_min_emergency
    and (last_probe_at is null or last_probe_at < now() - c_probe_every);
  v_probe := found;
  select emergency_since is not null into v_emergency
  from public.stream_call_health where id;
  return jsonb_build_object('emergency', coalesce(v_emergency, false), 'probe', v_probe);
end;
$function$;

revoke all on function public.stream_call_report_v1(boolean, uuid, text, boolean) from public, anon, authenticated;
grant execute on function public.stream_call_report_v1(boolean, uuid, text, boolean) to service_role;
revoke all on function public.stream_call_mode_v1() from public, anon, authenticated;
grant execute on function public.stream_call_mode_v1() to service_role;
