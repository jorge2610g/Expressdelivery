# AGENTS.md — Expressdelivery

Reglas de arquitectura y publicación para cualquier agente de IA o persona. Las reglas permanentes del propietario están en `CLAUDE.md` y mandan sobre este archivo. La guía completa está en `docs/START_HERE.md` y el estado del proyecto en `docs/ESTADO_ACTUAL.md`.

Todo se escribe en español, incluidos los PRs, los commits y los informes.

## Arquitectura vigente

- **Una sola app Android:** `com.express.usuario1`, entrypoint `lib/mobile_main.dart`.
- **Una sola web de pasajeros y conductores:** `https://expressviajes.online/`, entrypoint `lib/web_main.dart`. El modo conductor en la web es solo para cuentas de Prueba.
- **Un solo panel:** `https://admin.expressviajes.online/` (repositorio `jorge2610g/Adminexpress`).
- **Express Aliados** (antes Express Restaurante) es la única app aparte: es para el comercio y vive en el repositorio `jorge2610g/Express_Restaurante`.
- **«Genera APK» de Express Aliados** es una sola orden del propietario: se compila en su repositorio y se sube a la Prueba interna. Al terminar la compilación, quien la genera no espera: GitHub atrasa las revisiones programadas, a veces horas. Cambia `.github/play-restaurante-subir.json` en `main` (ejecución y sha256 del `pedido.json`) y comprueba que diga «está en prueba interna». La revisión programada queda de respaldo. Nunca Producción.
- No hay app de repartidor: los repartidores usan Express con las mismas pantallas del conductor.
- **Prueba y Producción** son contextos de **cuenta** (`account_runtime_bindings.environment`), no binarios ni URLs.
  - Comparten la configuración de ciudades, zonas, tarifas y servicios.
  - Cada registro lleva su entorno, y RLS y las RPC impiden que se mezclen.
  - El panel puede filtrar por entorno sin cambiar permisos.
- **Interruptores:** van por alcance (entorno + país + zona) con `feature_switch_enabled_v1`. Nunca son globales. Solo se crean en funciones grandes y por orden del propietario.

## Ciclo obligatorio

1. Implementar una sola vez en el código compartido.
2. Correr `flutter analyze`, `flutter test` y el CI. Nunca saltar una prueba.
3. Para la base de datos, crear una migración nueva y probarla antes con rollback. Las migraciones aplicadas no se editan ni se borran.
4. Unir en `main`. La web se publica sola. Después, comprobar `version.json`.
5. Android solo cuando el propietario escribe «genera APK». Se sube la versión en `pubspec.yaml` y en `.github/build-requests/android-internal.json` y se usa el workflow oficial `build-android.yml`. Todo APK que se genere, de Express o de Express Aliados, se sube siempre a la Prueba interna de Google Play (propietario, 2026-12-27).
6. Pasar a Producción o Play, marcar una actualización como obligatoria o enviar avisos requiere una orden aparte.
7. Ningún cambio puede cortar Taxi ni Envíos en Producción.
8. Actualizar `docs/CHANGELOG.md` y `docs/ESTADO_ACTUAL.md` en el mismo PR.

## Compilación y seguridad

- `.github/scripts/check_single_app_contract.py` impide reintroducir paquetes o pipelines paralelos.
- Las llamadas ZEGO en Android necesitan `RECORD_AUDIO` y `MODIFY_AUDIO_SETTINGS`. Si el usuario niega el micrófono, no se envía la invitación.
- No guardar secretos ni keystores en Git.
- `docs/ci/` y `docs/pending_migrations/` los usan el CI y algunas pruebas. No moverlos.

## Documentación

- Vigente: `docs/START_HERE.md`, `docs/ESTADO_ACTUAL.md`, `docs/CHANGELOG.md`, `docs/DOCUMENTATION_POLICY.md` y `docs/modulos/`.
- Histórica: `docs/historico/`. No da instrucciones. Allí quedan revocadas las ideas de apps o webs de Preview separadas, Shorebird y «Express_Repartidor».

## «Genera APK» es un solo paso (propietario, 2026-12-27)
Se genera el APK de cada app que toca el cambio, sin que tenga que nombrarlas, y cada una llega sola a su destino:
- Express (pasajeros y conductores) y Express Aliados (restaurantes): Prueba interna de Google Play.
- Express Admin (Adminexpress): se ofrece como actualización dentro de la propia app, con `accion: "apk"` y novedades; no va a Google Play.
- Producción, actualización crítica y avisos siguen exigiendo una orden aparte.
