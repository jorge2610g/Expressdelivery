# Express para iPhone

Vigente desde el 2026-12-30. Estado: **compilado y firmado para App Store en macOS (2026-12-31); todavía no se probó en un iPhone**.

## Qué hay

- Proyecto Xcode guardado en `ios/` (única fuente; ya no se regenera ni hay `ios_overlay/`). Paquete `com.express.usuario1`, entrypoint `lib/mobile_main.dart`, solo iPhone, vertical, iOS 15 o superior.
- Pasajero y conductor, con las mismas pantallas que Android. Pagos por QR y Mercado Pago iguales (decisión del propietario).
- Inicio con Apple y con Google (vuelve por `com.express.usuario1://login-callback`). Borrar la cuenta desde la app.
- Conductor en línea o en viaje: la ubicación sigue al cambiar de app, con el indicador de iPhone y permiso «mientras se usa». Al pasar a Fuera de línea se detiene.
- Mapa: teselas de siempre, o las vectoriales si están encendidas para la cuenta. El SDK nativo de Mapbox sigue siendo solo de Android (no probado en iPhone).
- Impresora de boletas de un local: solo de red (Wi-Fi o cable).

## Cómo se compila

Workflow **Build Express iOS** (`.github/workflows/build-ios.yml`, macOS).

- En un pull request que toque `ios/`, `pubspec.yaml`, `pubspec.lock` o el workflow: compila sin firmar y sin secretos.
- A mano: compila y, si están los secretos de Apple, firma y deja el IPA como artefacto. Sube a TestFlight solo con `upload_testflight` marcado y por orden del propietario. `build_number` debe ser nuevo en cada subida.

La firma la prepara `tool/ios/preparar_firma.py`: crea en cada build el perfil de App Store «Express CI …» y lo aplica solo al target Runner. No usar firma automática (pide un iPhone registrado) ni forzar `CODE_SIGN_IDENTITY` para todo el proyecto (choca con los paquetes de Swift). El `.p12` debe ir en 3DES/SHA1: macOS no importa el formato que OpenSSL 3 usa por defecto y dice «wrong password».

Sin iPhone: el workflow «Express para el simulador de iPhone» compila la app para el simulador (Mac Intel y Apple), la abre, guarda capturas y deja `Express-simulador.zip` para arrastrarlo al simulador de Xcode. «Estado de TestFlight» dice si Apple ya procesó los builds.

Los complementos se resuelven con Swift Package Manager y CocoaPods. Tras la primera compilación en macOS conviene guardar en el repositorio los cambios que Flutter haga en `ios/` (`Podfile.lock`, `Package.resolved`).

## Pasos del propietario

1. Activar la cuenta de Apple Developer (la app saldrá con el nombre de esa cuenta).
2. Registrar el App ID `com.express.usuario1` con **Push Notifications** y **Sign in with Apple**.
3. Crear la app en App Store Connect y una clave de API (App Manager). Secretos del repositorio en GitHub, con estos nombres:
   - `APP_STORE_CONNECT_KEY_ID`
   - `APP_STORE_CONNECT_ISSUER_ID`
   - `APP_STORE_CONNECT_PRIVATE_KEY` (contenido completo del `.p8`)
   - `APPLE_TEAM_ID`
   - `IOS_DISTRIBUTION_CERT_BASE64` y `IOS_DISTRIBUTION_CERT_PASSWORD` (certificado «Apple Distribution» en `.p12`; vence el 2027-12-31)
4. Firebase: añadir una app iOS con bundle `com.express.usuario1` y subir la clave **APNs** (`.p8`) en Cloud Messaging.
5. Valores de esa app iOS. En GitHub: `IOS_FIREBASE_API_KEY`, `IOS_FIREBASE_APP_ID`, `IOS_FIREBASE_MESSAGING_SENDER_ID`, `IOS_FIREBASE_PROJECT_ID`, `IOS_FIREBASE_STORAGE_BUCKET`. La función `express-push-dispatch` entrega la configuración a la app: usa los secretos `FIREBASE_IOS_API_KEY` y `FIREBASE_IOS_APP_ID` (con los de Firebase ya existentes) o la busca con la cuenta de servicio. Los cambios de funciones y la migración de avisos para iPhone deben estar publicados.
6. Supabase: activar el proveedor **Apple** con `com.express.usuario1` como Client ID y comprobar que `com.express.usuario1://login-callback/` está en las URL permitidas.
7. Mapbox: el secreto `MAPBOX_PUBLIC_TOKEN`, el mismo de Android.
8. Al publicar la versión: fila en `app_releases` con `platform = 'ios'`, `build_number` y la dirección de la App Store (`https://apps.apple.com/…`) en `play_store_url`. Sin esa dirección no sale el aviso de actualización.

## Límites en iPhone

- No hay ventana flotante, burbuja ni tarjeta sobre otras apps.
- No hay notificación fija de seguimiento con botones.
- Las llamadas llegan como aviso; no hay pantalla de llamada del sistema (CallKit).
- Si el conductor cierra la app del todo, deja de compartir ubicación.
- Sin permiso de avisos «urgentes» (time-sensitive): el modo Concentración puede callarlos.
- El código del asesor no se recupera tras instalar (no existe el referrer de Google Play) y los enlaces `expressviajes.online` no abren la app (faltan dominios asociados).

## Compilar en una Mac

Después de `flutter pub get`, ejecutar `bash tool/ios/preparar_zego.sh`: sin eso, `pod install` falla porque ZEGO mezcla CocoaPods y Swift Package Manager. El workflow ya lo hace. No afecta a Android.

## Riesgos para la revisión de Apple

- Planes de conductor por QR frente a la guía 3.1.1 (compras dentro de la app).
- La app pide la ubicación para entrar; Apple puede exigir que se pueda usar sin ella.
- Hay que justificar la ubicación en segundo plano (notas de revisión y video) y dar una cuenta de prueba de conductor.
- Falta: capturas, descripción, URL de privacidad y soporte, clasificación y etiquetas de privacidad.
