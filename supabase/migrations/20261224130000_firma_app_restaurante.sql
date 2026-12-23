-- Firma de subida de la app Express Restaurante (com.expressdelivery.restaurante).
-- La clave privada se guarda en el bucket privado `android-signing`; sus contraseñas, en Vault.
-- Es independiente de la firma de Express.
do $$
begin
  if not exists(select 1 from vault.secrets where name='express_merchant_keystore_password') then
    perform vault.create_secret(encode(extensions.gen_random_bytes(24),'hex'),
      'express_merchant_keystore_password','Firma de Express Restaurante');
  end if;
end $$;

create or replace function public.merchant_app_signing_config_for_worker()
returns jsonb
language sql stable security definer
set search_path to 'public', 'vault'
as $$
  -- Un almacén PKCS12 usa la misma contraseña para el archivo y la clave.
  select jsonb_build_object(
    'alias','express-restaurante',
    'keystore_path','express-restaurante-upload.jks',
    'store_password',s.decrypted_secret,
    'key_password',s.decrypted_secret)
  from vault.decrypted_secrets s
  where s.name='express_merchant_keystore_password'
$$;
revoke all on function public.merchant_app_signing_config_for_worker() from public, anon, authenticated;
grant execute on function public.merchant_app_signing_config_for_worker() to service_role;
