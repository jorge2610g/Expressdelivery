# Estado actual de Express — 2026-12-26

Foto del proyecto. Datos comprobados el 2026-12-26 en GitHub, en Supabase (`zgpijrznvaskgcmauwxx`) y en los `version.json` públicos. Google Play no se revisó. Salvo que se diga, **nada de esto es prueba en teléfono real**. El estado anterior, con más detalle de diciembre, está en `docs/historico/ESTADO_2026-12-22.md`.

Cuando cambie el estado (unión, publicación, build, migración), actualizar este archivo en el mismo PR y cambiar la fecha del título.

## Publicado

| Qué | Versión | Cómo llega |
|---|---|---|
| Web de pasajeros y conductores `https://expressviajes.online/` | 1.6.26+215, con todo lo de `main` | Sola, al unir en `main` |
| Portal de comercios `https://expressviajes.online/restaurantes/` y menú propio `/local/<nombre>` | El mismo despliegue de la web | Sola, al unir en `main` |
| Panel `https://admin.expressviajes.online/` | 1.1.8+56 | Al unir en Adminexpress con `[deploy-admin-central]` |
| Android Express `com.express.usuario1` | 1.6.19 (208), en Google Play Producción al 100 % desde el 2026-12-22, marcada crítica y avisada | Solo si el propietario escribe «genera APK» |
| Android del panel `com.expressdelivery.admin` | 1.1.8 (56) | Se ofrece dentro de la app. No está en Google Play |
| Android de comercios «Express Aliados» (antes Express Restaurante) `com.expressdelivery.restaurante` | 2.0.8 (2008), con el nombre nuevo, en prueba interna desde el 2026-12-25 | 2.0.7 (2007) en Producción de Google Play, todavía con el nombre anterior bajo el icono |

## En espera del próximo APK

- **Express 1.6.26 (215), pedida por el propietario el 2026-12-26.** Lleva a los teléfonos: #1213 (sesión cerrada), #1215 (mapa sin saltos), #1216 y #1220 (adicionales por barrio), #1219 y #1232 (ofertar o precio fijo), #1221 (sin cobertura), #1226, #1229 y #1233 a #1237 (qué viajes recibe el conductor), #1239 (llamadas) y #1240 (el calor normal no sale antes que los barrios). Necesaria antes de encender en Producción los adicionales o «ofertado y precio fijo».
- **Express Aliados 2.0.9 (2009), pedida por el propietario el 2026-12-26.** Lleva la salida automática cuando se cierra la sesión desde el servidor.
- **Express 1.6.25 (214), en Prueba interna de Google Play desde el 2026-12-25 (#1206).** Release `single-app-android-qa-v1.6.25-build214-sha43799bcf4935-jobc99425de`. El primer intento falló porque Maven Central respondió 429; se repitió igual y entró. Abrir la app ya no corta la música (Stream ponía el modo llamada al conectarse) y la ruta, los puntos y los vehículos siguen al mapa al arrastrarlo. Falta la prueba en teléfono, también una llamada entrante y una saliente.
- **Express 1.6.24 (213), en Prueba interna de Google Play desde el 2026-12-25; reemplaza a la 212.** Google aceptó la subida automática después de que el propietario declarara el micrófono en primer plano. Release `single-app-android-qa-v1.6.24-build213-sha2a6b1443f74c-job4b8c95c6`. Corrige «Conectando…» al terminar una llamada con el teléfono bloqueado. Las llamadas de Stream entre dos Android ya conectan (dos seguidas con la 212, tras publicar `zego-call` v107); falta probar del pasajero al conductor y el bloqueo con la 213. Lleva también #909, #1194, #1195, #1196 y #1197. No se promueve a Producción sin orden del propietario.
- **Express 1.6.23 (212), compilada y firmada el 2026-12-25; nunca entró en Google Play** (rechazo por la declaración de micrófono) y ya no hace falta subirla. El contador interno `app_release_gate` solo avanza cuando Play acepta la subida: si vuelve a pasar, hay que reservar el número siguiente con una migración como `20261231100000_reserva_android_213` (aplicada, registrada como `20261225160346`) antes de pedir otra compilación.
- **Express 1.6.22 (211), subida el 2026-12-24 a Prueba interna.** Lleva #1188: las fotos en los pedidos de restaurante y súper. Falta la prueba en teléfono; no se promueve a Producción sin orden del propietario.
- **Después de la 211 (#909):** el campo del código de WhatsApp y el registro de conductor ya no fallan. En la web, ya; en Android llega con el próximo APK.
- **Express 1.6.21 (210), subida el 2026-12-24 a Prueba interna.** Lleva #1179, #1180, #1182, #1184 y #1185. Falta la prueba en teléfono; no se promueve a Producción sin orden del propietario.
- **Express 1.6.20 (209), subida el 2026-12-24 a Prueba interna.** El inicio con los 4 servicios (#1179) no va en ella. Falta la prueba en teléfono; no se promueve a Producción sin orden del propietario. Lleva #1177 y además: #1118 a #1121, #1124 a #1129, #1131, #1132, #1137 y #1138, el ícono navideño, #1161 (la app se cerraba al elegir el destino en Android 14 o superior; arreglo probable, falta confirmarlo en un teléfono) y #1162 (esqueleto del Inicio del conductor).
- **Panel:** nada pendiente. Express Admin 1.1.8 (56) lleva las fotos de los pedidos de restaurante y súper, y la 1.1.7 (55), las del vehículo y de los envíos y los adicionales por zona; Express Restaurante 2.0.6 (2006), el módulo de envíos y la foto de la entrega, también en los pedidos de la app. Generados el 2026-12-24, sin probar en teléfono. El rediseño igual a la maqueta va en Express Admin 1.1.6 (54) y en Express Restaurante 2.0.4 (2004), generados el 2026-12-24. Qué quedó distinto en el panel y por qué: `Adminexpress/docs/CONTINUAR_MAQUETA_PANEL.md`.

## Servicios por ciudad

| | Producción | Prueba |
|---|---|---|
| **Trinidad** | Viajes en moto y Envíos en moto. Restaurante y Súper, «Muy pronto» | Viajes en moto |
| **Iquique** | Solo Restaurante. `delivery` sigue activo para el registro de repartidores | Restaurante y Súper en la portada |

- **Envíos: solo precio fijo, sin cupones** (Trinidad Bs 10 + 1 por km; Iquique $ 1.000 + 200 por km, mínimo $ 1.200).
- **Temporal:** los restaurantes inventados de Iquique Producción (Pollos El Norte, Sushi Cavancha, Sabores del Puerto, Pizzería Don Luis y Dulce Norte) se apagan con sus banners cuando el propietario lo pida. **Pizza Tattu** es real y cobra con su Mercado Pago.
- **Liquidaciones:** en Chile el local transfiere a la cuenta de Express (cargada en Iquique Producción) y sube su comprobante. En Bolivia Express recibe los pagos por QR y le paga al local cada lunes, descontando la comisión del efectivo.

## Base de datos (Supabase `zgpijrznvaskgcmauwxx`)

- **Últimas migraciones, aplicadas el 2026-12-24:** `20261226005000` (Market por zona en el panel), `20261226010000` (cancelar viaje: 5 minutos gratis), `20261226020000` (compra mínima), `20261226030000` (el cliente cancela su pedido), `20261226040000` (punto de recogida cerca) y `20261226050000` (renovaciones del conductor verificadas solas). Función `document-review-run` v85.
- **Lluvia de Trinidad: apagada por decisión del propietario (2026-12-24).** No hay medición programada ni aviso. La corrección para medir solo lluvia moderada o fuerte está en el commit `a678a8ae`, retirada del PR #1177; no aplicarla sin su orden.
- **Ofertado y precio fijo (2026-12-26).** Regla nueva del propietario, que reemplaza al prepago: con plan vigente el conductor elige ofertado, precio fijo o los dos y no paga comisión; sin plan recibe solo precio fijo, paga 10 % por viaje y puede deber hasta Bs 5 (CLP 1400; `20261231235800_limite_de_deuda_bs_5`, registrada como `20261226053850`). Está en el código con la migración `20261231235000_plan_sin_comision_o_deuda`, aplicada el 2026-12-26 (registrada como `20261226051651`); el panel es Adminexpress #411. Comprar un plan enciende Ofertado solo (`20261231235500`, registrada como `20261226053409`). `driver_work_modes_enabled`: encendido en Prueba, apagado en Producción; se ajusta por ciudad en el panel. Migraciones `20261231180000` (registrada como `20261226022647`), `20261231190000` (registrada como `20261226024646`) y `20261231200000` (registrada como `20261226025726`). PR #1225, #1226 y Adminexpress #410.
- **Calor y adicionales en un solo mapa (2026-12-25).** Capa sobre el mapa base de siempre (Mapbox claro u oscuro). Express paga al conductor un extra por viajes (precio fijo y ofertados) recogidos en un barrio donde faltan conductores o en un horario fijo; si coinciden, el mayor. `driver_zone_extras_enabled`: encendido en Prueba, apagado en Producción; sin barrios cargados o apagado, el conductor ve el mapa de calor de siempre. Unido el 2026-12-26 (#1220 y Adminexpress #407, que además pasa los mapas del panel a Mapbox). Migraciones `20261231140000_adicionales_barrios_y_demanda` y `20261231150000_barrios_prueba_iquique` aplicadas (registradas como `20261226003703` y `20261226003829`); la demanda se revisa cada minuto (`driver-zone-extra-demand`). Prueba tiene 11 barrios de Iquique. Trinidad tiene 27 barrios en Prueba y en Producción, apagados (interruptor por ciudad y demanda), a Bs 1 de 17:00 a 19:00 para que el propietario ponga los montos; los nombres salen de OpenStreetMap y de lugares conocidos, sin lista oficial, y falta que él los revise (`20261231160000_barrios_trinidad`, registrada como `20261226010903`). Cada barrio tiene su interruptor en el panel (`admin_zone_extras_place_set_v1`, migración `20261231170000`, registrada como `20261226011619`): apagado conserva su monto y no paga. En Android llega con la 215; falta la prueba en teléfono. Historia: la primera versión usó cuadritos (`20261226070000_adicionales_por_zona`, registrada como `20261224201827`).
- **Pasajero sin cobertura (2026-12-26).** Se ve el inicio actual con el mapa, «Elegir otra ubicación» y «Actualizar», no la portada antigua. En Android llega con la 215; falta la prueba en teléfono.
- **Sesión cerrada desde el servidor (2026-12-25).** Deja de servir al momento: migración `20261231110000_sesion_cerrada_deja_de_servir`, aplicada (control antes de cada petición, `pgrst.db_pre_request`). La app sale sola al ingreso en la web, el portal y el panel; en teléfonos, con la próxima APK (215). Para apagarlo: `alter role authenticator reset pgrst.db_pre_request; notify pgrst, 'reload config';`. Falta probarlo con un teléfono.
- **Fotos del conductor pedidas otra vez (2026-12-24).** Rechazar o pedir otra foto de perfil, documento o vehículo lo desconecta hasta que la mande (`driver_pending_photo_requests_v1`). Migración `20261226090000`, registrada como `20261224234649`.
- **Envíos para empresas y fotos de envío (2026-12-24).** Migraciones `20261226080000` (registrada como `20261224235943`), `20261226100000` (registrada como `20261225000334`) y `20261226110000` (registrada como `20261225000520`). Solo lo ven los comercios de la categoría `companies`; todavía no hay ninguno creado. Falta la prueba en teléfono, con el próximo APK.
- **Fotos del repartidor que pide un restaurante (2026-12-24).** Migración `20261227080000_fotos_repartidor_de_restaurante` aplicada (registrada como `20261225003952`) y probada en la base con cuentas de Prueba, deshecho. La de entrega la ven el cliente y el local; las dos, solo el administrador. La foto la toma la app nueva (próximo APK).
- **Reserva de viajes programados solo por el servidor (2026-12-25).** Migración `20261212060000_guard_ride_reservation_fields` aplicada (registrada como `20261225055457`): el pasajero ya no puede escribir `reserved_driver_id`, `reserved_at` ni `scheduled_published_at`. Probada antes en la base con una cuenta de Prueba, deshecho.
- **Fotos de los pedidos de restaurante y súper (2026-12-24).** Migración `20261228080000_fotos_de_pedidos` aplicada (registrada como `20261225013843`) y probada en la base con cuentas de Prueba, deshecho. La de entrega la ven el cliente y el local; las dos, solo el administrador. La foto la toma Android 1.6.22 (211). Falta probar en teléfono.
- **Repartidor a la vista del local y pagos del local (2026-12-25, PR #1196).** Migraciones `20261230090000` (registrada como `20261225120955`), `20261230100000` (como `20261225120311`; en Producción la Transferencia solo se ofrece si el local tiene cuenta bancaria) y `20261230110000` (como `20261225121024`; un local con Mercado Pago conectado puede apagar efectivo y transferencia), aplicadas. Va en Express Restaurante 2.0.7. Falta probarlo con un pedido real.
- **Foto revisada, «Llegué» con confirmación, llamadas y menú propio (2026-12-25, PR #1197).** Migración `20261231090000_llamada_del_cliente_en_camino` aplicada (registrada como `20261225121808`); `zego-call` v106 y `marketplace-payments` v111 desplegadas: el cliente llama solo con el pedido recogido, el repartidor siempre. En Android sale con la build 212. Falta probar en teléfono, con una llamada y con un pago real.
- **Interruptores por alcance:** 45 claves en `feature_switch_scoped_keys_v1()`. `marketplace_fixed_dispatch_enabled` está encendido solo en Prueba. `whatsapp_verification_enabled`, solo en Producción. `zego_calls_enabled`, en los dos. `stream_calls_enabled` (llamadas con Stream: web y, desde la build 212, Android), solo en Prueba. La verificación de carnet del pasajero la pide solo Iquique Producción.
- **Tareas programadas activas: 23.** Sin fallos en las 24 horas anteriores al 2026-12-26.
- **Funciones de los últimos días:** `admin-restaurant-access` v85 (acceso temporal por entorno), `admin-order-refund`, `admin-build-worker`, `merchant-build-worker`, `merchant-push` y `express-push-dispatch` v129.
- **Migración B de WhatsApp:** `20261206141000` está aplicada (registrada como `20261210004232`). No volver a aplicarla.
- **Sin aplicar:** `20261023120000_driver_web_registration_approval_email`. Necesita el secreto de Vault `driver_approval_service_role_key`; sin él bloquearía las aprobaciones de conductores.
- **No aplicar nunca:** las de `docs/modulos/MIGRACIONES_CERRADAS.md`.
- Algunos archivos de `supabase/migrations/` tienen en Supabase otra versión que la de su nombre. Es solo de registro; no se renombran.

## Lo último

- **Fase 3 de pasajeros y conductores (24 de diciembre, #1177):** compra mínima, cancelar pedido, cobro por cancelar solo después de 5 minutos, contactos de confianza, punto de recogida comprobado, renovaciones del conductor sin salir de línea y llamadas que conectan solo con un servicio en curso. Las renovaciones automáticas funcionan donde la aprobación automática real está encendida (Prueba y Trinidad Producción); en Iquique Producción siguen manuales. Sin probar en teléfono.
- **Acceso temporal del panel a un local (24 de diciembre, #1166 y Adminexpress #378):** abre el entorno elegido en el panel con una cuenta temporal de Express y se cierra siempre a los 30 minutos. Las dos cuentas (Producción y Prueba) se crean solas la primera vez; están marcadas `restaurant_panel_access` en `account_runtime_bindings.source`. No borrarlas.
- **Operador de ciudad (#1165, Adminexpress #377):** el servidor ya respeta sus permisos en su ciudad. Falta la prueba con la sesión real del operador. 10 de 21 módulos todavía no dan acceso y el panel lo dice.
- **Avisos de administrador (#1164):** van solo a Express Admin si esa cuenta tiene ahí la sesión abierta.
- **Configuración del panel ordenada por módulos** (Adminexpress #375).
- **«Pedidos y viajes»** (#1153, Adminexpress #365): una lista para los cuatro servicios. El reembolso real por Mercado Pago desde el panel no se ha probado.
- **Restaurante** (#1149, #1150, #1152): alarma de pedido hasta aceptar, asignación automática o manual, cancelar con motivo, datos y chat del cliente, avisos con la app cerrada y balance por país.
- **Portal de comercios:** sin registro; las cuentas se crean en el panel. Se entra con correo o Google. No comparte sesión ni avisos con la web principal.

## Maquetas

Las cuatro están completas en el repositorio: pasajero, conductor y restaurante en `docs/maquetas/`, y administrador en `Adminexpress/docs/maquetas/flujo-panel/`. Enlaces y forma de usarlas en `docs/maquetas/LEEME.md`. El **rediseño completo del panel** (grupo R) está terminado y en la web (Adminexpress #382, #383 y #385).

## Pendientes

0. **Ofertado y precio fijo: falta probarlo.** Publicado en la web y el panel; en teléfono llega con el próximo APK (215). Lo no probado y una nota de dinero están en la sección 8 de `docs/ENCARGO_OFERTADO_Y_PRECIO_FIJO.md`. No encender en Producción sin orden del propietario. Plan obligatorio en Iquique solo en Prueba: el panel muestra y cambia únicamente el valor de Producción. Registradas: `20261231210000` como `20261226031031` y `20261231220000` como `20261226034116`.

1. **Decisiones del propietario:**
   - Demanda: hoy casi nunca sube el precio (pide 3 solicitudes en 0,75 km y 5 minutos). Se recomendó 2 km y 10 minutos por ciudad, y decidir si se mantiene el −10 %.
   - Reembolso automático de Mercado Pago cuando cancela el local: en pausa. Hoy está solo en la maqueta.
   - Textos del restaurante copiados tal cual del código (al final de `docs/maquetas/flujo-restaurante/LEEME.md`).
   - Si el servidor bloquea las acciones de conductor de cuentas de Producción desde la web, la prioridad de conductores en Prueba, y qué pasa con las ofertas pendientes al desconectarse.
2. **Panel nuevo:** probarlo con sesiones reales (super administrador y operador de ciudad), en la web y en Express Admin 1.1.6.
3. **Restaurantes en Google Play:** la 2.0.7 es pública y la ficha ya se llama «Express Aliados». La cuenta que publica tiene acceso solo a pruebas; las versiones nuevas se suben a prueba interna con `.github/play-restaurante-subir.json`. Producción la decide el propietario. También permitir `online.expressviajes.express_restaurante://login-callback/` en Supabase Auth para entrar con Google desde la app.
4. **Falta en el servidor:** verificación automática de la foto y los documentos renovados del conductor. Hoy van a revisión.
5. **Falta probar en teléfono:** avisos de Express Admin y de Restaurantes con la app cerrada, impresión con una impresora real, PIN del cliente en un pedido real, y la app 208 en Android 14 o superior.
6. **Llamadas por internet (ZEGO): cupo mensual agotado.** Plan gratis de 100 usuarios al mes (MAU); el 2026-12-25 marcaba 101 y ZEGO rechaza a los demás (`exceed user mau limit`). Cuenta desde el día 1 de cada mes. La 211 conecta solo con un servicio en curso; revisar el contador a mediados de enero y decidir con el propietario si se paga un plan. Los PR antiguos #1003, #880 y #879 y Adminexpress #356 y #353 se cerraron sin unir por orden del propietario (2026-12-25).
   - **Stream en Prueba (2026-12-25, #1192 y Adminexpress #400):** publicado en la web; `zego-call` versión 104. Comprobados el timbre, contestar, rechazar, cancelar y colgar, y el **audio web en los dos sentidos** (2026-12-25).
   - **Stream en Android (PR #1194; compilada de prueba en debug sin permisos nuevos, sin probar en teléfono):** solo el núcleo `stream_video ^1.9.1` (sin `stream_video_flutter` ni el paquete de push), sin permisos nuevos en el manifiesto, solo con `stream_calls_enabled` y desde la build 212. Con la app en segundo plano o cerrada el aviso de llamada llega por FCM desde `zego-call` (función publicada el 2026-12-25, versión 105, igual al repositorio). Migración `llamadas_stream_app_cerrada` aplicada: con Stream la ruta por internet sirve con la otra app cerrada. Cambian `vector_tile` (2.0.1 a 4.0.0; la prueba de tesela dibuja los mismos píxeles), `package_info_plus`, `device_info_plus` y `connectivity_plus`.
   - **Stream en Android como llamada del teléfono (PR #1195; en código, compilado en debug, sin probar en teléfono):** llamada entrante a pantalla completa sobre el bloqueo (`IncomingCallActivity`), se contesta sin desbloquear; aviso fijo con «Colgar» (`CallService`) y **micrófono en segundo plano resuelto en código** con el servicio en primer plano de tipo micrófono. Permisos cuando hacen falta: al empezar un viaje, notificaciones y después, en Android 14 o más, la hoja de pantalla completa (máximo 2 veces por teléfono; si sale al conductor, ese viaje no ve el diálogo de la burbuja); micrófono al llamar o contestar por primera vez (bloqueado y sin él, pide desbloquear). Permiso nuevo `FOREGROUND_SERVICE_MICROPHONE`: **hay que declararlo en Play Console** (contenido de la app, permisos de servicios en primer plano) antes de publicar ese build en Play. ZEGO no cambia y no hay interruptor nuevo.
   - **Permisos de Stream cerrados (2026-12-26):** en el tipo `default`, los roles `user` y `call_member` solo pueden unirse, leer, hablar y terminar; `guest` y los demás tipos de llamada, nada. Comprobado con usuarios ficticios: crear, hacer sonar y grabar dan 403; la llamada normal funciona. La autenticación de la app de Stream ya estaba obligatoria.
   - **Stream primero, ZEGO solo en emergencia grave (#1239):** la regla vive en `stream_call_report_v1` y `stream_call_mode_v1`. Aunque la emergencia se abra, ZEGO no conecta mientras su cupo gratis esté agotado: se ofrece la llamada normal.
   - **Para pasar a Producción:** 215 publicada como obligatoria y después encender `stream_calls_enabled` en Producción desde el panel. No antes: la 208 no sabe usar Stream.
   - La función temporal `tmp-stream-check` quedó anulada (responde 410); el propietario puede borrarla en Supabase.
7. **Edge Functions temporales todavía desplegadas:** `didit-id-test`, `tmp-tutorial-upload` y `whatsapp-check`. Borrarlas solo con orden del propietario.
8. **Avisos de seguridad de Supabase (revisados el 2026-12-19):** ningún error; quedan advertencias de funciones `SECURITY DEFINER` ejecutables, `search_path` mutable y protección de contraseñas filtradas apagada.
9. **CI:** «Express Runtime Monitor» falla desde antes de diciembre. No bloquea los PRs.

## Cuentas de Prueba conocidas

| Cuenta | Uso |
|---|---|
| Pasajero de Prueba (uid `c787db2e-b81d-473f-af55-c9044cb62d32`) | Cliente de Prueba y encargado (`manager`) de **Pizza Tattu** (`8fdf5840-2bf3-43fc-b7d5-09ba541c9cc4`, Iquique). Al ser cliente y local a la vez, las funciones que eligen el rol deben preferir el que corresponde a la acción |
| Repartidor de Prueba (uid `f1c8b3cf-880e-4675-aca8-58ee3ae2fd9f`) | Conductor de Prueba con servicio «Express Moto» |

Nunca usar cuentas ni datos de Producción para probar.
