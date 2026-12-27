-- Una cuenta de pasajero o conductor, un solo teléfono (solo Producción).
--
-- Al entrar en un teléfono se cierran las demás sesiones de esa cuenta. El control
-- de 20261231110000 hace el resto: el otro teléfono recibe «session_closed» y sale
-- al inicio. Además se le avisa al instante por su canal privado `session:<id>`.
--
-- No aplica en Prueba, ni a administradores, ni a cuentas de comercios, ni a asesores
-- de ventas: usan el panel o el portal a la vez que el teléfono.
-- Un fallo aquí nunca impide entrar.
-- Para quitarlo: drop trigger one_device_per_account on auth.sessions;

create table if not exists public.session_replacements (
  session_id uuid primary key,
  replaced_at timestamptz not null default now()
);
alter table public.session_replacements enable row level security;
revoke all on public.session_replacements from public, anon, authenticated;

create or replace function public.one_device_per_account_v1()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_id uuid;
begin
  if public.feature_switch_env_v1(new.user_id) is distinct from 'production'
     or exists (select 1 from public.admin_users a where a.user_id = new.user_id and a.active)
     or exists (select 1 from public.marketplace_merchant_users m where m.user_id = new.user_id and m.active)
     or exists (select 1 from public.sales_advisors v where v.user_id = new.user_id and v.active)
  then
    return null;
  end if;

  for v_id in
    select s.id from auth.sessions s where s.user_id = new.user_id and s.id <> new.id
  loop
    insert into public.session_replacements (session_id) values (v_id) on conflict do nothing;
    delete from auth.sessions s where s.id = v_id;
    perform realtime.send('{}'::jsonb, 'closed', 'session:' || v_id::text, true);
  end loop;

  -- Solo sirve para el texto del aviso mientras dura el permiso (1 h).
  delete from public.session_replacements r where r.replaced_at < now() - interval '1 day';
  return null;
exception when others then
  raise warning 'one_device_per_account_v1: %', sqlerrm;
  return null;
end;
$function$;
revoke all on function public.one_device_per_account_v1() from public, anon, authenticated;

drop trigger if exists one_device_per_account on auth.sessions;
create trigger one_device_per_account
  after insert on auth.sessions
  for each row execute function public.one_device_per_account_v1();

-- Cada teléfono escucha solo el canal de su propia sesión.
drop policy if exists own_session_closed on realtime.messages;
create policy own_session_closed on realtime.messages
  for select to authenticated
  using (realtime.topic() = 'session:' || (auth.jwt() ->> 'session_id'));

-- Igual que antes, y además dice cuándo fue por entrar en otro teléfono.
create or replace function public.reject_closed_session_v1()
returns void
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  v_session text;
  v_closed boolean := false;
  v_replaced boolean := false;
begin
  begin
    v_session := nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'session_id';
    if v_session is not null and v_session <> '' then
      v_closed := not exists (
        select 1 from auth.sessions s where s.id = v_session::uuid
      );
      if v_closed then
        v_replaced := exists (
          select 1 from public.session_replacements r where r.session_id = v_session::uuid
        );
      end if;
    end if;
  exception when others then
    v_closed := false;
  end;

  if v_replaced and v_closed then
    raise sqlstate 'PT401' using
      message = 'session_closed',
      detail = 'Tu cuenta se abrió en otro teléfono.',
      hint = 'other_device';
  elsif v_closed then
    raise sqlstate 'PT401' using
      message = 'session_closed',
      detail = 'Tu sesión se cerró. Vuelve a entrar.';
  end if;
end;
$function$;
