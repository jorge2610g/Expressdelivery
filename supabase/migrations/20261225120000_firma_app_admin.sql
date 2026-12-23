-- Firma de la app Android del panel (com.expressdelivery.admin). Es propia e independiente
-- de la de Express y de la de Express Restaurante. La clave privada va al bucket privado
-- `android-signing`; su contraseña, en Vault.
do $$
begin
  if not exists(select 1 from vault.secrets where name='express_admin_keystore_password') then
    perform vault.create_secret(encode(extensions.gen_random_bytes(24),'hex'),
      'express_admin_keystore_password','Firma de Express Admin');
  end if;
end $$;

create or replace function public.admin_app_signing_config_for_worker()
returns jsonb
language sql stable security definer
set search_path to 'public', 'vault'
as $$
  -- Un almacén PKCS12 usa la misma contraseña para el archivo y la clave.
  select jsonb_build_object(
    'alias','express-admin',
    'keystore_path','express-admin-upload.jks',
    'store_password',s.decrypted_secret,
    'key_password',s.decrypted_secret)
  from vault.decrypted_secrets s
  where s.name='express_admin_keystore_password'
$$;
revoke all on function public.admin_app_signing_config_for_worker() from public, anon, authenticated;
grant execute on function public.admin_app_signing_config_for_worker() to service_role;
