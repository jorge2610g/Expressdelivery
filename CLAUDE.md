# CLAUDE.md — Express (Expressdelivery)

Punto de partida: `docs/START_HERE.md`. Estado publicado, trabajo en curso y pendientes: `docs/ESTADO_ACTUAL.md` (confirmar siempre en GitHub, Supabase y Play Console). Cambios recientes: `docs/CHANGELOG.md`. Reglas de arquitectura y release: `AGENTS.md`. `docs/historico/` es solo historia.

## Reglas permanentes del propietario

1. **Ningún interruptor es global (2026-12-08).** Se resuelven por alcance (entorno + país + zona) con `feature_switch_enabled_v1`; la regla más específica gana y sin regla = apagado. Producción apagada por defecto en toda función nueva; Prueba encendida. Un interruptor nuevo se añade a `feature_switch_scoped_keys_v1()` y la app lo recibe resuelto en `app_runtime_config()`. Nunca leer una columna global de `app_settings`.
2. **Interruptor solo en funciones grandes (2026-12-04).** Grande = servicio o modo nuevo, dinero (pagos, billetera, cupones), cambio de asignación o pago de viajes, o prueba para el equipo. Los cambios pequeños (tarjeta, botón, texto, banner, diseño) se publican directo. Nunca crear un interruptor por iniciativa propia; si hay duda, preguntar. No borrar interruptores existentes sin orden.
3. **Unir y publicar sin volver a preguntar (2026-12-03).** Cuando el propietario pide un cambio: terminarlo, abrir PR, esperar CI verde, unir y publicar, comprobar `version.json` e informar. Solo cambios pedidos en esa conversación y solo web (Expressdelivery y Adminexpress). Nunca saltar una prueba. Sin «genera APK» literal no se genera APK; sin orden explícita no se promueve a Producción/Play, no se marca actualización crítica ni se envían avisos. Los cambios de base de datos son migraciones nuevas.
4. **Preview y Producción aislados por cuenta.** Una sola web y una sola app (`com.express.usuario1`); el entorno lo decide la cuenta, no la URL ni el build.
5. **Hablar siempre en español (2026-12-18).** Toda respuesta, mensaje, informe o pregunta al propietario va en español, nunca en inglés. Vale también para los agentes (`programador`, `explorador`) y para textos de PR y commits.
6. **Lo que no está activo no se muestra (2026-12-22).** Un servicio o función sin activar en la ciudad y el entorno de la cuenta no aparece en ninguna pantalla del pasajero ni del conductor: ni en filtros, historial, permisos, cupones o textos, y nunca como «No disponible», «Muy pronto» o «Próximamente». Aparece solo cuando se activa. Excepciones: Restaurante y Súper salen como «Muy pronto» en el inicio si el panel los pone en ese estado (propietario, 2026-12-22); lo que está en curso se ve hasta terminar y el dinero ya ganado o cobrado no se oculta.
7. **Verificación del conductor automática (2026-12-22).** Didit lee los documentos y Luxand compara la cara con el carnet; si todo coincide se aprueba solo. Al administrador solo llega lo sospechoso.
8. **Todo APK va a Prueba interna (2026-12-27).** Todo APK que se genere, de Express o de Express Aliados, se sube siempre a la Prueba interna de Google Play. «Genera APK» es una sola orden: se genera el de cada app que toca el cambio, sin que tenga que nombrarlas. Express Admin (Adminexpress) no va a Google Play: se ofrece como actualización dentro de la propia app (`accion: "apk"` y `novedades`). No se da por hecho hasta comprobar que llegó. Producción, actualización crítica y avisos siguen exigiendo una orden aparte.
9. **Consultar el mapa del código antes de cambiar algo (2026-12-27).** Toda sesión usa la skill `mapa-codigo` (`python3 scripts/mapa_codigo/mapa.py buscar|ver|impacto …`) para ir al archivo concreto y ver qué puede dañarse, sin leer archivos enteros. Con `--todos` incluye el panel y Express Aliados: usarlo al tocar la base de datos o una Edge Function. Es una guía: se confirma en el código. Graphify se instala solo al abrir una sesión en la nube (`.claude/hooks/session-start.sh`).
10. **Las skills del proyecto van en el repositorio (2026-12-27).** Se guardan en `.claude/skills/<nombre>/SKILL.md` y así las tienen todas las sesiones, sin instalar nada. Las de la cuenta del propietario ya llegan solas y no se copian aquí.
11. **Mantener el mapa al día en cada cambio (propietario, 2026-12-27).** Todo lo que se agregue, mejore o quite, sea de pasajero, conductor, restaurante o admin, queda reflejado en el mapa en el mismo PR. Las pantallas y servicios se leen solos: al terminar, comprobar con `mapa.py buscar` que lo nuevo sale y lo quitado no. Con una migración nueva: `mapa.py actualizar`, incluir `base_datos.json` y comprobar con `mapa.py revisar`; si es de Expressdelivery, repetirlo en los otros dos repositorios. Antes de consultar, traer lo último de `main`. Pasos en la skill `mapa-codigo`.

## Maquetas (2026-12-21)

- **Las cuatro maquetas son la guía (propietario, 2026-12-24).** Todo cambio de pantalla o de flujo se hace a la vez en la maqueta (repositorio y artefacto) y en el código. Las cuatro, con sus enlaces, están en `docs/maquetas/LEEME.md`; la del administrador vive en `Adminexpress/docs/maquetas/flujo-panel/`.
- La maqueta del flujo del pasajero vive en `docs/maquetas/flujo-pasajero/` (ver su `LEEME.md`); para pasarla a la app se sigue `ESPECIFICACION.md` al 100 %, sin inventar. La del conductor va aparte, en `docs/maquetas/flujo-conductor/`, y la del panel de comercios (web y teléfono en una) en `docs/maquetas/flujo-restaurante/`. Cada cambio que se haga en la maqueta se guarda también en el repositorio. Antes de recrear una pantalla, hacer el inventario completo de lo que tiene en el código.

## WhatsApp verificado (2026-12-06, actualizado 2026-12-18)

- Interruptor por alcance `whatsapp_verification_enabled` (en `feature_switch_scoped_keys_v1()`): hoy encendido en Producción y apagado en Prueba. Apagado = no se exige nada. No crear interruptores nuevos.
- Pasajero: teléfono actual verificado para pedir viaje. Conductor: para pasar a en línea. Cambio de número por Edge `whatsapp-verify` (código al número nuevo).
- **Migración B `20261206141000_whatsapp_verification_server_enforcement` APLICADA** el 2026-12-10 (registrada como `20261210004232`; disparador `a1_whatsapp_verification_guard`). No volver a aplicarla.

## Android y web

- Paquete `com.express.usuario1`, entrypoint `lib/mobile_main.dart`. Versión (`pubspec.yaml`) y build (`.github/build-requests/android-internal.json`) suben juntos. No reutilizar UUID de build ni cambiar la fuente de una candidata ya compilada.
- En Google Play Producción: 1.6.33+222, al 100 %, comprobado en Google Play el 2026-12-30 (antes, 1.6.30+219). En Prueba interna, sin promover: 1.6.20+209, 1.6.21+210 y 1.6.22+211 (2026-12-24). 1.6.23+212 compilada, no entró en Play. 1.6.24+213 subida a Prueba interna el 2026-12-25; reemplaza a la 212. 1.6.25+214 subida a Prueba interna el 2026-12-25; falta la prueba en teléfono. 1.6.27+216 subida a Prueba interna el 2026-12-27; falta la prueba en teléfono. 1.6.28+217 subida a Prueba interna el 2026-12-28; falta la prueba en teléfono. 1.6.30+219 solicitada para Prueba interna el 2026-12-28; falta la prueba en teléfono. 1.6.31+220 subida a Prueba interna el 2026-12-29; falta la prueba en teléfono. 1.6.32+221 solicitada para Prueba interna el 2026-12-29; falta la prueba en teléfono. 1.6.33+222 solicitada para Prueba interna el 2026-12-30; falta la prueba en teléfono. 1.6.34+223 solicitada para Prueba interna el 2027-01-01; falta la prueba en teléfono. Siguiente build: 224. GPS real y llamadas Zego confirmados por el propietario el 2026-12-19.
- Web de pasajeros y conductores: `https://expressviajes.online/`; panel: `https://admin.expressviajes.online/`. Confirmar con `version.json`. Modo conductor web solo para cuentas de Prueba.

## Base de datos (Supabase `zgpijrznvaskgcmauwxx`)

- Migraciones aplicadas no se editan; las nuevas son archivos nuevos. Algunos archivos tienen versión registrada distinta (desajuste solo de registro, no se renombra).
- Sin aplicar: `20261023120000_driver_web_registration_approval_email` (necesita el secreto de Vault `driver_approval_service_role_key`; sin él bloquea aprobaciones de conductores).

## Pendientes y detalle

El listado de pendientes, QA en teléfono, builds y migraciones vive en `docs/ESTADO_ACTUAL.md`; cada PR unido suma una línea a `docs/CHANGELOG.md` (política en `docs/DOCUMENTATION_POLICY.md`). Mantenerlos sincronizados con lo verificado y separar lo comprobado en CI de lo comprobado en teléfonos. El detalle histórico (hashes y `build_jobs` antiguos) está en `docs/historico/CURRENT_STATE_HANDOFF_20261027.md`.

## Flujo de agentes: modelos fijos (propietario, 2026-12-24)

- **Opus 5.6** piensa, coordina y revisa. **`programador` = Sonnet 5.6** escribe el código. **`explorador` = Haiku** lee, busca y revisa el diff.
- Todo agente se lanza con uno de esos dos tipos, que ya tienen el modelo fijado en `.claude/agents/`. Prohibido usar Opus en un agente o lanzar los tipos incluidos (`Explore`, `general-purpose`, `Plan`, copias de la sesión) para leer o revisar: heredan Opus y gastan muchos más tokens. Si alguna vez no hay otra opción, se indica `model: haiku` (leer) o `model: sonnet` (programar).
- No se lanzan varios exploradores para lo que puede hacer uno o una búsqueda directa.
- El coordinador abre el PR, espera CI y publica según las reglas de arriba.
