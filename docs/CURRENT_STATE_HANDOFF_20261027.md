# Current operational handoff — Express (updated 2026-12-18)

This is the current operational snapshot for the next engineer or AI. Owner-approved architecture and security rules in `AGENTS.md` remain in force. **Only the section «Estado vigente — 2026-12-18» describes the current state;** every older section is historical.

## Estado vigente — 2026-12-18

Verificado el 2026-12-18 con consultas a GitHub, Supabase (`zgpijrznvaskgcmauwxx`) y los `version.json` públicos. Google Play no se vio en Play Console. Nada de esta sección es QA en teléfono.

### Web y Android

- **Web pasajero/conductor** `expressviajes.online`: commit `0e36373` (PR #944), 1.6.12+201, publicada el 2026-12-18 00:45 UTC. Igual a `main`.
- **Panel** `admin.expressviajes.online`: commit `4b817a9` (Adminexpress #339), publicado el 2026-12-16. **`main` de Adminexpress va por `dad45c3`: #340 (interruptor del mapa en vivo del repartidor) y #342 (servicios de zona por entorno) están unidos pero sin publicar**, porque el despliegue solo corre con `[deploy-admin-central]` en el mensaje del commit o con el workflow manual. El servidor de #944 (migración `zone_service_catalog_per_environment`) sí está aplicado.
- **Android:** último build 1.6.12+201 (`build_jobs` `91440ec5…`, `ready`, 2026-12-12; orden «genera APK» en PR #908). Builds 190–200 también `ready` (197 tiene además un intento `failed`). `app_releases`: 201 publicado como **actualización obligatoria** el 2026-12-12 (antes 198 el 12-10 y 194 el 12-08). `app_release_gate`: `production_store_build_number` = 201, `next_production_build_number` = 202. Confirmar en Play Console que la 201 está en Producción.

### Base de datos

- Última migración registrada: `20261218003953 zone_service_catalog_per_environment`. Del 12-09 al 12-18 se aplicaron 55 migraciones (WhatsApp, billetera mixta y con precio fijo, cupones de regalo en tanda, viajes programados con precio fijo, retiros del conductor, tutoriales obligatorios, banners de pantalla completa, cambio de correo del conductor, liquidación de referidos, métodos de cobro del conductor, lluvia METAR de Trinidad, pagos y Mercado Pago por restaurante, mapa en vivo del repartidor, servicios de zona por entorno).
- **Migración B de WhatsApp APLICADA:** `20261206141000_whatsapp_verification_server_enforcement` figura como `20261210004232` (desajuste solo de registro) y el disparador `a1_whatsapp_verification_guard` existe. Se aplicó después de publicar la 198 como obligatoria.
- **Sin aplicar:** `20261023120000_driver_web_registration_approval_email` (necesita el secreto de Vault `driver_approval_service_role_key`; sin él bloquea aprobaciones de conductores).
- **Interruptores por alcance:** 36 claves en `feature_switch_scoped_keys_v1()`. `whatsapp_verification_enabled` ya es por alcance: Producción encendido, Prueba apagado; `whatsapp_verification_critical_enabled` apagado en ambos.
- **Advisors de seguridad (2026-12-18):** sin nivel ERROR; avisos WARN de funciones `SECURITY DEFINER` ejecutables por `anon`/`authenticated`, `search_path` mutable y protección de contraseñas filtradas apagada; un INFO de RLS sin política. Sin cerrar.

### Unido del 2026-12-09 al 2026-12-18 (Expressdelivery #893–#944, Adminexpress #317–#342)

- Pagos y billetera: retiro de saldo del conductor con cuenta boliviana y QR (#893, #895; panel #327, #328), pago mixto billetera + efectivo, revisar saldo, billetera y viajes programados con precio fijo (panel #321, #324–#326), cupones de regalo en tanda con PDF (panel #322, #323), métodos de cobro del conductor respetados en todo (#920), liquidación de referidos conectada a los pagos (#917).
- Conductor: tutoriales en video obligatorios por zona (#899, #903, #905, #913, #922; panel #329, #330, #332), cambio de número por WhatsApp y verificación solo por alcance (#906, #907), cambio de correo (#915; panel #336), finalizar viaje nunca bloqueado por guardas de en línea (#911), viajes sospechosos avisados solo al confirmar (#912; panel #335), registro base que respeta el interruptor de zona (#916).
- Pasajero y general: banner de pantalla completa al entrar a cada servicio (#901, #902, #904; panel #331, #333), audio que no corta música/Bluetooth (#896), Llamar sin quedarse colgado con mala señal (#919), lluvia en Trinidad con METAR SLTR (#923; aviso del aeropuerto apagado en #933, arreglo en #934), Mis solicitudes en una columna (#942), servicios de zona independientes por entorno (#944; panel #342).
- Restaurantes y repartidor: portal de restaurantes rediseñado (#924–#926), pagos por local con cuentas bancarias y comprobantes (#927), Mercado Pago por restaurante (#931), editor completo de producto (#930), comisión de Express al local (#932; panel #338, #339), despacho de Prueba que hereda el entorno (#929), solicitudes y mapa en vivo del repartidor (#935–#938, #940; panel #340), Llamar en pedidos de restaurante sin llamada por internet (#939), validación del panel de restaurantes (#941).
- Panel: buscador por nombre, correo y teléfono en cualquier formato (#337), editor de secciones del inicio de Delivery (#320), interruptores de Didit y de llamadas (#317–#319).
- Otros: agentes `programador` (Sonnet) y `explore` (Haiku) (#910; panel #334), `app-ads.txt` de AdMob solo en la web de Express.

### Pendientes

1. Publicar el panel con #340 y #342 (necesita orden; ver arriba).
2. PRs abiertos de Expressdelivery: #909 (reserva solo por el servidor, código de WhatsApp y registro de conductor, 12-12), #880 (piloto nativo de WhatsApp directo, 12-11), #879 (bot de Prueba: Pedir mototaxi en WhatsApp, 12-11).
3. Migración `20261023120000` sin aplicar (falta el secreto de Vault).
4. Edge Functions temporales todavía activas: `didit-id-test`, `tmp-tutorial-upload` y `whatsapp-check` (stub; no está en el repositorio). Borrar solo con orden.
5. Advisors de seguridad de Supabase sin cerrar (detalle arriba).
6. QA en teléfono real de la 201: WhatsApp verificado (pedir viaje, ponerse en línea, cambio de número), tutoriales obligatorios, banner de pantalla completa, retiro de saldo, Llamar con tres opciones, llamadas Zego con dos teléfonos, piloto Luxand. GPS real sigue sin validar.
7. Sin decidir o sin comprobar: el servidor aún no bloquea acciones de conductor a cuentas de Producción desde la web; la prioridad de conductores en Prueba copia la de Producción; ofertas pendientes al desconectarse.
8. Ideas sin hacer: etiqueta «Envío en curso · Iquique», pantalla de llamada propia en Android, estilos Claro/Marca de llamada.

## Histórico — Beneficios Express (2026-11-24; PR #515 y Adminexpress #216 unidos)

- Código enviado a PR #515 (Expressdelivery) y PR #216 (Adminexpress), ramas `feat/benefits-express-owner-spec-20261124`.
- Migraciones `benefits_delivery_coupon_funding`, `benefit_driver_commission_free_credits`, `benefit_referral_trip_rewards`, `benefit_driver_challenge_enrollment` y `admin_customer_list_dashboard` aplicadas a Supabase (registros `20261124234037`–`20261124234041`).
- Ningún programa de beneficios fue activado. CI está en curso; despliegue y QA visual/E2E con cuenta Preview siguen pendientes.
- No crear build Android hasta que el propietario diga literalmente «genera APK».

## 2026-11-24 · Retos del conductor y vista de clientes del panel

- La app Express separa **Retos** de **Referidos** en el menú del conductor. Retos abre las pestañas **Disponibles / Mis Retos / Historial**, con meta, recompensa, periodo, fechas, progreso y botón de inscripción conectado al RPC existente `driver_join_benefit_challenge`.
- Retos usa `my_benefits_overview` y la inscripción existente `driver_join_benefit_challenge`, con compatibilidad y exclusividad verificadas por el servidor.
- Adminexpress consume la lista/resumen de clientes aislada por canal y zona mediante la migración aplicada `admin_customer_list_dashboard`.
- **Estado de esta revisión:** PR #515 y #216; checks corriendo; publicación web pendiente. Sin QA visual en navegador ni build APK. Se conserva una sola app oficial; no crear otro paquete.

## WhatsApp verificado en el servidor — 2026-12-06 (histórico; la parte B se aplicó el 2026-12-10)

Orden del propietario. Verificado con consultas a Supabase el 2026-12-06; sin validar en teléfonos reales.

- **Regla:** pasajero verifica su teléfono actual al pedir viaje; conductor lo verifica para pasar a en línea; cambio de número solo tras verificar el NUEVO por WhatsApp. Todo respeta `app_settings.whatsapp_verification_enabled` (hoy encendido en la base); apagado = nada se exige.
- **Aplicado en Supabase:** parte A `20261206140000_whatsapp_verification_server_support` (parámetros `whatsapp_verify_max_*`, tabla `whatsapp_verification_events`, `whatsapp_requirement_v1` interna, `whatsapp_verification_account_v1()`, disparadores `users_a_lock_phone_change` y `users_a_clear_client_whatsapp_verified`) y Edge `whatsapp-verify` con `send_change` / `confirm_change` y límites.
- **NO aplicada:** parte B `20261206141000_whatsapp_verification_server_enforcement` (`a1_whatsapp_verification_guard` en `ride_requests`, `zz_whatsapp_verification_online_guard` en `driver_profiles`). Motivo: la app publicada como actualización obligatoria es la 1.6.9+186 (12-03), anterior a la pantalla de verificación (#709, 12-05); el 188 tampoco tiene el flujo al pedir viaje / ponerse en línea ni el cambio de número. Impacto medido en Producción al 2026-12-06: 60 conductores (11 en línea, todos con teléfono; 0 verificados; 49 fuera de línea, 45 con teléfono) y 543 cuentas, 29 sin teléfono, 0 verificadas. Aplicar B solo con orden del propietario y un APK que incluya el flujo (no generado; esperar «genera APK»).
- **Web:** `expressviajes.online` ya muestra la verificación al pedir viaje / ponerse en línea / cambiar de número y la pantalla completa del aviso global (el servidor aún no obliga por la parte B).
- Pruebas en base con ROLLBACK: pasajero sin verificar, sin teléfono, verificado, pedido de restaurante y simulado; conductor sin verificar fuera de línea -> en línea (bloqueado), verificado (permitido), ocupado -> en línea (permitido); cambio directo de `users.phone` (bloqueado) y primer teléfono (permitido).
- Pendiente: el conductor aprobado conserva la solicitud de cambio de número a la administración (la verificación del número nuevo ocurre al volver a conectarse).

## Piloto de verificación facial Luxand (2026-12-06)

- Función grande pedida por el propietario. Interruptor `app_settings.luxand_face_pilot_enabled` (panel: «Piloto de verificación facial (Luxand)»), **apagado por defecto**. Solo cuentas de Prueba (`account_runtime_bindings.environment = 'preview'`).
- Migración `20261206150000_luxand_face_pilot`: tabla `face_pilot_results` (RLS, solo service role), `face_pilot_access_v1`, `face_pilot_reserve_v1` (solo service role; tope mensual, diario y separación entre intentos), RPC de panel `admin_face_pilot_results_v1`, parámetros `luxand_pilot_*` en `app_settings` (tope mensual 90 llamadas; vida mínima 0,5; similitud provisional 0,85 aprueba / 0,6 revisión).
- Edge `luxand-face-check` (verify_jwt=true). **El secreto `LUXAND_API_TOKEN` está cargado** (corregido 2026-12-08; antes figuraba como pendiente). Comprobado en `face_pilot_results`: 10 intentos reales el 2026-12-06 (4 pass, 3 revisión manual, 3 sin decisión), todos sin error de configuración. Sin el secreto la función respondería 503 `not_configured`. El interruptor está encendido en Prueba y apagado en Producción.
- Cada prueba gasta 2 llamadas (`/photo/liveness/v2` y `/photo/similarity`). No se guardan fotos. La «decisión sugerida» no la lee ningún otro proceso; no reemplaza a Didit (apagado y sin saldo) ni a la revisión manual.
- Las respuestas de Luxand no tienen ejemplos en su documentación pública: la lectura es defensiva y se guarda la respuesta cruda para ajustar.
- Sin APK: la tarjeta «Probar verificación facial» está en «Permisos y servicios» y llegará a Android con el próximo APK. En la web ya existe. No validado en teléfonos. La migración B de WhatsApp sigue sin aplicar.

## Estado anterior (histórico) — 2026-12-08

- **Candidata en curso: 1.6.9+190.** Commit `12c1110d83d23bfe9e589ff673c6b5787cc668f6` (PR #799), run 47980763321 en éxito, `build_jobs` `53adb31b-b56b-467b-b216-35747a6e42e8` en `ready`. Solo Prueba interna de Google Play (no confirmado en Play Console). Incluye mapa vectorial del conductor en Android, paleta azul oscuro y recorte de cara. Sin promoción a Producción, sin actualización crítica, sin avisos.
- **Interruptores por alcance (regla del propietario, 2026-12-08):** ningún interruptor es global; se resuelven por entorno + país + zona con `feature_switch_scopes` y `feature_switch_enabled_v1`. Producción apagada por defecto; Prueba encendida; se mantiene encendido solo lo que ya funcionaba con usuarios reales. Migraciones `20261208150000`–`20261208190000` aplicadas.
- **Limitaciones (Expressdelivery #801, Adminexpress #313; migraciones `20261208200000` y `20261208210000` aplicadas):** conductor con hasta 3 reintentos de fotos y 3 de carnet/documentos y luego revisión manual (visible en el panel); pasajero con carnet + foto de perfil, 3 fallos bloquean hasta el día siguiente, y cada día solo una selfie con prueba de vida contra la foto fija (la selfie no se guarda).
- **Edge Functions subidas el 2026-12-08:** `passenger-identity-run` v4 (borra la selfie diaria tras comparar) y `driver-wallet-gateway` v22 (viaje adicional usa `feature_switch_enabled_v1`). Sin prueba con datos reales.
- **Pendiente:** QA en teléfono real del 190; encender por zona desde «Funciones de la app» cuando el propietario lo ordene; migración B de WhatsApp (`20261206141000`) sigue sin aplicar.

## Estado anterior (histórico) — 2026-12-06

Verificado el 2026-12-06 con consultas a GitHub y Supabase. Lo de Google Play no se confirmó desde el repositorio.

- **Candidata en curso: 1.6.9+189.** Commit `20b60efa9d4529a3054f04827aff565b939a08e4` (PR #750; incluye #749 verificación de WhatsApp en la app: pedir viaje, ponerse en línea, cambio de número y límites). `build_jobs` `241afc99-277b-4a92-91e7-9fe2290bb596` en `ready`, firma de producción, subida a Google Play Prueba interna (run 47638078739). APK sha256 `9d6c12c182f9ba2cc0dff4127dfdac4bda66c8d707eaad8c367b4c9b71ea14b5`; AAB sha256 `c5393e68b9180fb80b25aa4d8ac1c46d963c1b3316eaac87308e9d979bbde79a`; identity manifest sha256 `013f482ec3d726da689d3f2c54505202efeddc6be185d2522c081c9f7351d331`. El paso «Verify official signed AAB-only candidate» queda omitido por diseño: solo corre con artifact_type `aab` y este build es `single-app-candidate-apk+aab`. QA manual en dispositivo pendiente: verificación de WhatsApp (pedir viaje sin número verificado pide el código y el viaje continúa; el conductor se pone en línea con su WhatsApp verificado; cambio de número desde Editar perfil con código al número nuevo), sonidos con la app abierta y guía de Navegar del 188. La migración B `20261206141000_whatsapp_verification_server_enforcement` sigue SIN aplicar (espera orden del propietario cuando los usuarios tengan la app nueva). Solo Prueba interna; no publicado como actualización. Promoción a Producción no autorizada.
- **Builds anteriores: 1.6.9+188** (`ready`, `ca60e600-5e2c-44e6-8ca2-8e4c75d8fffd`), **1.6.9+187** (`ready`, `60eb3733-be7a-42e4-8747-35257af7e9b9`) y **1.6.9+186** (`ready`, publicado en `app_releases` como actualización obligatoria el 2026-12-03). Gate: `production_store_build_number` = 186, `next_production_build_number` = 190.
- **Google Play Producción:** no confirmada desde el repositorio; confirmar en Play Console. Los valores 1.6.4+156 y 1.6.8+160 de secciones anteriores son históricos.
- **Unidos el 2026-12-06:** #628 (conductores simulados que se mueven, commit `a93bedd8`; `simulated_drivers_move_enabled` = true en la base) y #533 (SMS Bolivia, commit `468835e3`; apagado; la edge function `phone-otp` SÍ está desplegada (v20) y no se confirmó que existan los secretos `UNIMTX_*`; la migración `20261127120000` no figura registrada con ese nombre aunque su contenido ya existe: desajuste de registro, no se renombra).
- **Web publicada el 2026-12-06:** `expressviajes.online` en `9e9bba85` y `admin.expressviajes.online` en `e022bb49`. Incluye guía interactiva de Navegar (#739), Mis servicios autorizados con estados nuevos y «No disponible por ciudad» (#740; Adminexpress #296), documentos del conductor con miniaturas y visor (#741; Adminexpress #297), Editar perfil nuevo (#738), recibo PDF (#737), Repetir viaje y mapa (#735, #736) y mapa vectorial solo web (#732 a #734; interruptor `driver_vector_map_test_enabled` encendido; en Android no existe el mapa vectorial).
- **Base:** migración `work_permission_city_availability` aplicada como versión `20261206040254` (archivo del repositorio `20261206120000`: desajuste solo de registro).
- **Pendientes:**
  - QA en teléfono real del 189: guía de Navegar, servicios autorizados, documentos con cámara, Editar perfil, recibo descargar/compartir en Android, Repetir viaje, mapa del conductor no vacío, simulados y que no aparezca SMS.
  - GPS real sin validar.
  - WhatsApp taxi para pasajeros: solo planificado, Fase 1 sin iniciar (existe `whatsapp-verify` para códigos; faltan webhook, App Secret, verify token y comprobar en Meta número real, token permanente y negocio verificado; el plan está en la conversación, no en el repositorio).
  - Advisors de seguridad de Supabase sin cerrar.
  - Migración `20261023120000_driver_web_registration_approval_email` sin aplicar.
  - El servidor aún no bloquea acciones de conductor para cuentas de Producción desde la web.
  - `whatsapp-check` desplegada como stub que responde 410 (v18) y ausente del repositorio; no se borró.
- **Reglas vigentes del propietario:** interruptor solo en funciones grandes; unir y publicar sin volver a preguntar; no generar APK sin la frase literal «genera APK».

## Estado anterior (histórico) — 2026-11-12

Verificado en GitHub, Supabase y el propio sitio. Lo de Google Play no se confirmó desde aquí.

- **Web Prueba `https://expressviajes.online/`:** sirve el commit `31d7a184` (último de `main`), con `version.json` 1.6.9 build 166. Las pruebas del propietario no están hechas en este commit.
- **Merges de hoy en `main`:** #421 pago preferido (`0afa64ea`), #422 pin del destino (`3d30778e`), #423 texto de llamada (`abb9f5dc`), #424 pasajero en solicitudes (`f20f32c8`), #425 quitar ejecución pública de `publish_verified_play_build` (`605e94aa`), #426 quitar aviso de zonas de cobro (`7a85d0f4`), #427 país por ubicación en teléfonos (`31d7a184`) y #428 solicitud 1.6.9+167 (`7c3f586f`).
- **Build 166** (`28ca45b8`): `ready`, firma de producción, APK y AAB con SHA. QA del propietario pendiente.
- **Build 167** (`7c3f586f`): `ready`, firma de producción, APK y AAB con SHA. Gate `next_production_build_number` = 168.
- **Base:** migraciones `20261112120000`, `20261112130000` y `20261112140000` aplicadas.
- **Aplicada hoy:** `20261015000500` (revisión de documentos por partes, con corrección en PR #430). Pendiente de QA de RLS, disparadores y canal.
- **No aplicada:** `20261023120000` (falta el secreto de Vault `driver_approval_service_role_key`; sin él bloquea las aprobaciones).
- **Migraciones del repositorio sin nombre idéntico en el registro:** 19. De ellas, 15 tienen sus funciones presentes en la base. Faltan verificar 5: `20261012053100`, `20261012062700`, `20261012120500`, `20261012153500` y `20261022211500`.
- **Pendiente del propietario:** confirmar el borrado de `review-express-62e0@cabgo.app` en Supabase, QA de builds 166 y 167 en Prueba interna, y decidir sobre la rama `claude/cool-faraday-yhh09s`.

## Estado anterior (histórico) — 2026-11-02

| Tema | Estado |
|---|---|
| Google Play Producción | 1.6.4 (156). Sin promoción nueva autorizada. |
| Google Play Prueba interna | 1.6.8 (160), QA aprobado por el propietario el 02-11. |
| Candidata en curso | **1.6.9+164** (`pubspec.yaml` y `.github/build-requests/android-internal.json`). Solo Prueba interna. Build subido y marcado listo el 07-11 (ver «Verificación 1.6.9+164»). QA manual del propietario en Google Play Internal: pendiente. |
| Web oficial `expressviajes.online` | Commit `ef41a085` o posterior. Cobro con QR en la tarjeta del pasajero (sin popup), tarjeta que se entera del cobro en segundos, modo conductor en la web solo para cuentas de Prueba. Pruebas web cerradas por el propietario el 02-11. |
| Base de datos (Supabase) | Migración `20261102200000_busy_driver_offer_guard` aplicada el 02-11: un conductor con viaje activo no recibe otro viaje. |

## Verificación 1.6.9+164 — 2026-11-07

Comprobado en infraestructura (CI, workflows, Supabase y endpoints públicos). **No es prueba en teléfonos.**

- `main` commit `f533ee56` (PR #397, squash).
- Workflow `Build Express Android` run `42410571723`: éxito. APK y AAB construidos, identidad verificada, subida a Google Play Internal y «Mark build ready» en éxito.
- `build_jobs` 164: `ready`, `signing_mode` production, `source_tree_sha` `a861d210…`, changelog correcto. APK SHA-256 `6c1dcee0…`, AAB SHA-256 `b4e8978c…`, identity manifest `2b6cd98b…`. Coinciden con los digests de los assets de la Release `single-app-android-qa-v1.6.9-build164-shaf533ee564724-jobc7677667`.
- Ejecución programada posterior sobre el mismo commit (run `42420704448`): «No queued build», sin nueva compilación ni subida.
- Web `expressviajes.online/version.json`: build 164, commit `f533ee56`. Workflows `Express Single App - Web First QA` y `Deploy Flutter Web to GitHub Pages`: éxito.
- Admin `admin.expressviajes.online/version.json`: commit `211181be`, igual al HEAD de `Adminexpress/main`.

No verificado por CI:
- QA manual del propietario en Google Play Internal para la 164.
- Texto de las notas de versión visible en Play Console. Se tomó de `build_jobs`, no se vio en la consola.
- APK «Admin Express» 1.0.4 instalado en un teléfono: no corresponde a ninguna Release de los cinco repositorios revisados. Origen pendiente de confirmar.

Pendientes reales:
- Promoción a Producción: no autorizada.
- El servidor todavía no bloquea acciones de conductor para cuentas de Producción desde la web. Requiere migración aparte con autorización.
- Configuración de prioridad: preview copia producción. Decidir si es intencional.
- Verificar el nombre y versión de la migración `busy_driver_offer_guard` en el registro de Supabase.
- Verificar si las ofertas de un conductor se cancelan al desconectarse.
- GPS validado en dos teléfonos reales: pendiente.

## Historical snapshot — 2026-10-30 (historical)

This is the current operational snapshot for the next engineer or AI. It replaces older progress messages and release counters as a status source. Owner-approved architecture and security rules in `AGENTS.md` remain in force. Older design proposals and “deploy still running” chat updates are historical; verify live state before acting.

## Verified delivery — 2026-10-30

- Web 1.6.4+156 is deployed on the official domain; the live version marker reports build 156 and the web QA and Pages deployment succeeded.
- Official Android 1.6.4+156 (`com.express.usuario1`) was signed and uploaded successfully to **Google Play Internal**. The workflow completed successfully; `build_jobs` is `ready`, with APK, AAB, SHA-256 checks, and identity manifest recorded for exact source `f730034048b4fd28e7871f0b29f666e75592a63f`.
- APK/AAB device QA remains pending for the owner to test from Play Internal. This is not an emulator or real-device QA claim.
- Play Production remains build **152**. No Production promotion, critical update, or campaign activation occurred.
- The Express Flutter test suite passed (469 tests). The Android release workflow independently verified the official package identity and accepted the AAB on the Internal track.
- Benefits settlement migration is live in Production, and Preview remains separate. Express trip/delivery commission is zero; promotional discounts and awards credit the driver's non-withdrawable wallet. No campaigns were activated automatically.
- [Signed APK+AAB artifacts for build 156](https://github.com/jorge2610g/Expressdelivery/releases/tag/single-app-android-qa-v1.6.4-build156-shaf730034048b4-job2539d879).

## Owner verification and candidate 154 — 2026-10-30

- The owner confirmed a real Web test: driver movement updates both driver and passenger maps. Web live tracking is verified by the owner; this does not certify the Android candidate.
- The owner approved top-down Auto, Moto and Motocar markers for both passenger and driver, with a directional arrow while in progress. Candidate 154 is being prepared from the shared main source with the corrected direct Realtime payload callback.
- Preserve build-153 GPS fixes that were missing from main: driver-only Android foreground location notification, and local driver marker updates before awaiting network writes.
- Passenger nearby markers use each returned vehicle type; idle browsing can show mixed nearby types. Once a route is confirmed or a request is open, existing service filtering and account/zone authorization continue to apply.
- Motocar artwork is included, but commercial enablement remains pending: live driver_vehicles currently accepts only car/motorcycle/xl. Do not relabel existing motorcycles or activate a Motocar tariff without the tariff configuration. The owner confirmed cargo/parcels only, never passenger transport.
- The preparation notes above are superseded for build/upload status by the verified delivery section. Phone QA remains pending.

## Historical Android release snapshot and Play synchronization (2026-10-29)

Last verified on 2026-10-29 around 13:46 UTC:
- Google Play Production reported Express `com.express.usuario1`, version `1.6.4`, build `152`, status `completed`, available to all.
- Build `1.6.4+153` was built from source SHA `4a6f04f78c09bf6c8fa53abded37693cfef05337`, based on the exact build 152 source SHA `89f253c42e79942c1d1c6785c7a7297046f75cbe`.
- The signed APK and AAB were verified and uploaded to Google Play **Internal**. Supabase `build_jobs` marks the candidate `ready`; SHA-256 values and download URLs are recorded there. GitHub Actions run [40882798933](https://github.com/jorge2610g/Expressdelivery/actions/runs/40882798933) completed successfully.
- The release flow recorded **manual device QA pending**. No emulator or real-phone test is claimed. Do not promote build 153 to Production until the owner tests it and explicitly authorizes promotion.
- Supabase `app_release_gate` still records Production build 152; its next reserved build number is 154 after the Internal upload. No Production release was made.
- `android-build-worker` is deployed as version 51. It retains the current Google Play sync behavior and narrowly authorizes the owner-dispatched `build153-gps-repair` workflow for this 1.6.4+153 Internal candidate.
- The read-only sync and dashboard behavior below remain as described. PRs #331–#333 established and fixed the Play read/sync flow.
- The Admin release-management update was deployed through Admin PRs #135 and #136. The workflow and controls are documented in the Admin repository at `docs/GOOGLE_PLAY_PRODUCTION_AUTO_SYNC.md`.

Current behavior:
- The GitHub workflow reads the Google Play Production track every 15 minutes and sends an owner-authenticated observation to the worker. It reads through a temporary Play edit and deletes it without validating or committing.
- Admin refreshes its release status about every 3 minutes while open.
- Syncing a published build updates the verified Production baseline and next build counter. It does **not** activate an in-app notice, make an update critical, send a push, or upload/promote an app.
- Admin Distribution only accepts the exact verified signed build. Saving “Versión actual” publishes that build to the app's update-check RPC. The separate “Avisar actualización a usuarios” action is a user-facing notification flow; don't treat Play sync as having sent it.
- Saving “Actualización crítica” for build 152 sets the update as mandatory. Android clients with a build number below 152 are blocked when they receive the update record; build 152 is not blocked by itself. The app checks on launch and every 15 minutes. Do not enable this setting unless the owner explicitly asks.
- The next reserved Production build number is 154 after the Internal 153 upload. Re-read live Admin/Play state before preparing it; do not rely on this number after another release.

## Security alert repaired — Android Play sync table

- Migration `20261029201736_enable_android_play_sync_rls_20261029.sql` enables RLS on `public.android_play_production_sync`.
- The table remains server-only: `anon` and `authenticated` have no direct grants and no RLS policies are intentionally defined. The worker uses `service_role`; its `BYPASSRLS` capability and the existing `postgres`-owned `SECURITY DEFINER` RPCs preserve the intended server/admin flows.
- Post-migration SQL confirmed `anon`/`authenticated` still have no `SELECT`, `INSERT`, or `UPDATE` privilege, while `service_role` and `postgres` retain the required access. No `FORCE ROW LEVEL SECURITY` was set.

## Passenger location notification issue

See `docs/PASSENGER_LOCATION_NOTIFICATION_DIAGNOSTIC_20261027.md` for the video review and code references.

Status audited on 2026-10-29 15:14 UTC:
- Android build 153 configures the ongoing background-location notification for the driver location stream only; passenger map-follow does not request that notification.
- The driver updates its own marker locally before the network write. However, the passenger callback reads `message['payload']`; the reviewed Supabase Dart `onBroadcast` implementations pass the payload map directly. Normal broadcasts are therefore discarded before updating the passenger marker.
- The callback bug in web commit `76eba26ffbbda767fa441d4c412ebcc56ff65fe6` was corrected in `00c05d2fff20a6130a29ab7d1c65f192980e1e4b`. Pages run [40899895071](https://github.com/jorge2610g/Expressdelivery/actions/runs/40899895071) passed analysis, regression tests, builds and deployment. The owner confirmed Web live marker movement on 2026-10-30; Android QA is separate.
- The realtime migration source and exact build-153 worker allowlist are now included in `main`, matching the already-applied Supabase migration and deployed worker behavior.
- The driver-only notification change remains in build 153. Phone QA is still required for notification visibility, live marker movement, and reconnect behavior.

Historical diagnosis from the original video and source:
- The visible app screen is Passenger home (“¿A dónde vas?”).
- Android's “Express · ubicación activa” ongoing notification is triggered by the passenger map's GPS-follow stream, because Android `positionStream()` currently always adds a foreground-service notification.
- The notification text is generic and does not prove that the driver is online. The backend transition guard sets driver status offline when changing away from Driver, unless an active trip or delivery prevents the transition. Verify `driver_profiles.online_status` for a specific account if needed.
- A safe proposed fix is to use a foreground-only GPS stream without the ongoing driver-style notification for idle passenger map-follow, while retaining the foreground service for driver-online/background tracking and active services that need it.
- The diagnosis above records the original cause; the 153 change and its manual QA status supersede the former “no code fix” conclusion.

## Address selection and descriptions

The address/pin flow was reported as failing to show reverse-geocoded descriptions and to reject a trip request after map-pin selection. Code changes were prepared for web and Android; the owner later reported “Nada sigue igual” before requesting build 152 with the change. There is no post-install confirmation in the available history. Treat this issue as **unverified**, not resolved; reproduce on the current web and build 152 before claiming success or changing the flow again.

## Safe handoff rules

- Do not infer current production state from this snapshot alone; confirm the live Play track and Admin state before another release.
- Build 153 is uploaded to Internal for manual testing. Its passenger-map Realtime callback has a confirmed defect; do not promote it to Production. The corrected source needs a new candidate after the current phone QA and release identity are reconciled.
- Do not activate the critical update flag or send update notices on the owner's behalf without an explicit request.
- Keep Preview and Production data isolated by authenticated account as specified in `AGENTS.md`.
- Update this handoff after verified production releases or when one of the unresolved issues changes state. Preserve prior decisions as history; do not leave contradictory old status text presented as current.

## Remaining work (histórico, 2026-10-30)

- Real-phone test of build 154 remains pending: verify driver/passenger live markers, course changes, stationary-heading retention, reconnect behavior and driver-only location notification. Build 153 is superseded for this testing.
- The corrected callback is included in Android 154 and uploaded to Internal. The owner previously verified Web live movement; new marker and Android phone QA remains pending.
- The address-by-pin issue remains unverified. Reproduce it on current web and build 153 before claiming it is fixed.
- Adminexpress PR #137 remains open as a draft. Module-specific operator permissions and delete behavior need review and verification.
- Treat older PR backlog and any other unverified reports as open until reviewed; this release did not close them.

## Pendientes trasladados desde CLAUDE.md (histórico, 2026-12-09)

Estos puntos estaban solo en `CLAUDE.md` y se conservan aquí al acortarlo:

- La configuración de prioridad de conductores copia producción en preview. Decidir si es intencional.
- Ofertas pendientes al desconectarse: no comprobado en el código. Las ofertas expiran por tiempo.
- `Express_Repartidor`: borrado manual en GitHub por el propietario (confirmar que quedó hecho).
- Migración `20261015000500_generic_driver_document_photo_review_v2` aplicada el 2026-11-12 (con la corrección del `CASE` dentro de `IF` del PR #430). QA de RLS, disparadores y canal pendiente.
- GPS, pruebas de cupones, redes sociales, grupos de suscripción, avisos programados y billetera: cerradas por el propietario el 2026-11-07 (confirmación del propietario, sin verificación técnica adicional).
- Beneficios Express (2026-11-24): migraciones `20261124151000`–`20261124154000` aplicadas como registros `20261124234037`–`20261124234041`; ningún programa fue activado.

## Llamadas por internet (ZEGOCLOUD) — estado al 2026-12-09 (histórico)

**Alcance:** solo web (`https://expressviajes.online/`) y cuentas de Prueba; Android sigue con las pantallas propias de Zego. Interruptor por alcance `zego_calls_enabled`. Sin APK ni promoción.

**Publicado (web, build 194, commit `c8fdafdb`, PR #833) y servidor (`zego-call` v31):**
- Pantalla propia sobre la de Zego (`web/express_voice_call.js`): fases llamando / entrante / activa.
- Colgar propaga al otro lado (`onUserLeave` llama a `endCall()`); ambos lados envían eventos `accepted`/`declined`/`ended`/`cancelled` a `private_voice_calls` (acción `event` por `callLogID` o `callID`; no sobrescribe si ya hay `ended_at`).
- Reintento: el cooldown del servidor solo cuenta llamadas `initiated` de los últimos 10 s.
- Nombre real: el SDK no entrega el nombre de quien llama al receptor, así que el navegador lo pide al servidor (acción `peer_name`, solo nombre de pila o «Pasajero»/«Conductor»). Si el emisor no tiene nombre se envía el rol.
- Botón Altavoz con `setSinkId`: solo aparece donde el navegador lista una salida de audio (no en navegadores de teléfono).
- Cortes de red 1100002/1100003 se registran como `zego_web_network_issue` en `app_error_logs`.

**Pendiente de verificar en teléfonos reales (Prueba):** que colgar corte al otro lado, que se pueda volver a llamar enseguida y que el receptor vea el nombre real y no «Contacto de Express». Cuentas de prueba: conductor `f1c8b3cf-880e-4675-aca8-58ee3ae2fd9f`, pasajero `c787db2e-b81d-473f-af55-c9044cb62d32`. Si falla: pedir video con hora y revisar `private_voice_calls` y `app_error_logs`.

**Límites conocidos:** los cortes de red no se pueden eliminar, solo mostrarse mejor; el Altavoz no existe en navegadores móviles; no hay validación con dos teléfonos reales.

**Añadido el 2026-12-09 (web, sin APK; Edge `zego-call` v32):** estado «Reconectando…» en cortes de red; al colgar uno se cierra el otro lado (`hangUp` + consulta `status` cada 3 s); tonos de llamada/timbre; reintentos de ZIM más largos (1, 1,5, 2,5 y 3,5 s). Pendiente de validar con dos teléfonos reales. El timbre JS no suena con la pantalla bloqueada.

**Botón «Llamar» con tres opciones (PR #838 de Expressdelivery, PR #319 de Adminexpress, commit `2fdb656f`):** ventana con «Llamada gratis por internet», «Llamada normal» y «Mensaje por WhatsApp» en taxi y Envíos (pasajero y conductor). Solo muestra las opciones encendidas; con una sola la ejecuta directo; sin ninguna el botón desaparece. Interruptores por alcance: `zego_calls_enabled` (internet; Prueba encendido, Producción apagado), `call_normal_enabled` y `call_whatsapp_enabled` (nuevos; encendidos en Prueba y Producción por orden del propietario). Migración `20261209150000_call_options_switches` aplicada: añade las claves a `feature_switch_scoped_keys_v1()` y `trip_counterpart_phone` solo entrega el número si normal o WhatsApp están encendidos. Panel: grupo «Llamar (viaje y envío)». Cambios de comportamiento: el botón aparece también con el viaje en curso; WhatsApp en taxi solo mientras el conductor llega; WhatsApp en Envíos en todo el recorrido (textos nuevos). Android lo recibe solo con un APK. QA en teléfono pendiente.

**Ideas pendientes (sin hacer):** etiqueta «Envío en curso · Iquique»; pantalla propia en Android; estilos Claro/Marca (hoy solo existe la referencia `lib/express_call_screen.dart`); comprobar en el panel de Zego que ZIM sigue activo; borrar la Edge temporal `didit-id-test` en Supabase.
