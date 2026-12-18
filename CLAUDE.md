# CLAUDE.md — Express (Expressdelivery)

Estado operativo, builds, hashes y pendientes: `docs/CURRENT_STATE_HANDOFF_20261027.md` (confirmar siempre en GitHub, Supabase y Play Console). Reglas de arquitectura y release: `AGENTS.md`.

## Reglas permanentes del propietario

1. **Ningún interruptor es global (2026-12-08).** Se resuelven por alcance (entorno + país + zona) con `feature_switch_enabled_v1`; la regla más específica gana y sin regla = apagado. Producción apagada por defecto en toda función nueva; Prueba encendida. Un interruptor nuevo se añade a `feature_switch_scoped_keys_v1()` y la app lo recibe resuelto en `app_runtime_config()`. Nunca leer una columna global de `app_settings`.
2. **Interruptor solo en funciones grandes (2026-12-04).** Grande = servicio o modo nuevo, dinero (pagos, billetera, cupones), cambio de asignación o pago de viajes, o prueba para el equipo. Los cambios pequeños (tarjeta, botón, texto, banner, diseño) se publican directo. Nunca crear un interruptor por iniciativa propia; si hay duda, preguntar. No borrar interruptores existentes sin orden.
3. **Unir y publicar sin volver a preguntar (2026-12-03).** Cuando el propietario pide un cambio: terminarlo, abrir PR, esperar CI verde, unir y publicar, comprobar `version.json` e informar. Solo cambios pedidos en esa conversación y solo web (Expressdelivery y Adminexpress). Nunca saltar una prueba. Sin «genera APK» literal no se genera APK; sin orden explícita no se promueve a Producción/Play, no se marca actualización crítica ni se envían avisos. Los cambios de base de datos son migraciones nuevas.
4. **Preview y Producción aislados por cuenta.** Una sola web y una sola app (`com.express.usuario1`); el entorno lo decide la cuenta, no la URL ni el build.
5. **Hablar siempre en español (2026-12-18).** Toda respuesta, mensaje, informe o pregunta al propietario va en español, nunca en inglés. Vale también para los agentes (`programador`, `explore`) y para textos de PR y commits.

## WhatsApp verificado (2026-12-06, actualizado 2026-12-18)

- Interruptor por alcance `whatsapp_verification_enabled` (en `feature_switch_scoped_keys_v1()`): hoy encendido en Producción y apagado en Prueba. Apagado = no se exige nada. No crear interruptores nuevos.
- Pasajero: teléfono actual verificado para pedir viaje. Conductor: para pasar a en línea. Cambio de número por Edge `whatsapp-verify` (código al número nuevo).
- **Migración B `20261206141000_whatsapp_verification_server_enforcement` APLICADA** el 2026-12-10 (registrada como `20261210004232`; disparador `a1_whatsapp_verification_guard`). No volver a aplicarla.

## Android y web

- Paquete `com.express.usuario1`, entrypoint `lib/mobile_main.dart`. Versión (`pubspec.yaml`) y build (`.github/build-requests/android-internal.json`) suben juntos. No reutilizar UUID de build ni cambiar la fuente de una candidata ya compilada.
- Último build: 1.6.12+201, publicado en `app_releases` como actualización obligatoria el 2026-12-12; `app_release_gate` marca 201 como build de tienda y 202 como siguiente. Confirmar Play en Play Console; sin promoción nueva autorizada. GPS sin validar en teléfonos reales.
- Web de pasajeros y conductores: `https://expressviajes.online/`; panel: `https://admin.expressviajes.online/`. Confirmar con `version.json`. Modo conductor web solo para cuentas de Prueba.

## Base de datos (Supabase `zgpijrznvaskgcmauwxx`)

- Migraciones aplicadas no se editan; las nuevas son archivos nuevos. Algunos archivos tienen versión registrada distinta (desajuste solo de registro, no se renombra).
- Sin aplicar: `20261023120000_driver_web_registration_approval_email` (necesita el secreto de Vault `driver_approval_service_role_key`; sin él bloquea aprobaciones de conductores).

## Pendientes y detalle

El listado de pendientes, QA en teléfono, builds (hashes, `build_jobs`) y migraciones aplicadas por fecha vive en `docs/CURRENT_STATE_HANDOFF_20261027.md`. Mantenerlo sincronizado con lo verificado y separar lo comprobado en CI de lo comprobado en teléfonos.

## Flujo de agentes (2026-12-12)

Opus piensa y coordina; `programador` (Sonnet, `.claude/agents/programador.md`) escribe el código; `explore` (Haiku, `.claude/agents/explore.md`) lee el código antes de cambiar y revisa el diff después. El coordinador abre el PR, espera CI y publica según las reglas de arriba.
