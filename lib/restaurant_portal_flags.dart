/// Desactivado por el propietario (2026-12-20 y 2026-12-23): las cuentas de los comercios
/// las crea el administrador en el panel. El servidor también rechaza las solicitudes
/// (migración 20261224100000): para reactivar hace falta otra migración además de este valor.
const bool kMerchantSelfSignupEnabled = false;

/// Encendido por el propietario (2026-12-23): solo sirve para entrar. Una cuenta de Google
/// sin comercio vinculado se rechaza con [kMerchantNoAccessText].
const bool kMerchantGoogleLoginEnabled = true;

const kMerchantNoAccessText =
    'Este correo no está registrado como restaurante. Entra con otra cuenta o pide a Express que registre tu local.';

/// Pregunta al servidor qué comercios tiene la cuenta. Si no tiene ninguno, [reject] cierra
/// la sesión. Un error de red no cierra nada: se relanza para poder reintentar.
Future<List<Map<String, dynamic>>> merchantAccessOrReject({
  required Future<List<Map<String, dynamic>>> Function() load,
  required Future<void> Function() reject,
}) async {
  final access = await load();
  if (access.isEmpty && !kMerchantSelfSignupEnabled) await reject();
  return access;
}
