# Estado actual de Express — 2026-12-22

> **2026-12-22: el modo conductor pasa a la maqueta aprobada, por partes** (`docs/maquetas/flujo-conductor/`). Parte 1 en la web (PR #1092): Inicio, menú, avisos, barra flotante, mapa de calor y entrada directa al modo conductor al enviar la solicitud. En la web el modo conductor solo existe para cuentas de Prueba; Android lo recibe con el próximo APK. Probado con pruebas automáticas y capturas, **no en un teléfono real**. Parte 2 (PR #1093): solicitudes, espera y lista. Parte 3 (PR #1094): servicio en curso, navegación y sus ventanas. Parte 4 (PR #1095): historial, ganancias y billetera. Parte 5 (PR #1096): perfil. Parte 6 (PR #1097): trabajo. Parte 7 (PR #1098): menú (retos, referidos, tutoriales, Centro Express y permisos). **Falta en el servidor:** la verificación automática de la foto y los documentos renovados; hoy van a revisión.

> **2026-12-22: la app solo muestra lo que está activo en la ciudad** (PR #1090), para pasajero y conductor; en la web, Android con el próximo APK. **Pendiente:** cambio de foto y documentos del conductor con verificación automática (hoy solo al registrarse).

> **2026-12-22: la app del pasajero usa el diseño de la maqueta** (`docs/maquetas/flujo-pasajero/`). En la web desde la unión de este PR; Android sigue en la 205 hasta el próximo APK. Las pantallas del conductor no cambian. Probado con pruebas automáticas y capturas, **no en un teléfono real**. Pendiente del pasajero: foto con verificación facial, puntos fijos de recogida por cuadra e ícono navideño.

> **2026-12-21: la verificación con Socure se quitó de la app** (página y entrada «Verificar identidad» del perfil). La parte del servidor (Edge Functions y migración aplicada) sigue igual.

> **2026-12-21 (corregido): la web queda como tras el arreglo del QR (#1002) más Socure; sin el rediseño (#1004–#1007, #1014).** Antes, por error de alcance, había vuelto a la build 205:
> **2026-12-21: la web vuelve al código de la build 205** (commit `d527d5d`) a pedido del propietario. Todo lo unido de #956 a #1015 deja de estar en la web y en `main` (el código sigue en el historial de git para recuperarlo). Las migraciones de ese período siguen aplicadas en Supabase y sus archivos se conservan en `supabase/migrations/`.

Foto del estado del proyecto. Datos comprobados el 2026-12-19 en GitHub, en Supabase (`zgpijrznvaskgcmauwxx`) y en los `version.json` públicos. Google Play no se revisó en Play Console. Salvo que se diga, **nada de esto es prueba en teléfono real**.

Cuando cambie el estado (unión, publicación, build, migración), actualizar este archivo en el mismo PR y cambiar la fecha del título.

## Publicado

| Qué | Versión | Comprobación |
|---|---|---|
| Web pasajero/conductor `https://expressviajes.online/` | 1.6.19+208, commit `267ddd7` (PR #1117) | `version.json`, desplegada el 2026-12-22 |
| Panel `https://admin.expressviajes.online/` | Adminexpress 1.0.2+47, commit `ca34981` | `version.json`, desplegado el 2026-12-19 04:24 UTC |
| Android `com.express.usuario1` | 1.6.16+205 (`build_jobs` `b8cc393a…`) | En Play Producción según `sync-play-production`. Publicada en `app_releases` como **actualización obligatoria** el 2026-12-18 16:48 UTC; se avisó a 272 usuarios. El propietario aprobó la prueba en teléfono |

- **Android en Producción: 1.6.19 (208)**, promovida por el propietario al 100 % el 2026-12-22, marcada crítica y avisada a los usuarios.
- **Siguiente build Android: 209, sin generar.** En `main` ya están cargados sus cambios: #1118 a #1121 y #1124 a #1129, #1131 y #1132, y #1161 (la app se cerraba al elegir el destino en Android 14 o superior; confirmarlo en un teléfono) y #1162 (esqueleto del Inicio del conductor a su tamaño real); se siguen sumando parches. Solo se genera cuando el propietario escribe «genera APK».
- Todo lo unido después de la 205 (#956 en adelante: Market, portada por entorno, cupón automático y conductores de Prueba sin bloqueo de zona) está **solo en la web**. Llegará a Android con el próximo APK.

## Base de datos (Supabase `zgpijrznvaskgcmauwxx`)

- **737 migraciones registradas.** La última es `20261219232533 market_codigo_entrega_repartidor` (archivo `20261219210000`).
- **Del 2026-12-18 al 2026-12-19 se aplicaron:**
  - `preview_sin_bloqueo_de_zona`
  - `auto_cupon_personal_primer_viaje`
  - `portada_zona_por_entorno`
  - `market_transferencia_flujo_local`
  - `market_pedido_en_vivo`
  - `market_entrega_transferencia_y_auto_repartidor`
  - `passenger_home_sin_pedidos_restaurante`
  - `market_datos_bancarios_como_local`
  - `market_pedidos_precio_fijo_uno_a_uno`
  - `market_codigo_entrega_repartidor`
- **Interruptores por alcance:** 37 claves en `feature_switch_scoped_keys_v1()`. La nueva `marketplace_fixed_dispatch_enabled` (pedidos de restaurante a precio fijo uno a uno) está encendida en Prueba y apagada en Producción. `whatsapp_verification_enabled` está encendido en Producción y apagado en Prueba.
- **Verificación de carnet del pasajero** (`passenger_identity_verification_enabled`): **apagada en Prueba** (regla de entorno `preview`, cambiada el 2026-12-19 16:55 UTC). En Producción sigue igual: Iquique la pide y Trinidad no (reglas por zona; la regla general de Producción está apagada). Comprobado en `feature_switch_scopes` el 2026-12-19.
- **Tareas programadas (cron) activas: 21.** La más nueva es `delivery-fixed-dispatch-tick` (cada 5 s): vence los turnos de 30 s de los pedidos de restaurante uno a uno y pasa al siguiente repartidor. `market-auto-dispatch-prepared` corre cada minuto: a los 15 min en `preparing` busca repartidor.
- **Migración B de WhatsApp:** `20261206141000` está aplicada (registrada como `20261210004232`). No volver a aplicarla.
- **Sin aplicar:** `20261023120000_driver_web_registration_approval_email`. Necesita el secreto de Vault `driver_approval_service_role_key`; sin él bloquearía las aprobaciones de conductores.
- **No aplicar nunca:** las migraciones listadas en `docs/modulos/MIGRACIONES_CERRADAS.md`.
- **Desajustes de registro:** algunos archivos de `supabase/migrations/` tienen en Supabase una versión distinta de la de su nombre. El problema es solo de registro y los archivos no se renombran.

## Último cambio del Market (2026-12-19)

El seguimiento del pedido del cliente ya es igual al taxi (#968) y, con la migración `llamada_y_datos_repartidor_pedidos` y la Edge `zego-call` actualizada:

- Cliente y repartidor se llaman con la misma llamada del taxi (internet con plan B de llamada normal, en ambos sentidos). La llamada por internet depende del interruptor `zego_calls_enabled` (apagado en Producción); sin él se ofrece la llamada normal.
- La tarjeta muestra el nombre real del repartidor (solo mientras el pedido está activo).
- La posición del repartidor se actualiza cada 4 s en el mapa (también a pantalla completa) y la ruta se recalcula al moverse más de 80 m.
- Probado en la base con un pedido real de Prueba (revertido). Migración aplicada y Edge `zego-call` v87 desplegada el 2026-12-19. Probado por el propietario el 2026-12-19.

Pedidos de restaurante a precio fijo uno a uno (2026-12-19, migración `market_pedidos_precio_fijo_uno_a_uno`): con `marketplace_fixed_dispatch_enabled` encendido (solo Prueba) el pedido se ofrece a un repartidor a la vez durante 30 s y no queda en «Solicitudes». La tarjeta de restaurante ya no muestra «Pedir más» en ningún entorno. Probado en la base con rollback y por el propietario el 2026-12-19.

Código de entrega y confirmaciones del repartidor (2026-12-19, migración `market_codigo_entrega_repartidor`, aplicada): la tarjeta de restaurante pregunta antes de retirar y de entregar, y entrega solo con el código de 6 dígitos del cliente (RPC `marketplace_driver_deliver_with_code_v1`). El cliente ve siempre el mismo código. Android 205 sigue entregando sin código (`advance_delivery` sin cambios) hasta la 206. Probado en la base con rollback; sin probar todavía en teléfonos.

Detalle del módulo: `docs/modulos/MARKET_EXPRESS_DELIVERY.md`.

### Probado por el propietario (2026-12-19)

El propietario confirmó como probado todo lo publicado hasta #978:

- **Market, cliente:** pago con transferencia (datos, copiar, comprobante, rechazo, «Verificando tu pago») (#962, #963); estados en tiempo real (#963); al recargar vuelve al seguimiento (#966); seguimiento igual al taxi con mapa a pantalla completa y ruta por calles (#968); tarjeta arrastrable desde las etapas (#975); nombre y posición en vivo del repartidor (#970); llamada con el repartidor en ambos sentidos (#970); cupón automático del primer viaje (#959).
- **Restaurante (23 de diciembre):** el repartidor confirma el pago al retirar (el local ya no libera); asignación automática o manual por local, desde Inicio (todos parten en manual); sonido de pedido en bucle hasta aceptar; cancelar con motivo; datos y chat del cliente. Migración `20261224140000` aplicada (#1149).
- **App Android del panel (23 de diciembre):** `com.expressdelivery.admin`, código en Adminexpress; avisos (`20261225100000`) y firma propia (`20261225120000`, `admin-build-worker`) aplicados. Falta probarlos en un teléfono real.
- **APK del panel 1.1.3 (24 de diciembre):** disponible dentro de la app para quien tiene la 1.1.2 (Adminexpress #369, #370 y #371). Actualización confirmada por el propietario en su teléfono. En espera del siguiente APK del panel: Configuración ordenada por módulos (Adminexpress #375, ya en la web) y operador de ciudad; las mejoras nuevas van a la web y se anotan aquí hasta que el propietario pida el APK.
- **Operador de ciudad (24 de diciembre):** `20261225163000` y `20261225164000` aplicadas y probadas con rollback (su ciudad, otra ciudad, administrador y sin sesión). Fotos, documentos, ficha, tamaños de paquete, datos leídos y SOS, según su permiso. No se ha probado con la sesión real del operador.
- **«Pedidos y viajes» del panel (23 de diciembre):** servidor aplicado y probado en la base con rollback (#1153); el panel lo usa desde la 1.1.1. El reembolso real por Mercado Pago desde el panel no se ha probado todavía.
- **App Android de restaurantes (23 de diciembre):** avisos propios con la app cerrada; migración `20261224150000` aplicada y función `merchant-push` desplegada (#1150). Falta probarlos en un teléfono real. El reembolso por Mercado Pago está solo en la maqueta.
- **Market, local:** «Enviar estos datos al cliente» con cuenta cliente y local (#967); pasos 1 a 3 en tiempo real, «Sí, recibí el pago» y «No llegó» (#963, #965); aviso y búsqueda automática de repartidor a los 15 min (#964, #965).
- **Market, repartidor:** misma tarjeta del taxi (#972); «Navegar» en restaurante y envíos (#978); precio fijo uno a uno en Prueba (#977); sin «Pedir más» (#977); entrega de pedidos pagados con transferencia (#964).
- **Mapa:** el mapa del conductor gira con la marcha (#974); el fondo de la web gira con la ruta (#976); portada por zona según el entorno (#960, Adminexpress #345).
- **Teléfonos reales:** GPS real y llamadas Zego entre dos teléfonos.

Sin probar todavía: #979 (confirmar retiro y entrega con código de entrega).

Tiempo real del local (2026-12-20, migración `market_pedido_en_vivo_local`): la web del restaurante ahora recibe los cambios del cliente y del repartidor sin recargar, porque la regla de lectura de `marketplace_order_live` usa `marketplace_is_merchant_member` en vez de leer una tabla que el encargado no puede consultar, y los cambios en `delivery_requests` también avisan. Probado en la base con rollback y por el propietario el 2026-12-20 (la web del restaurante se actualiza sola).

`express-push-dispatch` está desplegada en la versión 129 (2026-12-22, autorizada por el propietario): con la app cerrada, los pedidos de restaurante y súper llegan en la tarjeta flotante desde la build 206; las anteriores siguen con la notificación normal. Falta verla con un pedido real.

En la 206: tarjeta flotante blanca con restaurante y supermercado (PR #1106) y ofertas que encienden la pantalla bloqueada (`LockOfferActivity`). La 206 (1.6.17) está en Prueba interna desde el 2026-12-22, sin promover a Producción; la 207 (1.6.18, `build_jobs` `c09a1bfd…`, commit `1c1a275`) está en Prueba interna desde las 19:58 UTC del mismo día. En la prueba del propietario, la pantalla de bloqueo de la 206 salía sin tarjeta: corregido en la 207 (PR #1113). El icono navideño de la ficha de Play lo subió el propietario el 2026-12-22; el proceso `play-store-icon.yml` no puede confirmar cambios hasta que la cuenta `play-publisher` tenga permiso sobre la ficha. Falta probar en teléfonos (Android 14 o más con y sin el permiso de pantalla completa, y un Xiaomi o Samsung).

## Pendientes

1. **PRs abiertos de Expressdelivery** (todos de antes del 2026-12-13; revisar con el propietario antes de tocarlos):
   - #909: reserva solo por el servidor, código de WhatsApp y registro de conductor.
   - #880: piloto nativo de WhatsApp directo.
   - #879: bot de Prueba con «Pedir mototaxi» en WhatsApp.
2. **Sin respuesta del propietario:**
   - Activar Market en Trinidad y la configuración de pagos de Antojos (no se sabe en qué entorno).
   - Si se crea otro cupón del 30 %.
3. **Pizza Tattu** ya conectó su Mercado Pago y cobra de verdad en Iquique Producción (primer pago confirmado el 2026-12-23). Falta ver en un teléfono el regreso automático a Express al terminar de pagar (#1129).
   - **Iquique Producción:** solo Restaurante (orden del propietario, 2026-12-23). Viajes, Envíos y Súper apagados; `delivery` sigue activo solo para el registro de repartidores. Pruebas conserva Restaurante y Súper.
   - **Portal de comercios:** sin registro (también cerrado en el servidor); las cuentas se crean en el panel. Se entra con correo o Google y una cuenta sin comercio se rechaza. Portal y web principal no comparten sesión ni avisos.
   - **Menú propio de cada local:** `expressviajes.online/local/<nombre>` (`marketplace_merchants.share_slug`, no cambia con el nombre). Misma compra de la app con un solo local; pedir exige cuenta de Express. Sin sesión solo se ven locales publicados en Producción.
   - **Temporal:** los 5 restaurantes inventados de Iquique Producción se apagan, con sus banners, cuando el propietario lo pida.
4. **Edge Functions temporales todavía desplegadas:** `didit-id-test`, `tmp-tutorial-upload` y `whatsapp-check` (esta última es un stub que responde 410 y no está en el repositorio). Borrarlas solo con orden del propietario.
5. **Advisors de seguridad de Supabase:** no hay ningún ERROR, pero quedan avisos WARN:
   - funciones `SECURITY DEFINER` ejecutables por `anon`/`authenticated`;
   - `search_path` mutable;
   - protección de contraseñas filtradas apagada.
6. **Sin probar:** #979 (confirmar retiro y entrega con código de entrega). El GPS real, las llamadas Zego entre dos teléfonos y el flujo Market hasta #978 los confirmó el propietario el 2026-12-19 (ver «Probado por el propietario»).
7. **Sin decidir:**
   - El servidor todavía no bloquea las acciones de conductor de cuentas de Producción desde la web.
   - La prioridad de conductores en Prueba copia la de Producción.
   - Qué pasa con las ofertas pendientes cuando el conductor se desconecta.
8. **CI:** el workflow programado «Express Runtime Monitor» falla desde antes de los cambios de diciembre. No bloquea los PRs.

## Cuentas de Prueba conocidas

| Cuenta | Uso |
|---|---|
| `pasajero@gmail.com` (uid `c787db2e-b81d-473f-af55-c9044cb62d32`) | Cliente de Prueba. También es encargado (`manager`) del local **Pizza Tattu** (`merchant_id 8fdf5840-2bf3-43fc-b7d5-09ba541c9cc4`, Iquique). Al ser cliente y local a la vez, las funciones que eligen el rol deben preferir el que corresponde a la acción |
| Repartidor de Prueba (uid `f1c8b3cf-880e-4675-aca8-58ee3ae2fd9f`) | Conductor de Prueba con servicio «Express Moto» |

Nunca usar cuentas ni datos de Producción para probar.
