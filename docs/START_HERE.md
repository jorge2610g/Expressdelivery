# Empieza aquí: guía para trabajar en Express

Punto de partida para cualquier persona o IA que llegue al proyecto. Léela entera antes de cambiar nada. Actualizada el 2026-12-24.

## 1. Orden de lectura

1. `CLAUDE.md`: reglas permanentes del propietario. **Manda sobre todo lo demás.**
2. Esta guía.
3. `docs/ESTADO_ACTUAL.md`: qué está publicado, qué hay en curso y qué falta.
4. `AGENTS.md`: arquitectura y reglas de publicación, en corto.
5. La guía del módulo que vayas a tocar, en `docs/modulos/`.
6. `docs/CHANGELOG.md`: lo último que se unió.

`docs/historico/` es solo historia. No contiene instrucciones vigentes. Si un documento viejo contradice a estos, ganan estos.

## 2. Qué es Express

Plataforma de movilidad y reparto en **Trinidad (Bolivia, BOB)** e **Iquique (Chile, CLP)**. Servicios:

- **Taxi / mototaxi:** el pasajero pide, los conductores ofertan y el pasajero elige. Hay viajes programados, precio fijo, cupones y billetera.
- **Envíos:** paquetes de punto a punto.
- **Market / Express Delivery:** pedidos a restaurantes y locales. Los entrega un repartidor (un conductor con el permiso `market`) con precio fijo. Ver `docs/modulos/MARKET_EXPRESS_DELIVERY.md`.

## 3. Productos y repositorios

| Producto | Repositorio | Dónde corre |
|---|---|---|
| App y web de pasajeros y conductores | `jorge2610g/Expressdelivery` (este) | Android `com.express.usuario1` (entrypoint `lib/mobile_main.dart`) y web `https://expressviajes.online/` (`lib/web_main.dart`) |
| Panel de administración | `jorge2610g/Adminexpress` | `https://admin.expressviajes.online/` y app Android `com.expressdelivery.admin` (mismo código; se actualiza desde la propia app) |
| App de comercios, Express Aliados (antes Express Restaurante) | `jorge2610g/Express_Restaurante` | Android `com.expressdelivery.restaurante`, con las pantallas del portal `https://expressviajes.online/restaurantes/` (se traen con `tool/sincronizar_portal.py`) |
| Backend | Supabase `zgpijrznvaskgcmauwxx` | Postgres, RLS, RPC, Edge Functions y cron |

**Hay una sola app y una sola web de pasajeros y conductores.** El panel y el restaurante son productos aparte. No crear APKs, dominios ni pipelines de «Preview» o «QA».

## 4. Prueba y Producción

- **Prueba y Producción no son apps ni webs distintas.** Las decide la **cuenta** con la que se entra: `account_runtime_bindings.environment` vale `preview` o `production`.
- Cada viaje, envío, pedido y pago se etiqueta con el entorno. RLS y las RPC impiden que se mezclen.
- Para probar, usar cuentas de Prueba (ver `docs/ESTADO_ACTUAL.md`). Nunca tocar datos reales.
- En el panel, el rol, las zonas y los módulos salen de `admin_access_context()`.

## 5. Maquetas

Cuatro maquetas son la guía de las pantallas: pasajero, conductor, restaurante y administrador. **Todo cambio de pantalla o de flujo se hace a la vez en la maqueta y en el código.** Cómo abrirlas, cambiarlas y copiarlas a otra sesión: `docs/maquetas/LEEME.md`.

## 6. Interruptores de funciones

- **Ninguno es global.** Se resuelven por entorno, país y zona con `feature_switch_enabled_v1`; la regla más específica gana y, si no hay regla, el interruptor está apagado.
- **Una función nueva se crea apagada en Producción y encendida en Prueba.**
- La app recibe los valores ya resueltos en `app_runtime_config()`. No leer columnas globales de `app_settings`.
- **Solo se crea un interruptor para funciones grandes, y solo si el propietario lo pide.** Son grandes: un servicio o modo nuevo, algo con dinero, un cambio en cómo se asignan o pagan los viajes, o una prueba para el equipo. Un botón, un texto o un diseño se publican directo.
- Para añadir uno, se suma la clave a `feature_switch_scoped_keys_v1()`.

## 7. Mapa del código

Para ir directo a algo concreto, usar el mapa (skill `mapa-codigo`): `python3 scripts/mapa_codigo/mapa.py buscar billetera`, `ver <archivo>` o `impacto <archivo o tabla>`. La app se lee en cada consulta y las tablas se recalculan solas si cambian las migraciones. Con `--todos` une este repositorio, Adminexpress y Express_Restaurante.

| Ruta | Contenido |
|---|---|
| `lib/video_style_home.dart` (~23 600 líneas) | Inicio de pasajero y conductor: mapa, pedir viaje, ofertas, viaje activo (`_PassengerActiveTripCard`) y modo conductor |
| `lib/connected_experience.dart` | Contenedor de servicios (Taxi, Envíos, Delivery) y restauración de pantallas |
| `lib/express_delivery_v2_page.dart` | Market: inicio, locales, carrito y seguimiento del pedido |
| `lib/marketplace_*.dart`, `lib/restaurant_*.dart` | Pago del Market, panel del local y portal del restaurante |
| `lib/express_account_pages.dart` | Cuenta, perfil, billetera y ajustes |
| `lib/driver_*.dart` | Registro, documentos, tutoriales y suscripción del conductor |
| `lib/private_voice_call.dart`, `lib/trip_contact_options.dart` | Llamada por internet (ZEGO) y opciones de contacto |
| `lib/map_provider.dart` | Mapas y rutas por calles (`ExpressMapProvider.drivingRoute`) |
| `lib/core/` | Arranque de Supabase, entorno de la cuenta, caché |
| `lib/widgets/` | Tarjetas compartidas: `ExpressTripCard`, `ExpressActiveCard` |
| `lib/design/` | Tokens y componentes de diseño |
| `supabase/migrations/` | Migraciones (más de 620 archivos; hay 813 registradas en Supabase) |
| `supabase/functions/` | Edge Functions, por ejemplo `zego-call`, `whatsapp-verify`, `marketplace-payments`, `merchant-mercadopago` y `driver-wallet-gateway` |
| `test/` | Más de 330 archivos de prueba. Muchos son «pruebas de contrato» que leen el código fuente |
| `scripts/mapa_codigo/` | Mapa del código: consulta, página interactiva y pruebas (`test_mapa.py`) |
| `.claude/` | Agentes, skills del proyecto y preparación automática de cada sesión |
| `.github/workflows/` | CI, `deploy-web.yml` y `build-android.yml` |
| `docs/ci/`, `docs/pending_migrations/` | Los usan el CI y algunas pruebas. **No moverlos** |

## 8. Cómo se trabaja

**Agentes:** Opus coordina. `programador` (`.claude/agents/programador.md`) escribe el código. `explorador` (Haiku, `.claude/agents/explorador.md`) lee el código antes del cambio y revisa el diff después.

**Ciclo de un cambio pedido por el propietario** (regla 3 de `CLAUDE.md`):

1. Trabajar en la rama asignada a la sesión.
2. Cambio mínimo, con su prueba en `test/`.
3. Ejecutar `flutter analyze` y `flutter test`.
4. Si hay base de datos, crear una **migración nueva**. Probarla antes en `execute_sql` dentro de un bloque que termine en `raise exception 'PRUEBA …'`, para que se revierta. Para simular un usuario:
   ```sql
   select set_config('request.jwt.claims',
     json_build_object('sub', '<uid>', 'role', 'authenticated')::text, true);
   set local role authenticated;
   ```
5. Abrir el PR en borrador y marcarlo listo con:
   `gh api -X POST repos/jorge2610g/<repo>/pulls/N/ccr/ready_for_review`
6. Esperar el CI en verde. **Nunca saltar una prueba.**
7. Unir con squash:
   `gh api -X PUT repos/jorge2610g/<repo>/pulls/N/merge -f merge_method=squash`
8. Aplicar la migración en Supabase.
9. Esperar el despliegue. `deploy-web.yml` corre al unir en `main` cambios de `lib/`, `assets/` o `web/`.
10. Comprobar `https://expressviajes.online/version.json`: el campo `commit` debe ser el de `main`.
11. Actualizar `docs/ESTADO_ACTUAL.md` y `docs/CHANGELOG.md`.
12. Informar al propietario **en español**.

**El panel (Adminexpress)** solo se despliega con `[deploy-admin-central]` en el mensaje del commit o con el workflow manual.

**Android:**

- Solo cuando el propietario escribe «genera APK».
- Se suben juntos la versión de `pubspec.yaml` y `.github/build-requests/android-internal.json` (`version_name` y `build_number`). El workflow oficial compila y sube a Prueba interna.
- **Todo APK que se genere, de Express o de Express Aliados, se sube siempre a la Prueba interna de Google Play** (propietario, 2026-12-27). Producción sigue exigiendo una orden aparte.
- Las apps del panel y de restaurantes se compilan en su repositorio, al cambiar `.github/release-request.json` en `main` y subir la versión. También solo por orden del propietario.
- Express Aliados se sube a la Prueba interna con `play-restaurante-subir.yml`, sin pedirle nada más al propietario ni tocar Producción. Al terminar la compilación, quien la genera no espera: GitHub atrasa las revisiones programadas, a veces horas. Cambia `.github/play-restaurante-subir.json` en `main` (ejecución y sha256 del `pedido.json`) y comprueba que diga «está en prueba interna». La revisión programada queda de respaldo.
- **«Genera APK» es un solo paso** (propietario, 2026-12-27): se genera el APK de cada app que toca el cambio, sin que tenga que nombrarlas. Express y Express Aliados llegan solas a la Prueba interna de Google Play; Express Admin se ofrece como actualización dentro de la propia app (`accion: "apk"` y novedades), no va a Google Play. Producción, actualización crítica y avisos siguen exigiendo una orden aparte.
- El aviso «Actualización disponible» dentro de la app no se enciende solo: lo activa el propietario en el panel (2026-12-28).
- Pasar a Producción o Play, marcar la actualización como obligatoria o enviar avisos requiere **otra orden explícita**.

## 9. Prohibido

- Editar o borrar una migración ya aplicada.
- Crear interruptores por iniciativa propia o borrar los que existen.
- Generar APK sin «genera APK». Promover a Producción sin orden.
- Guardar secretos, tokens o keystores en Git.
- `git stash`.
- Crear otra app, otra web u otro paquete para pruebas.
- Afectar el servicio real de Taxi o Envíos en Producción para facilitar pruebas.
- Poner identificadores de modelos de IA en commits o PRs.

## 10. Guías de módulo vigentes (`docs/modulos/`)

| Archivo | Tema |
|---|---|
| `MARKET_EXPRESS_DELIVERY.md` | Pedidos de restaurante, pagos, transferencia y seguimiento |
| `PRIVATE_VOICE_CALLS.md`, `ZEGO_BACKGROUND_CALLS_RUNBOOK_20261014.md` | Llamadas por internet ZEGO |
| `DRIVER_BACKGROUND_LOCATION.md` | Ubicación del conductor en línea |
| `DRIVER_WEB_REGISTRATION.md` | Registro web de conductores |
| `TRIP_SHARE_LIVE_LINK.md` | Compartir el viaje en vivo |
| `WALLET_DEBT_THRESHOLDS_2026-10-23.md` | Topes de deuda de billetera |
| `CURRENCY_FARE_ROUNDING_2026-10-12.md` | Redondeo de tarifas por moneda |
| `ADMOB_ADMIN_CONTROLS.md` | AdMob retirado de la app (no reactivar) |
| `MIGRACIONES_CERRADAS.md` | Migraciones que nunca se aplican |

Estas guías se escribieron en octubre y noviembre, y algunas secciones pueden estar atrasadas. Antes de apoyarse en ellas, comprobar contra el código.
