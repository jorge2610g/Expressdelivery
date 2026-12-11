-- Retiro de saldo: formulario con cuenta bancaria boliviana o imagen del QR; efectivo apagado.
-- Orden del propietario (2026-12-11). Cambio pequeño de la función ya publicada: sin interruptor nuevo.
--
--  * Cuenta bancaria: banco, tipo (ahorro / corriente), número (solo dígitos, 5 a 20; no hay un formato
--    oficial único entre bancos), titular y documento. Se valida en el servidor.
--  * QR: imagen subida al bucket privado withdrawal-qr (carpeta <uid>/...). El panel la ve con enlace firmado.
--  * Efectivo: sigue en la app pero deshabilitado; el servidor lo rechaza.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('withdrawal-qr', 'withdrawal-qr', false, 5242880, array['image/png','image/jpeg','image/webp'])
on conflict (id) do update
  set public = false, file_size_limit = 5242880,
      allowed_mime_types = array['image/png','image/jpeg','image/webp'];

drop policy if exists withdrawal_qr_insert_self on storage.objects;
create policy withdrawal_qr_insert_self on storage.objects
  for insert to authenticated
  with check (bucket_id = 'withdrawal-qr' and (storage.foldername(name))[1] = (auth.uid())::text);

drop policy if exists withdrawal_qr_read_self_admin on storage.objects;
create policy withdrawal_qr_read_self_admin on storage.objects
  for select to authenticated
  using (bucket_id = 'withdrawal-qr'
         and ((storage.foldername(name))[1] = (auth.uid())::text or public.is_admin()));

drop policy if exists withdrawal_qr_delete_self on storage.objects;
create policy withdrawal_qr_delete_self on storage.objects
  for delete to authenticated
  using (bucket_id = 'withdrawal-qr' and (storage.foldername(name))[1] = (auth.uid())::text);

alter table public.wallet_withdrawal_requests
  add column if not exists destination_details jsonb;

-- Nueva entrada con datos estructurados. Valida, arma el texto de destino y reutiliza la
-- función anterior (mínimo, máximo, límites, comisión y saldo retirable).
create or replace function public.request_driver_withdrawal_v2(p_amount numeric, p_method text, p_details jsonb default '{}'::jsonb)
returns jsonb
language plpgsql
security definer
set search_path to ''
as $$
declare
  v_uid uuid := auth.uid();
  v_method text := lower(trim(coalesce(p_method, '')));
  d jsonb := coalesce(p_details, '{}'::jsonb);
  v_bank text; v_type text; v_num text; v_holder text; v_doc text; v_path text;
  v_dest text; v_clean jsonb; r jsonb;
begin
  if v_uid is null then raise exception 'No autorizado'; end if;
  if v_method = 'cash' then
    raise exception 'El retiro en efectivo no está disponible por ahora';
  end if;
  if v_method not in ('bank','qr') then raise exception 'Elige cómo quieres recibir el dinero'; end if;

  v_holder := left(trim(coalesce(d->>'holder_name', '')), 80);
  if v_method = 'bank' then
    v_bank := left(trim(coalesce(d->>'bank', '')), 60);
    v_type := lower(trim(coalesce(d->>'account_type', '')));
    v_num := regexp_replace(coalesce(d->>'account_number', ''), '[\s-]', '', 'g');
    v_doc := left(upper(trim(coalesce(d->>'document_id', ''))), 20);
    if length(v_bank) < 2 then raise exception 'Elige el banco'; end if;
    if v_type not in ('ahorro','corriente') then raise exception 'Elige el tipo de cuenta'; end if;
    if v_num !~ '^[0-9]{5,20}$' then raise exception 'El número de cuenta debe tener solo dígitos (entre 5 y 20)'; end if;
    if length(v_holder) < 3 then raise exception 'Escribe el nombre del titular de la cuenta'; end if;
    if v_doc !~ '^[0-9A-Z-]{5,20}$' then raise exception 'Escribe el documento (CI) del titular'; end if;
    v_dest := v_bank || ' · ' || case when v_type = 'ahorro' then 'Caja de ahorro' else 'Cuenta corriente' end
              || ' · ' || v_num || ' · Titular: ' || v_holder || ' · CI ' || v_doc;
    v_clean := jsonb_build_object('bank', v_bank, 'account_type', v_type, 'account_number', v_num,
                                  'holder_name', v_holder, 'document_id', v_doc);
  else
    v_path := trim(coalesce(d->>'qr_path', ''));
    if v_path = '' or split_part(v_path, '/', 1) <> v_uid::text or v_path like '%..%' then
      raise exception 'Sube la imagen de tu QR';
    end if;
    if not exists (select 1 from storage.objects o where o.bucket_id = 'withdrawal-qr' and o.name = v_path) then
      raise exception 'No encontramos la imagen del QR. Súbela de nuevo';
    end if;
    v_dest := 'QR (imagen adjunta)' || case when length(v_holder) >= 3 then ' · Titular: ' || v_holder else '' end;
    v_clean := jsonb_build_object('qr_path', v_path, 'holder_name', nullif(v_holder, ''));
  end if;

  r := public.request_wallet_withdrawal_v1(p_amount, v_method, v_dest);
  update public.wallet_withdrawal_requests set destination_details = v_clean where id = (r->>'id')::uuid;
  return r;
end;
$$;
revoke all on function public.request_driver_withdrawal_v2(numeric, text, jsonb) from public, anon;
grant execute on function public.request_driver_withdrawal_v2(numeric, text, jsonb) to authenticated;

-- La entrada anterior ya no se llama desde la app: solo la usa la nueva.
revoke execute on function public.request_wallet_withdrawal_v1(numeric, text, text) from authenticated;

-- El panel recibe también los datos estructurados (para abrir la imagen del QR).
create or replace function public.admin_wallet_withdrawals_v1(p_zone_id uuid, p_status text default 'pending', p_search text default null, p_limit integer default 100)
returns jsonb
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  s jsonb; v_zone uuid; v_channel text; v_country text; v_currency text;
  v_status text := lower(trim(coalesce(p_status,'pending')));
  v_search text := nullif(trim(coalesce(p_search,'')),'');
  r jsonb;
begin
  if v_status not in ('pending','paid','rejected','all') then raise exception 'Estado inválido'; end if;
  s := public.admin_wallet_scope_v1(p_zone_id);
  v_zone := (s->>'zone_id')::uuid; v_channel := s->>'channel';
  v_country := s->>'country_code'; v_currency := s->>'currency_code';
  select jsonb_build_object('currency_code', v_currency, 'rows', coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb)) into r
  from (
    select q.id, q.user_id, u.full_name, u.phone, au.email, q.amount, q.currency,
           q.method, q.destination, q.destination_details, q.status, q.created_at, q.resolved_at, q.resolution_note,
           q.fee_amount, coalesce(q.net_amount, q.amount) as net_amount,
           coalesce(w.balance,0) as balance
    from public.wallet_withdrawal_requests q
    join public.users u on u.id = q.user_id
    left join auth.users au on au.id = u.id
    left join public.driver_profiles dp on dp.id = u.id
    left join public.wallet_country_accounts w on w.user_id = q.user_id and w.country_code = q.country_code and w.channel = q.channel
    where q.channel = v_channel and q.country_code = v_country
      and (dp.zone_id = v_zone or (dp.id is null and u.last_zone_id = v_zone))
      and (v_status = 'all' or q.status = v_status)
      and (v_search is null or u.full_name ilike '%'||v_search||'%' or coalesce(u.phone,'') ilike '%'||v_search||'%' or coalesce(au.email,'') ilike '%'||v_search||'%')
    order by case when q.status='pending' then 0 else 1 end, q.created_at desc
    limit greatest(1, least(coalesce(p_limit,100),300))
  ) x;
  return r;
end; $function$;
