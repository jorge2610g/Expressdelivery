## Regla permanente del propietario (2026-12-08): ningún interruptor es global

- Todo interruptor de función se resuelve **por alcance**: entorno (`preview` o `production`) + país + zona. Tabla `feature_switch_scopes`, función `feature_switch_enabled_v1(clave, usuario, zona, entorno)`; la regla más específica gana (zona > país > entorno) y **sin regla = apagado**.
- Producción queda apagada por defecto para toda función nueva; Prueba, encendida. Se enciende en producción desde el panel (Funciones de la app), por país o zona, sin generar otra build. Las claves de `app_settings` de esas funciones ya no se leen.
- La app recibe los valores ya resueltos en `app_runtime_config()` (clave `settings`). Un interruptor nuevo debe añadirse a `feature_switch_scoped_keys_v1()` y leerse con `feature_switch_enabled_v1`, nunca de una columna global.
- Se mantuvo encendido en producción solo lo que ya funcionaba con usuarios reales al 2026-12-08 (decisión del propietario).

## Regla permanente del propietario (2026-12-04, reemplaza la del 2026-12-02): interruptor solo en funciones grandes

- **Función grande = interruptor en el panel.** Es grande un servicio o modo nuevo, algo que mueva dinero (pagos, billetera, cupones como programa), que cambie cómo se asignan o se pagan los viajes, o una prueba para el equipo (ejemplos: «Probar mi teléfono», «Varios mototaxis a la vez»). Se puede activar y desactivar desde el panel sin pedirle a una IA, y deja en su historial cómo se originó cada caso.
- **Cambio pequeño = sin interruptor.** Una tarjeta, un botón, un texto, un banner, un marcador, un ajuste de diseño o de comportamiento menor se publica directo. Si no le gusta al propietario, pide el cambio y la IA lo revierte o lo corrige.
- **Nunca crear un interruptor por iniciativa propia.** Solo cuando el propietario lo pide. Si la IA duda de si una función es grande, lo dice y pregunta antes de publicar.
- Los interruptores pequeños que ya existen en el panel no se borran sin orden del propietario.

## Regla de negocio (2026-12-06): WhatsApp verificado para pedir viaje, ponerse en línea y cambiar de número

- Interruptor único, ya existente: `app_settings.whatsapp_verification_enabled` (y el crítico `whatsapp_verification_critical_enabled` para el aviso global). Apagado = no se exige ni se bloquea nada. No se crean interruptores nuevos; los límites de costo son parámetros `whatsapp_verify_max_*` en `app_settings` (por número 3/24 h, por usuario 10/24 h, global 500/24 h, fallos de confirmación 15/hora).
- **Pasajero:** al pedir viaje debe tener verificado su teléfono ACTUAL. El resto de la app no se bloquea. Sin teléfono guardado, el cliente pide primero guardarlo.
- **Conductor:** debe tener verificado su teléfono actual para pasar de fuera de línea a en línea. No corta a quien ya está en línea ni bloquea ocupado -> en línea al terminar un viaje.
- **Servidor:** parte A `20261206140000_whatsapp_verification_server_support` (límites, tabla `whatsapp_verification_events`, `whatsapp_verification_account_v1()`, candado del teléfono `users_a_lock_phone_change`). Parte B `20261206141000_whatsapp_verification_server_enforcement` (disparadores `a1_whatsapp_verification_guard` en `ride_requests` y `zz_whatsapp_verification_online_guard` en `driver_profiles`; código estable `whatsapp_verification_required` / `whatsapp_phone_required` en `hint` y `detail`). Exentos: service role, cron, panel admin, pedidos de restaurantes (`merchant_courier`) y conductores simulados (`sim-%@example.invalid`). Si se alcanza el tope global diario de envíos, no se exige a nadie ese día.
- **La parte B NO está aplicada** (ver abajo): la app Android publicada (1.6.9+186, y el 188 en Prueba interna) no tiene pantalla de verificación; aplicarla antes de un APK nuevo dejaría sin viajes y sin conectarse a usuarios de Android. Se aplica solo con orden del propietario, después de que el APK nuevo (que lo incluya) llegue a los usuarios.
- **Cambio de número:** la Edge `whatsapp-verify` (`send_change` / `confirm_change`) envía el código al número NUEVO y, al confirmarlo, guarda `users.phone` y la verificación juntos. Un cliente autenticado ya no puede cambiar `users.phone` directo si ya hay uno (el primer teléfono sí se puede guardar). El conductor aprobado sigue con solicitud a la administración.
- Sin validar en teléfonos reales.

## Regla permanente del propietario (2026-12-03): unir y publicar sin volver a preguntar

Cuando el propietario pida un cambio, la IA lo termina, abre el PR, espera a que todas las pruebas estén en verde y **lo une y publica sin pedir otro «únelo»**. Después comprueba `version.json` e informa. Límites que siguen vigentes:

- Solo cambios que el propietario pidió en esa conversación, y solo la web (Expressdelivery y Adminexpress; el panel con su despliegue canónico).
- Si las pruebas fallan, se arreglan antes de unir. Nunca se salta una prueba.
- No genera APK sin la frase literal «genera APK». No promueve a Producción ni a Google Play, no marca actualizaciones críticas ni envía avisos sin orden explícita.
- Los cambios de base de datos siguen siendo migraciones nuevas, y cada función nueva lleva su interruptor en el panel.

# CLAUDE.md — Express Principal

## Trabajo en curso — Beneficios Express (2026-11-24)

- Ramas de trabajo en PR: `feat/benefits-express-owner-spec-20261124` en Expressdelivery (#515) y Adminexpress (#216).
- El cambio añade inscripciones y progreso de Retos, recompensas de viajes sin comisión, referidos con pago por viajes, cupones Delivery y reparto 50/50 entre empresa y conductor. Migraciones candidatas `20261124151000`–`20261124154000`.
- Migraciones de beneficios y `admin_customer_list_dashboard` aplicadas a Supabase como registros `20261124234037`–`20261124234041`; ningún programa fue activado. Los cambios web siguen pendientes de CI y publicación.
- No corresponde a un build Android; esperar literalmente «genera APK» antes de generar uno.

> **Actualizado 2026-12-08.** Candidata en curso: **1.6.9+190** (commit `12c1110d83d23bfe9e589ff673c6b5787cc668f6`, PR #799; `build_jobs` `53adb31b-b56b-467b-b216-35747a6e42e8` en `ready`; run 47980763321; solo Prueba interna de Google Play, no confirmado en Play Console). Incluye mapa vectorial en Android, paleta azul oscuro y recorte de cara. Build anterior: 1.6.9+189. Detalle del 189 abajo (2026-12-06).
>
> **2026-12-06.** Build 189: **1.6.9+189** (commit `20b60efa9d4529a3054f04827aff565b939a08e4`, PR #750; `build_jobs` `241afc99-277b-4a92-91e7-9fe2290bb596` en `ready`, firma de producción, subida a Google Play Prueba interna; run 47638078739). Incluye #749 (verificación de WhatsApp en la app). Build anterior: **1.6.9+188** (`ready`, `ca60e600-5e2c-44e6-8ca2-8e4c75d8fffd`). El gate de Supabase registra `production_store_build_number` 186 y `next_production_build_number` 190. La migración B de exigencia en servidor sigue sin aplicar (espera orden del propietario). QA manual del 189 en teléfono real pendiente. Estado operativo completo en [CURRENT_STATE_HANDOFF_20261027.md](docs/CURRENT_STATE_HANDOFF_20261027.md), sección «Estado vigente — 2026-12-06».

## Fuente de estado y reglas

1. Lee [AGENTS.md](AGENTS.md) antes de modificar arquitectura, seguridad, datos o release.
2. Usa [CURRENT_STATE_HANDOFF_20261027.md](docs/CURRENT_STATE_HANDOFF_20261027.md) como estado operativo; confirma GitHub, Supabase y Google Play antes de afirmar que una publicación sigue vigente.
3. Los documentos [BUILD_142_UNIFIED_SOURCE_AND_EMULATORS.md](docs/BUILD_142_UNIFIED_SOURCE_AND_EMULATORS.md) y [BUILD_142_CHANGELOG.md](docs/BUILD_142_CHANGELOG.md) son históricos. No describen el trabajo actual.
4. Conserva Preview y Producción aislados por cuenta. No publiques, promociones, marques una actualización crítica ni envíes avisos sin orden explícita del propietario.

## Android

- Paquete oficial: `com.express.usuario1`; entrypoint: `lib/mobile_main.dart`.
- Producción de Play: no confirmada desde el repositorio; confirmar en Play Console (el último valor documentado fue 1.6.4+156, sin verificar). Sin promoción a Producción autorizada.
- Candidata en curso: **1.6.9+190** (commit `12c1110d83d23bfe9e589ff673c6b5787cc668f6`, PR #799, `build_jobs` `53adb31b-b56b-467b-b216-35747a6e42e8` en `ready`, solo Prueba interna; hashes sin registrar aquí). Anterior: **1.6.9+189** (commit `20b60efa9d4529a3054f04827aff565b939a08e4`, PR #750, `build_jobs` `241afc99-277b-4a92-91e7-9fe2290bb596` en `ready`, firma de producción, subida a Google Play Prueba interna; incluye #749). Versión (`pubspec.yaml`) y build (`.github/build-requests/android-internal.json`) suben juntos. Solo Prueba interna; no publicada como actualización.
- Hashes del 189: APK `9d6c12c182f9ba2cc0dff4127dfdac4bda66c8d707eaad8c367b4c9b71ea14b5`; AAB `c5393e68b9180fb80b25aa4d8ac1c46d963c1b3316eaac87308e9d979bbde79a`; identity manifest `013f482ec3d726da689d3f2c54505202efeddc6be185d2522c081c9f7351d331`.
- Build anterior: 1.6.9+188 (`ready`), 1.6.9+187 (`ready`) y 1.6.9+186 (`ready`, publicado en `app_releases` como actualización obligatoria el 2026-12-03). Los builds 153 a 167 son históricos; no los uses como referencia de estado.
- El mapa vectorial del conductor existe solo en la web; en Android no existe.
- La demo web Express Moto no forma parte de la app Android.
- El GPS no está validado en teléfonos reales. No declares resuelto el GPS hasta probar movimiento real en ambos teléfonos.
- No reutilices UUID de build ni cambies la fuente de una candidata ya compilada. La secuencia oficial verifica SHA, firma, identidad, Google Play Internal y artefactos antes de marcar el build listo.

## Web

- Web oficial de pasajeros y conductores en Prueba: `https://expressviajes.online/`, publicada el 2026-12-06 con el commit `9e9bba85` (Adminexpress en `admin.expressviajes.online`: `e022bb49`). Confirma siempre con `version.json`.
- Publicado el 2026-12-06: guía interactiva de Navegar (#739), Mis servicios autorizados con estados nuevos y «No disponible por ciudad» (#740; Adminexpress #296), documentos del conductor con miniaturas y visor (#741; Adminexpress #297), Editar perfil nuevo (#738), recibo PDF (#737), Repetir viaje y mapa (#735, #736) y mapa vectorial solo web (#732 a #734; interruptor `driver_vector_map_test_enabled` encendido).
- Unidos el 2026-12-06: #628 (conductores simulados que se mueven; `simulated_drivers_move_enabled` está en true en la base) y #533 (SMS Bolivia, apagado; ver Pendientes).
- Modo conductor en la web solo para cuentas de Prueba (`ExpressRuntimeChannel.webDriverModeAllowed`). Las cuentas de Producción en la web son solo pasajero. El servidor todavía no bloquea acciones de conductor para esas cuentas; ver Pendientes.

## Base de datos (Supabase `zgpijrznvaskgcmauwxx`)

- Conductor ocupado: migración `busy_driver_offer_guard` aplicada el 02-11 (`20261102200000_busy_driver_offer_guard.sql` en el repositorio). Impide ofertas y selecciones para un conductor con viaje activo.
- Migraciones aplicadas no se editan. Las nuevas se crean como archivos nuevos.
- Aplicadas el 2026-11-12: `20261112120000_driver_request_passenger_summary`, `20261112130000_phone_country_for_point` y `20261112140000_revoke_publish_verified_play_build_public_execute` (quita la ejecución de `anon` y `authenticated` a `publish_verified_play_build`).
- Aplicada el 2026-11-12: `20261015000500_generic_driver_document_photo_review_v2` (con la corrección del `CASE` dentro de `IF` del PR #430). El panel de Adminexpress ya la puede llamar. QA de RLS, disparadores y canal pendiente.
- Aplicada el 2026-12-06: `work_permission_city_availability` (registrada como versión `20261206040254`; el archivo del repositorio es `20261206120000`: desajuste solo de registro, no se renombra).
- `20261127120000` (SMS Bolivia, PR #533): su contenido ya existe en la base pero no figura registrada con ese nombre; desajuste de registro, no se renombra.
- Piloto de verificación facial Luxand (2026-12-06): interruptor `luxand_face_pilot_enabled` APAGADO, Edge `luxand-face-check`, tabla `face_pilot_results`, solo cuentas de Prueba. Secreto `LUXAND_API_TOKEN` cargado (comprobado 2026-12-08: 10 intentos reales en `face_pilot_results` el 2026-12-06, sin errores de configuración). Apagado en Producción, encendido en Prueba. Sin APK ni validación en teléfonos. Didit sigue apagado y sin saldo; la migración B de WhatsApp sigue sin aplicar. Detalle en el handoff.
- Sin aplicar: `20261206141000_whatsapp_verification_server_enforcement` (ver regla WhatsApp arriba; aplicar solo con orden del propietario y APK nuevo).
- Sin aplicar: `20261023120000_driver_web_registration_approval_email`. Necesita el secreto de Vault `driver_approval_service_role_key`; aplicarla sin él bloquea todas las aprobaciones de conductores.

## Pendientes conocidos

- QA en teléfono real del 1.6.9+190 (mapa vectorial del conductor en Android, verificación de identidad del pasajero, intentos de documentos del conductor) y del 1.6.9+189: verificación de WhatsApp (pedir viaje sin número verificado pide el código y el viaje continúa; el conductor se pone en línea con su WhatsApp verificado; cambio de número desde Editar perfil con código al número nuevo), sonidos de oferta con la app abierta (conductor y pasajero), guía de Navegar solo al tocar Navegar en viaje en curso por primera vez (sin capa sobre el mapa; sin «Ver guía otra vez» en el menú), servicios autorizados, documentos con cámara, Editar perfil, recibo descargar/compartir en Android, Repetir viaje, mapa del conductor no vacío, conductores simulados y que no aparezca SMS. Confirmar también en Play Console Prueba interna.
- Promoción de 1.6.9+190 (o cualquier build anterior) a Producción: no autorizada. Se hará después de la prueba interna y con orden del propietario.
- GPS real sin validar en teléfonos.
- SMS Bolivia (#533): apagado. La edge function `phone-otp` SÍ está desplegada (v20); no se confirmó que existan los secretos `UNIMTX_*`.
- WhatsApp taxi para pasajeros: solo planificado; Fase 1 sin iniciar (el plan está en la conversación, no en el repositorio). Existe `whatsapp-verify` para códigos; faltan webhook, App Secret y verify token, y comprobar en Meta que el número sea real, el token permanente y el negocio verificado.
- `whatsapp-check` está desplegada como stub que responde 410 (v18) y ausente del repositorio; no se borró.
- Advisors de seguridad de Supabase sin cerrar (39 funciones ejecutables por `anon` según la revisión del 2026-11-12, 22 revisadas; la cifra actual no se reverificó).
- Migración `20261023120000_driver_web_registration_approval_email` sin aplicar (necesita el secreto de Vault `driver_approval_service_role_key`).
- El servidor todavía no bloquea acciones de conductor para cuentas de Producción desde la web. Requiere migración aparte con autorización.
- La configuración de prioridad de conductores copia producción en preview. Decidir si es intencional.
- PR #373 (propuesta de rediseño de inicio): abierto, sin decisión del propietario.
- Migración `busy_driver_offer_guard`: versión registrada `20261102190817`, archivo `20261102200000`. Desajuste solo de registro; no se renombra.
- Ofertas pendientes al desconectarse: no comprobado en el código. Las ofertas expiran por tiempo.
- GPS, pruebas de cupones, redes sociales, grupos de suscripción, avisos programados y billetera: cerradas por el propietario el 07-11 (confirmación del propietario, sin verificación técnica adicional).
- `Express_Repartidor`: borrado manual en GitHub por el propietario (confirmar que quedó hecho).
- `claude/cool-faraday-yhh09s`: obsoleta. Su fix ya está en `main`; no borrada.
- Cuenta `review-express-62e0@cabgo.app`: borrado pendiente de confirmación en Supabase.
- Mantén este archivo y el handoff sincronizados con el estado verificado. Separa lo comprobado en CI de lo comprobado en teléfonos.
