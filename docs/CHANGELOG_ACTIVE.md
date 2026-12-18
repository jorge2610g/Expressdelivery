## 2026-12-18 · Este registro dejó de llevarse el 2026-11-25

- Desde el 2026-11-26 los cambios no se anotaron aquí. El estado verificado y el resumen de lo unido del 2026-12-09 al 2026-12-18 (Expressdelivery #893–#944) están en `docs/CURRENT_STATE_HANDOFF_20261027.md`, sección «Estado vigente — 2026-12-18»; el historial completo está en los PR de GitHub.
- Web `expressviajes.online` en `0e36373` (1.6.12+201). Android 1.6.12+201 publicado como actualización obligatoria el 2026-12-12. Migración B de WhatsApp aplicada el 2026-12-10.

## 2026-11-25 · Banners compactos para conservar el mapa visible

- La creatividad dentro de una tarjeta ocupa como máximo 180 px lógicos o el 20 % del alto de pantalla, lo que sea menor. Las imágenes panorámicas siguen pudiendo ocupar menos alto; los diseños altos y cuadrados se ajustan completos dentro de ese espacio.
- Mantiene imagen sin textos internos, URL propia, rotación, gesto horizontal y actualización Realtime. La hoja sigue creciendo/reduciéndose con el contenido; el límite es específico de la publicidad insertada, no de todas las tarjetas.
- Estado: validación y publicación web autorizada en curso. No se genera APK.

## 2026-11-25 · Corrección visual de banners y altura del inicio

- Los banners son imágenes completas con sus proporciones originales, sin añadir título, descripción ni botón sobre la creatividad. Los registros antiguos sin imagen/video válido no se muestran como anuncios de texto.
- Inicio de Taxi conserva el buscador antes del banner inferior. La hoja crece con el contenido y se desplaza solo al alcanzar el límite de la pantalla; el saludo y título siguen la referencia alineada a la izquierda.
- Carrusel compartido con rotación, indicadores y gesto horizontal; su altura cambia con la imagen activa. Tres pruebas de widgets validan proporción 1280×400 y crecimiento de hoja con límite en pantallas cortas.
- Tarjetas del inicio, Beneficios y listados de productos/locales usan altura natural; los paneles de pasajero y conductor crecen hasta el espacio disponible. Se conserva el tamaño de imágenes, mapas y controles.
- Banners reaccionan en vivo a creación, edición y eliminación mediante revisiones protegidas por entorno; se recuperan al reconectar o volver a la app. Migraciones `20261125020401_express_ad_live_revisions.sql` y `20261125021112_guard_ad_revisions_zone_deletion.sql` aplicadas. Trigger verificado con insert/update/delete en transacción revertida; RLS activo, sin lectura anónima ni escritura de clientes.
- Publicado en PR #518, commit `448a74df210cecb8e80a528fe9b6f439e79b78ef`; validación PR [45531154350](https://github.com/jorge2610g/Expressdelivery/actions/runs/45531154350) y despliegue [45531915672](https://github.com/jorge2610g/Expressdelivery/actions/runs/45531915672) en verde. Verificados versión exacta y HTTP 200 del dominio. Admin con calendario/borrador publicado en PR #219, commit `ec46711`, deployment 45531286788 en verde. Las pruebas de widgets verifican proporción, crecimiento/reducción de tarjetas y edición/calendario sin pérdida de borrador; análisis sin errores. QA visual con sesión Preview y teléfonos pendiente del propietario. No se generó APK.

## 2026-11-25 · Banners publicitarios en pasajero, conductor y Delivery — preparado

- La app muestra campañas rotativas por posición en el inicio de Taxi, el mapa, selector/búsqueda, viaje completado, popup de inicio, inicio de Delivery, inicio del pasajero y panel inactivo del conductor (arriba/abajo). Los enlaces externos se limitan a HTTPS.
- El conductor solo consulta campañas de su zona cuando su perfil está aprobado. Vistas y clics se cuentan una vez por banner, posición y usuario al día; Admin recibe métricas agregadas.
- Migraciones aditivas `20261125011240_express_ads_driver_placements_and_metrics.sql` y `20261125012608_admin_landing_banner_delete_v1.sql`, aplicadas al esquema compartido de Supabase sin activar campañas.
- **Publicado:** PR #517, commit `3754cfec2ec3acc2580f3213bfa616096a82a09b`, deployment [45527662142](https://github.com/jorge2610g/Expressdelivery/actions/runs/45527662142) y QA [45527662183](https://github.com/jorge2610g/Expressdelivery/actions/runs/45527662183) en verde. Verificados `version.json` y HTTP 200 del dominio oficial; análisis de archivos modificados sin errores y 693 pruebas locales aprobadas. Admin publicado en PR #218, commit `5bbbeb6`. QA visual con sesión Preview y teléfonos pendientes del propietario. No se generó APK.

## 2026-11-24 · Retos del conductor con pestañas dedicadas

- El acceso del conductor separa «Retos» y «Referidos». «Retos» abre **Disponibles / Mis Retos / Historial** y presenta las metas, periodos, fechas, recompensas, progreso e inscripción al reto.
- La inscripción conserva la autorización y las reglas ya instaladas del servidor. Este ajuste de interfaz no crea ni aplica migraciones.
- La lista/resumen de Clientes usa los RPC de `admin_customer_list_dashboard`, aplicado a Supabase (registro `20261124234041`).
- **Estado:** PR #515 en CI; no se ha publicado la web, no se ha hecho QA visual y no se generó APK.

## 2026-10-29 · Aislar la sincronización del track de Google Play con RLS

- Se activa RLS en `public.android_play_production_sync`, un espejo interno del track de Producción.
- `anon` y `authenticated` conservan revocados los permisos directos; no se agregan políticas para ellos. El worker `service_role` y las funciones existentes `SECURITY DEFINER` propiedad de `postgres` mantienen su acceso.
- Migración `20261029201736_enable_android_play_sync_rls_20261029.sql` aplicada en Producción. Verificación posterior: RLS activo, `anon`/`authenticated` sin grants y `service_role` con `BYPASSRLS` y permisos de lectura/escritura previstos.

## 2026-10-23 · Aislar configuraciones financieras con RLS

- Se activa RLS en `zone_cancellation_fee_rules`, `private.driver_subscription_provider_settings` y `private.zone_payment_provider_settings`.
- Se revoca acceso directo de `anon` y `authenticated` y se agregan políticas solo para `service_role`; los clientes continúan usando RPCs con validación de identidad, rol, zona y entorno. Los RPCs existentes son `SECURITY DEFINER` propiedad de `postgres`.
- Migraciones `20261023213423_enable_rls_finance_provider_settings.sql` y `20261023213509_add_service_role_policies_finance_settings.sql` aplicadas en Producción; verificación: RLS activo, políticas restringidas y ningún grant directo a roles cliente.
- La versión Android 1.6.3+145 precede al PR #286; el cambio de deuda administrativa aún requiere una candidata oficial posterior para verse en la app.

## 2026-10-14 · Auditoría transversal de código y documentación de continuidad (SOLO DOCS)

- Se recorrió el árbol GitHub de Express Principal y AdminExpress, se contrastaron módulos cliente, conductor, comercio, backend, autenticación, push, voz, permisos, flujos comerciales, PR y release.
- Nuevo documento autoritativo: `docs/EXPRESS_CODE_AUDIT_AND_FOUR_APP_PLAN_20261014.md`, con inventario de archivos, **qué se conserva, qué ya se retiró, qué se pretende extraer**, cuatro apps/los cinco recorridos, orden seguro de migración, riesgos y condiciones de borrado.
- Se reconcilia documentación de PR #235 **ya fusionada**, #230 fusionada; #236, #233, #232, #234, #228 y #222 pendientes.
- Registro correcto candidato Android `1.6.1+140`: SHA `61a83ae`, QA GitHub run `38524874786`, APK/AAB firmados. **No** registrar como Play publicado ni certificado físicamente.
- Se advierte que README, START_HERE y handoffs históricos nombran versiones o arquitecturas superadas; el nuevo documento se lee antes.
- Sin cambios en `lib/`, `web/`, `supabase/`, configuraciones, producción, servicios por zona, firmas, Play o datos. Las PR documentales se deberán integrar por separado sin perder cambios funcionales simultáneos.

## 2026-10-14 · Separación controlada de reparto comercial del conductor principal (rama QA, NO desplegado)
- Decisión corregida: mantener en Express principal cliente Taxi, Envíos y compras/restaurantes; conductor Taxi y Envíos. Solamente las **nuevas ofertas de reparto de pedidos de comercios** pasarán a Express_Repartidor.
- Se añade filtro explícito de servicios permitidos `ride/parcel` en el modo conductor, se omiten solicitudes con `marketplace_order_id` de la cola de nuevas ofertas y del popup, y se oculta el permiso `market` de las solicitudes del conductor principal.
- Los pedidos del cliente, el checkout, el flujo comercial y el soporte de lectura de servicios activos permanecen iguales; el backend, zonas, permisos persistidos, push y Producción no se modifican.
- Rama: `refactor/primary-driver-taxi-parcel-only-20261014`; respaldo: `backup/pre-driver-market-extraction-20261014`. Tests nuevos: `test/driver_work_scope_test.dart`.
- Faltan pruebas Flutter/CI y separación de tokens push/backend por aplicación antes de mover el reparto comercial y publicar. Documento: `docs/PRIMARY_DRIVER_MARKET_SPLIT_2026-10-14.md`.

## 2026-10-14 · Candidato Call Kit Web separado de Android para Taxi y Envíos (NO desplegar sin E2E)
- Captura y errores reales de Chrome mostraron `ReferenceError: ZegoFlutterEngine is not defined` cuando el pasajero pulsaba «Llamar», tanto en Taxi como en Envíos. El paquete `zego_uikit_prebuilt_call: 4.24.4` soporta Android/iOS, no Flutter Web; cargar únicamente el puente JS de Flutter es insuficiente.
- Este candidato integra el SDK oficial `@zegocloud/zego-uikit-prebuilt` + `zego-zim-web` exclusivamente en navegador, con librerías cargadas a demanda y adaptador Dart condicional. Android/iOS conservan su ruta, invitación y tokens sin cambios.
- Usa `Token04` firmado por el Edge `zego-call` en Supabase, nunca el ServerSecret en cliente ni token de prueba. El servidor sigue comprobando que el viaje esté activo, sea de Producción/Preview correctamente y que el usuario sea participante antes de generar la invitación.
- Una sesión Web puede recibir invitaciones al iniciar sesión, y al pulsar llamar envía una invitación de voz a `peerUserID` del servidor. Números telefónicos ocultos. Etiquetas técnicas se ocultan del cliente. No afecta precios ni permisos ni rutas.
- **Sin certificar ni fusionar:** documentar y verificar carga de SDK en móviles Chrome, Web↔Web, Web↔Android, micrófono, voz bilateral, aceptación/rechazo, cancelación, expiración y silencio si no hay permiso. Validar CDN/residencia del SDK y compatibilidad de protocolo de invitación entre kits Flutter y Web antes de despliegue.
- Respaldo `backup/before-zego-callkit-web-20261014`; prueba `test/voice_web_sdk_contract_test.dart`. PR #224 se mantiene aparte en borrador, no fusionarlo como solución.

## 2026-10-14 · Reactivación de despacho de Envíos autorizado en Producción
- Diagnóstico SQL de solo lectura: Envíos ya estaba habilitado para pasajeros en Iquique, pero `parcel` y `delivery` tenían `driver_visible=false`. Había conductores aprobados en línea con permiso `parcel` pero **ningún vehículo tenía un grant Moto/Auto/Carga habilitado**; `parcel_driver_can_carry` devuelve falso en ese caso, excluyendo conductores tanto del feed como de notificaciones.
- `admin_set_driver_parcel_vehicle_grant` solo aceptaba Preview. La nueva migración mantiene validación de administrador, entorno/identidad, zona, vehículo activo y capacidad; permite editar permisos por vehículo en Producción de forma **explícita**, sin autoaprobar ningún conductor ni vehículo.
- Se habilita `driver_visible` únicamente en las zonas activas donde Envíos ya estaba encendido para pasajeros. No se habilitan servicios ocultos, no se tocan tarifas, usuarios, grants personales, zonas de Taxi ni otras modalidades.
- Para reactivar ofertas: administrador debe aprobar servicio `parcel` y seleccionar categoría Moto/Auto/Carga acorde a vehículo desde una sola ficha de conductor en Admin Express; las demás garantías (canal, distancia, suscripción, trabajo activo) permanecen intactas.
- Respaldo `backup/before-production-parcel-vehicle-grants-20261014`; ver `test/parcel_production_dispatch_migration_test.dart`.

## 2026-10-14 · Corregir bloqueo 429 tras intentos fallidos de llamada privada
- Evidencia de Producción: un pasajero vio `HTTP 429, code: call_cooldown` al pulsar «Llamar»; registros de `private_voice_calls` mostraron cinco intentos fallidos de Producción y el guard de `zego-call` contaba cualquier fila de los últimos 30 segundos, incluso `failed`.
- Corrección mínima: al preparar llamada se aplica el mismo cooldown de 30 segundos a las llamadas realmente iniciadas o activas, **ignorando únicamente las marcadas `failed`** (las canceladas siguen bajo protección para evitar llamadas repetitivas). Siguen vigentes la verificación de viaje activo, pertenencia al viaje, aislamiento Preview/Producción, privacidad de números, expiración de la llamada, y registros de auditoría.
- Se solicita el token ZEGO antes de insertar fila de llamada. Si el proveedor falla al generar token, no se crea una fila con cooldown.
- El cliente web transforma `call_cooldown` 429 y otros errores minificados en mensajes comprensibles; no presenta la traza técnica ni el nombre de ZEGO.
- Sin modificaciones a credenciales, viajes, PIN, precios, tarifas o SQL. Se mantiene intacto el flujo de llamadas del PR #224, aún pendiente de QA funcional Web/Android.
- Respaldo de código: `backup/before-zego-cooldown-failure-fix-20261014`. Pruebas `test/voice_call_error_message_test.dart` y `test/zego_failed_call_cooldown_source_test.dart`.

## 2026-10-14 · Aterrizaje por número de módulos y paridad Preview
- Pasajero ignora el modo histórico de portada y calcula entrada en base al número de módulos realmente disponibles recibidos desde Supabase: 0 sin servicio; 1 entrada directa; 2–3 página de aterrizaje, sin importar Taxi, Envíos ni Market.
- Migración `20261014004500_zone_passenger_service_preview_consistency.sql`: el contexto v2 comprueba el motor `parcel` y la clave `delivery` antes de mostrar Envíos; v3 sobrepone flags zonales de Preview para Viajes y Envíos en el catálogo de servicios. Previene mostrar como viaje una categoría `parcel` en las tarjetas Taxi. Identidad del entorno determinada por backend, nunca por selector de URL.
- Los módulos guardados anteriormente se alinean a las opciones activas de Producción para impedir que activar Market de forma global revele la portada en otras ciudades. Solo cambia orden/mode/default de aterrizaje, NO servicio comercial, tarifa, conductor ni permisos. Nuevas zonas empiezan solo con entrada Viajes.
- Pruebas: `test/passenger_landing_decision_test.dart`; sin APK ni cambios de identidad.
- Respaldo `backup/before-unified-zone-services-20261014`.

## 2026-10-13 · Copys para usuarios y portada adaptable
- Se eliminó de la portada la advertencia sobre quién habilita servicios en administración. En lugar de instrucciones internas, las pantallas muestran solo información útil y acciones al usuario.
- Textos revisados en pasajero, selección de pago, registro, aprobación y documentación de conductores, autorización de servicios, planes, campeonato, comercio y liquidaciones; eliminadas referencias innecesarias a administrador/panel/Preview/Producción en los mensajes de UI.
- Tarjetas de la portada: ancho completo cuando existe un solo servicio, sin alturas fijas ni truncamiento a dos líneas. Si hay dos o tres servicios permanecen en grilla y crecen con su contenido.
- **Sin cambiar permisos ni habilitaciones**: en la configuración actual de Iquique Producción, `zone_service_catalog.delivery` está desactivado/no visible; Market Producción también está apagado. Por tanto la portada muestra solo Viajes hasta que el propietario autorice activar Envíos en producción. El entorno Preview permanece aislado.
- Respaldo: `backup/before-public-copy-landing-cleanup-20261013`. Prueba de regresión: `test/passenger_landing_public_copy_test.dart`. No hay SQL, APK ni cambios administrativos en esta corrección.

## 2026-10-13 · Landing de Iquique Producción respeta "always" con Taxi único
- Diagnóstico comprobado contra Supabase Producción: `service_zones` para Iquique tiene `passenger_landing_mode='always'`; el único servicio habilitado/visible es `economy` (Viajes/Taxi). Market Producción está desactivado y Envíos está desactivado. El helper Flutter desviaba siempre al Taxi al contar una sola tarjeta, ignorando "always".
- Corrección: `passengerLandingDecision` muestra la portada con un servicio si la configuración es "always"; "auto" con uno y "direct" conservan entrada directa. Con cero servicios sigue la pantalla "No hay servicios".
- No se modificaron configuraciones de Iquique/Trinidad, RPC, SQL, tarifas, permisos ni habilitaciones de Envíos/Market.
- Respaldo: backup/landing-production-always-one-service-20261013; QA: test/passenger_landing_decision_test.dart y Flutter Web.
 
## 2026-10-13 · Botón Volver de Taxi/Envíos vuelve a recibir pulsaciones
- Diagnóstico: el botón en la esquina superior izquierda ya llamaba a `_backFromPassengerSetup`/`_backFromPassengerFlow`, pero el `Positioned.fill` de `SingleChildScrollView` del cotizador se dibujaba después del encabezado en el `Stack`. Su zona transparente capturaba el toque de la flecha (y el botón de GPS).
- Solución puntual: renderizar los dos botones flotantes y el indicador de demanda después de las capas de formulario para recuperar su prioridad de hit testing. Se mantienen absolutamente iguales los estilos, ubicaciones, tarjetas, precios y permisos para Taxi/Envíos.
- Comportamiento: al retroceder durante selección de ruta/precio se descarta la ruta y se regresa al inicio sin crear solicitud; no se cancela un viaje activo de backend. Durante un viaje con conductor confirmado se conserva la protección existente.
- Prueba de regresión: test/passenger_map_back_layer_test.dart valida el orden del Stack. Respaldo `backup/before-passenger-map-back-tap-20261013`. Sin cambios de backend, migraciones, zonas, permisos o APK.

## 2026-10-13 · Corrección solicitada: mismo diseño Taxi/Envíos y lista única del conductor
- Ambas modalidades conservan el mismo orden y los mismos widgets: «Elige tu viaje/envío» → resumen de ruta → tarjeta de servicio/precio editable (editar, – y +) → «Servicios» → «Cuándo · Pago» → «Confirmar viaje/Ingresar detalles».
- En Envíos, Moto / Auto / Carga deja de estar antes del precio y aparece dentro de Servicios usando las mismas tarjetas `_RideServiceSlots` de Taxi. Taxi conserva su catálogo separado.
- El botón Ingresar detalles abre el formulario del paquete y Solicitar envío lo envía. Se conservan la cotización del servidor, datos de remitente y destinatario, categoría parcel_kind, permisos de vehículo del backend y flags por zona y canal.
- En Conductor, Solicitudes activas muestra Taxi, Envíos y Delivery en una lista sin los chips de filtro. Cada fuente sigue limitada por driverApprovedWorkKeys; no cambia despacho, popups ni expiración existente.
- Backup: backup/before-passenger-parcel-driver-unified-20261013. Implementación: fix/taxi-parcel-layout-unified-driver-list-20261013. PR con Flutter analyze, tests y build web antes de publicar. Sin APK Android.

## 2026-10-13 · Estabilidad del mapa (mapa blanco / borroso)
- Diagnóstico: Mapbox en modo automático consume 17.456/200.000 mosaicos (8,7 %); no se observó límite de cuota. El cliente alternaba OSM ↔ Mapbox durante refrescos de cuotas o tras solo 3 errores HTTP, sustituyendo completamente el TileLayer y ocultando mosaicos en carga.
- Mitigación: aplicar la última decisión válida de cuota desde caché antes de la consulta remota, conservar la decisión actual ante fallos temporales, agrupar errores en ventana de 30 segundos y esperar 8 fallas seguidas para el circuito de respaldo; precargar/conservar mosaicos previos durante transiciones de proveedor (AnimatedSwitcher) y mostrar los nuevos sin animación de opacidad.
- Nitidez: imágenes nativas `@2x` de Mapbox en pantallas de alta densidad mediante `{r}`, evitando la simulación Retina y sus peticiones adicionales en OSM.
- Se mantiene la cuota y reglas de Mapbox/OSM, las rutas, límites de navegación y los permisos originales de Taxi/Envíos. Todos los mapas que usan ExpressBaseTileLayer reciben la corrección (pasajero, conductor, localizador y seguimiento).
- Respaldo: `backup/before-map-tile-stability-20261013`. La observación real en teléfonos sigue pendiente de prueba manual Preview.

## 2026-10-13 · Llamadas del envío: conductor elige contacto
- En tarjeta de viaje activo del conductor y lista de servicios, «Llamar» de un paquete abre «¿A quién quieres llamar?».
- «Remitente» usa la llamada privada por Express/ZEGOCLOUD con el pasajero titular de la solicitud; nunca abre marcador telefónico ni muestra su teléfono al conductor.
- «Destinatario» abre el marcador normal del dispositivo (`tel:`) con el número externo cargado al solicitar el paquete; si falta número, la opción queda deshabilitada. No se intenta ZEGO con un contacto no registrado.
- Se permite elegir cualquiera de los dos destinos de llamada mientras el viaje esté asignado/en camino/esperando/en progreso. El cliente conserva su botón de llamada privada al conductor durante esos estados y hasta la finalización.
- Taxi mantiene su llamada privada y PIN sin modificar. No se cambian reglas de backend, despliegues nativos o configuraciones de Producción. Validar con dos usuarios y un teléfono de destinatario en Preview antes de certificar la llamada real.
- Respaldo: `backup/before-parcel-call-options-20261013`.

## 2026-10-13 · Envíos como servicio y demanda numérica
- El selector superior «Taxi | Envíos» desaparece del panel de cotización. Los servicios habilitados por la zona siguen en el carrusel «Servicios», con «Envíos» como una tarjeta adicional solo si el catálogo de la zona devuelve `parcel` habilitado y visible al pasajero.
- Seleccionar «Envíos» activa automáticamente los mismos dos paneles existentes (tarifa → detalles → solicitar). Seleccionar cualquier servicio de pasajeros desactiva Envíos y vuelve al flujo Taxi, sin recargar la pantalla ni crear otro flujo. La categoría/vehículo subyacente se conserva para la cotización y despacho autorizados; no se inventan vehículos ni tarifas.
- En el panel de oferta, Envíos muestra icono de paquete y «Paquete · duración» en lugar de contar pasajeros. Pago y horario se mantienen al cambiar de categoría.
- El chip visual muestra el multiplicador de demanda realmente recibido en la cotización, sin calcular porcentajes: 1.5 → «Demanda 1.5»; 2 → «Demanda 2»; 1 → «Demanda». Colores por nivel se conservan; la tarifa real/backend no se altera.
- Nuevo test unitario de habilitación de Envíos y formato de demanda. Respaldo `backup/before-unified-service-cards-demand-label-20261013`. Sin cambio de backend, flag de zona ni PIN Taxi. Validación Flutter QA + despliegue Web obligatorios.

## 2026-10-13 · Detalles de Envíos: solo formulario + captura de fotos con cámara
- En panel 2 se ocultan «En acceso/En puerta», «Lugar de recogida/entrega», direcciones, botón Cambiar y parada deshabilitada; quedan la cabecera, datos del paquete (remitente/destinatario/descripcion/fotos, plegables) y «Solicitar envío».
- El origen/destino siguen siendo los elegidos en el mapa y enviados por el mismo motor de rutas, sin nuevas pantallas ni alterar tarifas y pedido.
- El botón cambia a «Tomar foto del paquete (n/4)» y abre directamente la cámara trasera mediante `ImageSource.camera`, una foto por vez, hasta cuatro. Sin selector múltiple ni galería.
- Se elimina el prefijo «Recogida: En acceso» de `packageDetails`; solo se envían instrucciones escritas. Taxi/PIN permanece intacto. Sin nueva migración, sin habilitación de Producción. QA Flutter y despliegue Web obligatorios.
- Respaldo `backup/before-parcel-details-only-20261013`.

## 2026-10-13 · Envíos: exactamente dos paneles siguiendo capturas 103595–103597
- Panel 1 (el mismo selector de tarifa de Taxi, dentro del mismo mapa): servicio, precio, forma de pago y «Ahora/Programar». En Envíos el CTA cambia de «Solicitar envío» a **«Ingresar detalles»**, sin crear solicitudes.
- Panel 2 (reemplaza visualmente al primero, dentro del mismo bottom sheet): «Detalles de la solicitud», selector «En acceso/En puerta», direcciones de recogida/entrega, remitente y destinatario plegables, descripción y fotos opcionales, acción **«Solicitar envío»**. Volver retorna al panel 1 sin perder los campos ni la tarifa.
- La selección del lugar de recogida se incorpora a `packageDetails` al ejecutar la misma RPC de solicitud de Envíos. Se preservan autorización del conductor, tarifa del servidor, aislamiento Preview/Producción, contactos privados, aceptación de ofertas y PIN de Taxi.
- Paradas múltiples requieren cotización/ruteo y persistencia en backend; se indica que no están disponibles, sin simular una parada que jamás llegue al conductor. No hay cambio de backend ni activación de un servicio de Producción.
- La tarjeta conserva altura intrínseca; en pantallas pequeñas el scroll existente mueve la pantalla completa, sin fijar la altura interna.
- Respaldo: `backup/before-two-panel-parcel-20261013`. QA: analizar Flutter/Android compartido, tests, compilación Web, hacer smoke real desde cuenta Preview Iquique en la web canónica, confirmar que Taxi sigue igual. Ningún APK.
 
## 2026-10-13 · Corrección tras video 103590.mp4: ningún flujo ni paso extra en Envíos
- Se retiran la tarjeta independiente «Entrega con repartidor», «Paso 1/4», «Guardar y continuar» y el nuevo botón de avance introducidos por error.
- Envíos reutiliza el mismo selector de servicio, tarifa, oferta y confirmación de recogida que Taxi. Se conserva «Solicitar envío» en la tarjeta original; no se crea pantalla/ruta/solicitud adicional.
- Solo dentro de «Datos del paquete», los contactos de remitente y destinatario y las fotos/descripción opcionales se muestran como secciones plegables: una se edita a la vez; nombres completados aparecen como resumen y pueden reabrirse sin perder valores.
- Se mantiene la altura por contenido y el mapa visible mientras el espacio lo permita; Taxi/PIN sin modificaciones, no se cambian permisos/activación de servicios ni datos de Producción.
- Respaldo: backup/before-parcel-inline-form-repair-20261013. QA: verificar mismos puntos de ruta y botón final de Taxi, modo Envíos y regreso a Taxi, inputs/teclado en móvil, y crear oferta real solo en Preview antes de validar funcionalmente.

## 2026-10-13 · Envíos: formulario compacto y progresivo (referencia video 103565.mp4)
- En el selector de Envíos se sustituye la ficha larga con todos los campos por una tarjeta que crece solo al tamaño de cada paso: ruta → remitente → destinatario → detalles opcionales → precio/solicitud.
- Al pasar de etapa los campos completados dejan de ocupar espacio, pero se conservan en sus controladores originales y pueden editarse mediante «Ver anteriores».
- Descripción y hasta cuatro fotos permanecen opcionales y plegadas. La cotización real del servidor y el método de pago aparecen al confirmar precio, sin enviar una solicitud con cotización pendiente.
- Se mantiene visible el mapa; sin altura fija ni scroll vertical interno de tarjeta. El scroll de la pantalla completa ya existente sirve solo para teléfonos pequeños/teclado.
- El código de Taxi y su PIN no se modificaron. No se cambia ningún switch comercial ni los datos Preview/Producción.
- QA: comprobar envío en Iquique Preview en Android Chrome (con/sin teclado), volver a editar remitente/destinatario, fotos opcionales, tarifa, oferta, navegación Taxi↔Envíos y distancia con backend; CI Flutter y publicación Web oficial antes de aprobar.

## 2026-10-13 · Driver KYC + unified parcel request/offer QA
- Shared code path for production and preview; same canonical Express Web. Taxi implementation unchanged.
- Repair empty driver country by deriving it from assigned zone through a versioned trigger. Existing Preview Iquique profile with null country was corrected; no user/driver approvals changed.
- Driver manual identity form can recover already-stored front/back/selfie when previous RPC rejected the final save; user must confirm document number and resubmit. Documents are never automatically approved.
- Parcel requests now require pickup/destination map points, sender/recipient contacts; optional four private photos; zone quote from server, no local default amount, and passenger selection of an actual driver offer.
- Taxi map/request popup is reused for parcel and market, with category naming and same visible 30-second countdown; existing market paid order price cannot be changed by driver.
- New SQL migrations: driver country normalization, securely scoped courier offer creation/customer acceptance, courier request metadata and private photographic evidence.
- QA required: compare incoming Taxi/Envíos/Delivery cards pixel-wise, validate Preview and Production isolation, simulate offer expiry, driver service permissions, customer acceptance, KYC review and ensure no accidental production service activation.
- Release pending CI and final production smoke checks.

## 2026-10-13 · Retiro completo del SDK AdMob (Web y próxima APK oficial)

- Por instrucción expresa del propietario, **se retira** `google_mobile_ads` de `pubspec.yaml`, el cargador del inicio móvil, los dos contenedores publicitarios de pasajero (pantalla principal y durante viaje) y los archivos de política/widgets publicitarios.
- Eliminada la inyección de App ID y Ad Unit ID de AdMob desde el workflow de Android y del manifiesto; retirado `web/app-ads.txt` y su publicación.
- Agregados guardas de regresión y controles sobre el APK resultante: fallan si `google_mobile_ads` vuelve al árbol de plugins, si aparece el permiso `com.google.android.gms.permission.AD_ID` o si persiste `com.google.android.gms.ads.APPLICATION_ID`. El manifiesto Android usa una directiva de eliminación del permiso `AD_ID` de bibliotecas transitivas.
- **Confirmación Supabase:** seis flags `ads_passenger_*` en `app_settings` quedaron en `false` para Preview y Producción. Las columnas y migraciones históricas se conservan para compatibilidad/rollback, no activan anuncios.
- Sin cambios en promociones propias de Express/Market, viajes, comisiones o servicios existentes. **No APK creada ni publicación en Google Play:** primero QA y despliegue Web oficial; revisar AAB/APK firmado más adelante y después actualizar la declaración de anuncios en Play Console si corresponde.

## 2026-10-12 · Campeonato Express solo para conductores elegibles; QA Web primero

- Corrección de UI: la opción de Campeonato Express se elimina del menú de Pasajero.
- Menú y perfil del Conductor: la opción solo se muestra cuando el servidor devuelve `available=true` para un conductor aprobado, en la zona con campeonato activo, fechas vigentes y canal de la cuenta. Ante fallos del RPC, se oculta.
- No cambian los rankings ni los premios, las tarifas, los viajes, los datos reales, los permisos de otros módulos ni el package Android.
- Secuencia autorizada: Flutter CI → integrar el cambio → desplegar a **https://expressviajes.online/** → propietario verifica Web con cuenta Preview. **No compilar APK/AAB ni publicar Google Play** hasta aprobación posterior o necesidad explícita de prueba nativa.
- Regla institucional `AGENTS.md`: la frase «despliega para probar» sobre Pasajero/Conductor significa despliegue a Express Web canónico, nunca otro sitio o APK Preview.

## 2026-10-12 · Campeonato Express web

- Nueva página de conductor desde Mi perfil con Inicio, Top 10 y Premios; ranking real de viajes completados por zona/servicio y período.
- Administración de campañas, fechas, duración, premio 1/2/3, estado y reglas en Adminexpress.
- RPCs seguros, entorno fijo por cuenta y tabla con RLS; sin pagos automáticos ni cambios en Android.
- Respaldo: `backup/before-express-driver-championship-20261012`.
- Guía: `docs/CAMPEONATO_EXPRESS_20261012.md`.

## 2026-10-12 · Aumentos rápidos del conductor por ciudad y servicio

- Tres botones de contraoferta configurables en Adminexpress → Tarifas por zona, con regla general de ciudad y sobreescritura por servicio.
- Predeterminados CLP: +250/+500/+750; BOB: +1/+2/+3. La misma consulta del conductor incorpora incrementos de cada solicitud mediante RPC v4; no hay sondeo adicional.
- Mantiene importes persistidos, redondeo por solicitud, límites BOB, aislamiento Preview/Producción y permiso superadmin.
- Backup: `backup/before-driver-quick-offers-by-zone-service-20261012`.
- QA y liberación: `docs/DRIVER_QUICK_OFFER_STEPS_2026-10-12.md`.

## 2026-10-12 · Redondeo real de tarifas por moneda (rama en QA)

- Nueva política por moneda y canal (centavos / 0,50 / entero), sin modificar tarifas históricas.
- Cotizaciones y persistencia autoritativas para solicitudes, ofertas, viajes y entregas; ingresos brutos usan los valores almacenados.
- Selector en Adminexpress → Tarifas por zona; Preview y Producción usan la misma web, con configuración aislada.
- Respaldo: `backup/before-currency-rounding-20261012`. Rama: `feat/currency-fare-rounding-20261012`.
- **Pendiente:** migración Supabase, CI, QA funcional en cuentas Preview y deploy real. No afirmar publicado hasta verificaciones.
- Guía: `docs/CURRENCY_FARE_ROUNDING_2026-10-12.md`.

## 2026-10-12 — Bloque conductor: vehículo, foto real, vencimientos, GPS y demanda

- Rama de trabajo/PR #173, respaldo previo confirmado. El módulo se desarrolla y prueba en una sola web; no se ha publicado APK.
- Se exige elección explícita del tipo de vehículo habilitado por zona, sin inferirlo silenciosamente del servicio. Las preferencias de servicio se sincronizan en el mismo guardado mediante el RPC v2 `update_my_driver_vehicle_services_for_review` (migración `20261012063000`); se conserva el RPC anterior para Android.
- Retrato privado autorizado del conductor solamente durante oferta/viaje activos de su pasajero (Supabase Storage, URL firmada por 5 min, sin abrir el bucket público; revoca acceso histórico tras finalizar, migración `20261012062500`).
- Fecha de vencimiento en documentos aplicables, botón de renovación explícita para documentos próximos a vencer o antiguos sin fecha, exigencia de nuevas fotografías y revisión, indicadores de 30 días y barrido cada 10 minutos de avisos/bloqueo (migración `20261012062700`). Barrera de bloqueo activada solo para `preview` y desactivada para `production` hasta QA; fechas obligatorias configurables y apagadas por defecto para compatibilidad Android.
- GPS: conductor sigue posición en movimiento y recentra manualmente; cámara inicial encuadra límites de zona. Pasajero tiene mapa principal de seguimiento sin arrastre y selector de puntos separado.
- Se reemplaza «Conductor ↔» por cápsula diaria de total **bruto** de viajes y entregas completados, con opción de ocultar. Una única consulta agregada y aislada por cuenta/entorno (migración `20261012061500`) evita descargar historiales completos y distingue monedas; no son ganancias netas tras comisiones.
- Mapa de calor calculado en una consulta de backend agregada y aislada de canal/zona cada ~90s, solo con solicitudes y multiplicadores reales. Preview actualmente máximo x1,5; Producción no tiene demanda dinámica activada.
- Pruebas de compatibilidad de vencimiento añadidas a `test/driver_registration_gate_test.dart`. Detalles, limitaciones y QA: `docs/DRIVER_OPERATIONS_EXPIRY_HEAT_2026-10-12.md`.

---

## 2026-10-12 · Reparación QA Web: identidad, licencia y registro pendiente

- Causa reproducida en SQL: `update_my_driver_documents_for_review` rechazaba el envío aislado del carné cuando todavía faltaba completar la licencia u otros documentos obligatorios. Migración `20261012031200_driver_identity_independent_submission.sql`: permite **solo un documento de identidad válido por solicitud** sin exigir documentos adicionales; preserva autenticación, país/zona, propiedad de archivos y las validaciones completas de los demás documentos.
- La captura de identidad usa el país del perfil/zona del conductor, no «Bolivia» fijo. El encabezado es únicamente `Verificación Express`; se conserva «Número de documento».
- `Perfil → Solicitud de conductor en revisión` abre `Vehículo y documentos` para el registro enviado sin activar modo conductor. La pantalla informa «Tus documentos siguen en revisión» y permite consultar cada evidencia.
- Los indicadores de frente/reverso/selfie de documentos adicionales respetan `driver_documents.review_parts[slot]`: verde ✓ solo aprobado, rojo ✕ rechazado, naranja pendiente/por guardar, ausencia sin marca. El frente aprobado no se reenvía si se rechaza el reverso. Caso SQL Preview verificado: licencia con frente aprobado y reverso rechazado «mala foto».
- Alcance Flutter Web único. **No APK/AAB**. Respaldo `backup/before-driver-doc-qa-fixes-20261012`; rama `fix/driver-doc-qa-fixes-20261012`. Validación CI y QA real de usuario Preview obligatorios antes de certificar.
- No cambia el aislamiento de datos Preview/Producción: permanece por cuenta y runtime. La función SQL compartida afecta solo la ruta de identidad aislada; otras solicitudes siguen exigiendo los documentos de la zona.

---

## 2026-10-11 — Migración de licencia aplicada; panel aún en QA

**Estado actualizado 2026-10-11:** el propietario autorizó aplicar la migración de licencia al Supabase compartido. Se ejecutó correctamente mediante Supabase y quedó registrada como versión `20261012021954`, nombre `driver_license_individual_evidence_review`. La función `admin_driver_license_review_part` y el trigger `trg_driver_license_part_states` existen; `anon` no tiene ejecución. La licencia existente de Producción mantiene estado `verified`. **No hay licencias de Preview registradas para QA E2E; la UI aún no está fusionada ni desplegada.** Conservar las ramas PR en borrador y exigir validación Preview antes de publicar la interfaz. La migración compartida es aditiva, no equivale a aprobación del flujo ni a publicación web.

---

## 2026-10-11 — Propuesta QA: estado por foto de licencia y auditoría de actualización

- Migración versionada (NO aplicada) `20261012021954_driver_license_individual_evidence_review.sql`: revisión independiente de frente/reverso con seguridad de canal y versión, y disparo de notificaciones de estado.
- El admin deberá utilizar `admin_driver_license_review_part`, sin afectar las 4 fotografías de identidad. UI en rama de `Adminexpress`; no instalar en Producción sin QA Preview.
- Auditoría de actualizaciones: gate Android `latest_app_release` y banner Web `version.json` ya integrados; cero Android published actualmente, por lo que no habrá aviso Android hasta release certificada publicada.
- Respaldo `backup/before-license-photo-review-rpc-20261011`; rama `fix/license-photo-review-rpc-20261011`. Detalles: `docs/DRIVER_LICENSE_UPDATE_AUDIT_2026-10-11.md`.

---

## 2026-10-11 · Revisión de conductor: carné, foto de perfil y modo oscuro (rama QA)

- Se separó **Foto de perfil** de la captura de frente/reverso/selfie del carné. La sección de foto ofrece su propia selección de cámara/galería y acción «Guardar foto de perfil» usando el RPC existente `update_my_driver_profile_photo_for_review`.
- El flujo de carné en **edición individual** ahora envía el resultado de la captura al RPC existente `update_my_driver_documents_for_review` y cierra la pantalla únicamente tras éxito. Antes solo actualizaba campos locales sin guardarlos. En registro inicial permanece la presentación conjunta del onboarding.
- La pantalla de corrección intenta recuperar el documento manual de la propia cuenta desde `my_driver_onboarding_state` si el RPC de estado manual no devuelve `document_id`; nunca activa reemplazos de partes aprobadas o pendientes.
- Se ajustaron colores de tarjetas, mensajes y estados de documentos para utilizar el tema activo, especialmente en modo oscuro.
- Código afectado: `lib/driver_setup.dart` y `lib/driver_kyc_correction_page.dart`. No se cambió Supabase, esquema, datos, RLS, workflows ni Android.
- Entorno: **rama QA / PR pendiente**. Ni Web Producción ni Google Play se han publicado. Por verificar: Flutter analyze/test y flujo E2E con cuenta QA (carné existente parcialmente aprobado, selfie rechazada, foto ausente y tema oscuro).
- Respaldo: `backup/before-docs-profile-darkmode-20261011`. Rama: `fix/driver-docs-profile-darkmode-20261011`. Procedimiento: PR -> Express Single App Web First QA -> Web tras validación, sin generar Android.
- Riesgo conocido: el RPC existente de guardar documentos valida requisitos adicionales obligatorios; si esos faltan, puede rechazar una carga aislada de identidad y debe revisarse sin relajar la validación del backend.

---

## 2026-10-11 · Corrección individual de documentos del conductor

- La revisión manual de identidad conserva estados independientes para frente del carné, reverso, fotografía facial y foto de perfil.
- Rechazar una sola fotografía ya no invalida ni obliga a recargar las fotografías aprobadas.
- La pantalla **Vehículo y documentos** muestra exactamente qué evidencia está aprobada, pendiente o rechazada y el motivo.
- La pantalla de corrección permite volver a cargar únicamente las evidencias rechazadas, incluida la foto de perfil.
- El popup para ponerse en línea muestra el requisito exacto pendiente/rechazado en vez del mensaje genérico de identidad.
- Los documentos adicionales (por ejemplo licencia) aprobados quedan bloqueados en solo lectura y no vuelven a `pending` al corregir otro documento.
- `update_my_driver_documents_for_review` acepta correcciones parciales y conserva registros verificados sin cambios.
- `driver_auto_approve_if_complete` también valida el estado individual de las evidencias antes de aprobar al conductor.
- Migración: `20261011213000_individual_driver_document_review.sql`.
- Android no se publica con este cambio hasta autorización del propietario; la validación se realiza primero en web.

---

## 2026-10-11 · Corregir bloqueo de suscripción opcional por zona

- **Causa confirmada:** la app del conductor consideraba `subscription.usable=false` como bloqueo obligatorio aunque la zona tuviera `enforce_access=false`.
- **Iquique verificado en backend:** `feature enabled=true` y `enforce_access=false`; por tanto se pueden mostrar planes sin exigir uno para ponerse en línea.
- `driverRegistrationMissingItems` ahora recibe por separado `subscriptionUsable` y `subscriptionRequired`.
- Solo se agrega “Suscripción: activa un plan…” cuando `enforce_access=true` **y** no existe plan usable.
- El popup “Completa tu registro” ya no afirma que siempre se necesita una suscripción activa; muestra únicamente los requisitos realmente pendientes.
- El backend ya estaba correcto: `driver_subscription_allows_dispatch` permite trabajar cuando `enforce_access=false`; no se modificó esa regla.
- Se añadieron pruebas para zona con suscripción opcional, zona con suscripción obligatoria y errores de onboarding no relacionados.
- Rama de corrección: `fix/subscription-enforce-zone-20261011`.

---

## 2026-10-11 · Compartir viaje con enlace seguro de seguimiento en vivo

- **Estado: LIVE Web.** Backend aplicado y verificado en `zgpijrznvaskgcmauwxx`; PR #165 fusionada a `main` y producción Web desplegada desde `87690395cda4e7a3d8de49bb142ff7e905c60b55`.
- El botón **Compartir** del viaje activo deja de enviar solo datos estáticos: crea un enlace temporal `https://expressviajes.online/?trip_share=<token>` y lo incluye en WhatsApp; si WhatsApp no abre, copia el mensaje con el enlace.
- El token público usa 32 bytes aleatorios y la base conserva únicamente SHA-256. La creación exige pasajero autenticado, propiedad del viaje, `runtime_channel` autorizado y `share_trip_enabled=true`.
- Se agrega `trip_share_links` con RLS y sin acceso directo para `anon` / `authenticated`; el lector público usa únicamente el RPC mínimo `get_shared_trip(token)`.
- Hardening adicional aplicado: los RPC de `public` quedaron `SECURITY INVOKER`; el código `SECURITY DEFINER` se movió al esquema no expuesto `trip_share_private`. Advisors ya no reportan los RPC de trip-share como `SECURITY DEFINER` públicos.
- La página pública no exige login y muestra solo estado, conductor, vehículo/patente, origen/destino y ubicación viva del conductor. No expone pasajero, teléfonos, PIN, tarifa, pagos, billetera ni IDs internos.
- El enlace deja de entregar ubicación al completar/cancelar el viaje, al revocarse o al vencer (TTL máximo 12 h).
- Preview y Producción comparten la implementación pero conservan aislamiento por `channel`; crear un link valida `ensure_current_runtime_access`.
- Archivos principales: `lib/public_trip_share_page.dart`, `lib/video_style_home.dart`, `lib/services/express_service.dart`, `lib/web_main.dart`, `supabase/migrations/20261011221500_trip_share_live_links.sql`, `supabase/migrations/20261011222500_trip_share_rpc_security_hardening.sql`, `docs/TRIP_SHARE_LIVE_LINK.md`.
- Backend verificado: RLS activo; `anon`/`authenticated` no pueden leer `trip_share_links`; `anon` no puede crear links; `authenticated` sí puede invocar el creador; `anon` sí puede consultar el lector tokenizado; token inválido devuelve estado genérico `invalid`.
- Advisors: solo queda el INFO `rls_enabled_no_policy` para `trip_share_links`, intencional al no conceder acceso directo. Los índices aparecen como `unused` mientras no existan links, esperado con tabla recién creada.
- QA automático cerrado: PR Web First QA verde; workflow `38179612866` completó build y deploy GitHub Pages en `success`; artifact `github-pages` `11716433767` corresponde al mismo SHA. Pendiente únicamente comprobación operativa manual con un viaje activo y luego terminado/cancelado.

---

## 2026-10-11 · Candidato Android: contrato del pie de versión

- `.github/workflows/build-android.yml`: el paso «Contrato de release» buscaba el texto antiguo del pie de Perfil (`· $channel`) y bloqueaba el build 139 (run 38102693575). Ahora busca el texto vigente: sufijo ` · Preview` solo en cuentas de prueba y `Versión ${info.version} (${info.buildNumber})$suffix`.
- Sin cambios en la app ni en Supabase. El pie de Perfil no cambia.

## 2026-10-10 · Textos en español (herramientas de prueba y delivery)

- `lib/preview_tools.dart`: etiquetas de estado del viaje en español.
- `lib/express_delivery_v2_page.dart`: «Info» pasa a «Información».
- Sin cambios de lógica.
## 2026-10-10 · Web: canal al recargar, billetera sin saldo falso y pie de versión

- **Canal:** la web resuelve el canal de la cuenta antes de montar la app, también al recargar con sesión. Antes quedaba en Producción y las cuentas de prueba recibían errores de billetera.
- **Cierre de sesión web:** vuelve al canal compilado.
- **Billetera y pagos:** una respuesta inválida muestra error (no saldo 0 ni «Sin movimientos»).
- **Pie de Perfil:** «Preview» solo en cuentas de prueba; en producción solo la versión.
- Sin cambios de backend, RPC ni migraciones.
## 2026-10-10 · Conductor: no conectarse sin registro completo

- Al pulsar «En línea», la app revisa identidad verificada, vehículo completo, documentos obligatorios y suscripción activa. Si falta algo, muestra «Completa tu registro» con la lista; no conecta.
- Si la revisión falla, no conecta y muestra un aviso para reintentar (fail closed).
- Solo cliente: la regla de aprobación en el servidor queda pendiente de autorización (QA primero).

---

## 2026-10-10 · Reparaciones de la auditoría QA web (sin backend)

- **Etiqueta de versión** (`lib/web_main.dart`): se mueve arriba al centro; antes tapaba la pestaña «Perfil» de la barra inferior.
- **Conductor:** «Offline» pasa a «Fuera de línea» (`lib/video_style_home.dart`).
- **Notificaciones:** el texto ya no dice «se administran desde Android»; sirve también para web e iPhone.
- **Editar perfil:** el texto de ayuda puede ocupar hasta 3 líneas y ya no se corta.
- **Historial:** no se muestran coordenadas en las direcciones; una ubicación genérica muestra solo «Origen» o «Destino».
- **Pendiente, no tocado:** contadores de Perfil frente a Historial/Centro Express (depende del contexto de país), calificación del pasajero, periodo por defecto «Hoy», estado del conductor sin documentos, billetera y backend de la web pública. Requieren decisión.
- Sin migraciones ni cambios de backend.

---

## 2026-10-10 · Pasajero: sin flecha sobre ofertas y «Viajes programados» separado

- **Ofertas:** se quita la flecha atrás superpuesta sobre «Cancelar solicitud» cuando llegan ofertas (`lib/video_style_home.dart`). «Cancelar solicitud» no cambia.
- **Menú del pasajero:** «Viajes programados» ya no abre el mismo historial que «Mis servicios». Usa el nuevo callback `onScheduledTrips` y abre el historial con el filtro «Programados». Se oculta cuando `scheduled_rides_enabled == false`.
- **Historial (`ExpressHistoryPage`):** nuevo parámetro `initialFilter` (por defecto `'all'`) y chip «Programados» solo para pasajero. `_load` ahora incluye solicitudes programadas pendientes (`scheduled_for` no nulo), además de las canceladas, dentro del periodo elegido. El filtro se decide con `historyFilterMatches`.
- **Vista Programados:** no depende del periodo (Hoy/Semana/Mes), que se oculta en esa vista; muestra todas las solicitudes programadas del pasajero.
- **Limitación conocida:** un viaje programado con conductor asignado y aún no finalizado no aparece en «Programados» hasta que termina.
- **Desvío de la spec:** el chip «Programados» no lleva icono (el widget de chip no tiene parámetro de icono); el icono `Icons.event_outlined` sí aparece en el ítem del menú.
- **Contador:** «Programados (N)» muestra el número solo dentro de esa vista, que carga sin periodo; fuera de ella el chip dice «Programados» sin cifra, para no mostrar un conteo incompleto.
- **Reinicio del filtro:** cada toque en «Mis servicios» o «Viajes programados» reinicia el historial con una clave nueva, así que siempre abre en el filtro pedido.
- **Limpieza:** se eliminan `_CustomerActivity`, `_ActivityFilterChip` y `_ActivityBundle` de `lib/connected_experience.dart`, que no tenían uso.
- **Pruebas:** `test/passenger_history_scheduled_filter_test.dart`. `flutter analyze lib`: 0 errores. `flutter test`: 57 pruebas pasan.
- **Sin backend:** no hay migraciones, RPC nuevas, Edge Functions ni cambios en Producción.
- Spec: `docs/specs/SPEC-2026-10-10-passenger-offer-back-and-scheduled-menu.md` (copiada desde `claude/express-admin-audit-cp07ml`).

---

## 2026-10-09 — Auditoría automática de diffs para todas las PR (sin despliegue)

- Se crea `release-change-inventory.yml`: se ejecuta en cada Pull Request a `main`, sin filtrar por carpetas, y adjunta el inventario de archivos con hashes.
- `release_change_manifest.py` valida que el checkout probado sea la fusión exacta del SHA base + SHA cabeza indicados por GitHub; rechaza identidades inconsistentes.
- Se incluyen pruebas unitarias sin red. El workflow de rutas mantiene su guardia de migraciones sin duplicar la generación de inventarios.
- Documentación autoritativa: `docs/EXPRESS_PREVIEW_TO_PRODUCTION_MERGE_CONTRACT_2026-10-09.md`.
- Este cambio vive solo en PR #142 como borrador; **no** altera `main`, Supabase, APK/AAB, Play Store, pagos ni datos reales.

---

## 2026-10-09 — Guard CI de migraciones conservador (EN PR, SIN DESPLEGAR)

- Rama: `ci/preview-production-migration-safety-20261009`. Cambio de proceso únicamente: `docs/ci/guard_migration_safety.py` y workflow `account-runtime-routing-validate.yml`.
- Compara migraciones SQL contra el SHA base del PR. Impide editar/borrar migraciones anteriores o introducir directamente `DROP TABLE`, `DROP COLUMN`, `TRUNCATE`, desactivar RLS o cambiar tipos de columna sin ruta específica de revisión.
- Se ejecuta en GitHub Actions sobre código del PR; **no aplica SQL, no despliega Edge Functions, no modifica Producción/Preview ni publica APK/AAB**.
- Es un validador sintáctico conservador, **no** una prueba de compatibilidad, seguridad RLS ni aislamiento QA. Requiere revisión humana y pruebas reales antes de migraciones delicadas.
- El aislamiento de zona/cobertura Preview que falta se rastrea en issue #141; no está corregido en esta rama.

---

> **Express 2026-10-09 — actualización automática de estados de registro de conductor (en PR, NO en Producción):** Perfil, documentos/vehículo, correcciones de identidad y onboarding observan exclusivamente el `driver_profiles` del propio conductor y las notificaciones de revisión mediante Supabase Realtime, sin requerir que el conductor cierre o reinicie la APK. Debounce 450 ms y comparación de firma de aprobación/zona/estado excluyen GPS, rumbo y `updated_at` para no disparar recargas durante tracking. Al reconectar Realtime después de una pérdida de red se reconcilia automáticamente con Supabase sin exigir pulsar Actualizar. Las pantallas visibles de documentación usan respaldo cada 60 segundos, solo en primer plano, y todas actualizan al reanudar la app. La edición de formulario mantiene los datos sin guardar. Sin migraciones ni cambios de Producción; validar con dos dispositivos y admin antes del merge. Corresponde al `test/driver_registration_status_watcher_test.dart`.

## 2026-10-08 · Encabezados centrados y notificaciones con logo oficial de Express

- **Inicio de pasajero:** el título «¿A dónde vas?» ahora está centrado; el saludo, las instrucciones, el buscador y las tarjetas permanecen alineados según su jerarquía.
- **Elección del viaje:** el título «Elige tu viaje» y el indicador de zona/moneda están centrados de verdad, con espacio para «Cambiar» incluso en teléfonos estrechos. También se ajustó el selector alternativo antiguo para evitar inconsistencia.
- **Push Android:** la notificación muestra el PNG oficial de Express como imagen grande y un pequeño ícono blanco monocromático que representa la marca; FCM en segundo plano usa la misma silueta de marca. La normativa Android impide mostrar colores en el pequeño ícono de la barra de estado. Ambos recursos se generan a partir del branding restaurado/verificado.
- **Push Web/PWA:** se abandona el ícono genérico de Flutter y se referencia el mismo PNG oficial incluido en el bundle `build/web/assets/assets/branding/express_app_icon.png`.
- **CI:** validación de títulos, recursos nativos y existencia del PNG del service worker publicado en GitHub Pages; Android valida el recurso empaquetado dentro de APK/AAB.
- **Versionado Play:** mantener el contador registrado (build 137 publicado, siguiente 138 solo si aún no se ha cargado a Play). No promueve ni publica builds anteriores automáticamente.
- **Respaldo:** `backup/pre-final-brand-headings-android-20261008`. Reprobar Web, revisar alertas reales y compilar APK/AAB **del mismo SHA**.

---

## 2026-10-08 · Últimos ajustes UX pasajero/conductor (QA web primero)

- **Pasajero:** títulos principales `Elige el destino` y `Confirma tu ruta` centrados; instrucciones, direcciones, descripciones y `¿A dónde vas?` permanecen en el diseño de lectura original.
- **Conductor:** la barra inferior Inicio/Historial/Ganancias/Billetera/Perfil se oculta **por completo** desde la recepción de una oferta emergente, durante la espera de aceptación y a lo largo de un viaje o entrega activa; se restablece después de rechazar, expirar, cancelar o finalizar. `_DriverShell` no reserva 72 px de barra invisible.
- La protección se deriva exclusivamente de estados locales/autoritativos de oferta, espera, viaje y delivery. La oferta no cambia de estado por este ajuste; no se modifica FCM ni el backend.
- **Popups:** rediseñados con un componente de diálogo profesional `ExpressJourneyDialog` de ancho limitado, scroll para accesibilidad, iconos, jerarquía de texto y botones claros. Se aplica al vencimiento de búsqueda y al cobro/confirmación de finalización del viaje; las acciones de negocio y el contador de 30 segundos conservan su lógica.
- **Radar:** mientras se está buscando conductor o publicando solicitud, el panel inferior usa `AnimatedSize` + altura intrínseca y tope de 76 % de pantalla. Solo ocupa el espacio que necesita; crece hacia arriba cuando hay datos y se reduce hacia abajo cuando desaparecen. No cambia la hoja desplegable para ofertas recibidas.
- Pruebas: `test/driver_focus_navigation_test.dart` cubre estados de ocultación/restauración, `test/express_journey_dialog_test.dart` cubre móviles 320×560 y 412×915 y tipografía grande.
- Respaldo de git: `backup/driver-focus-radar-ui-before-20261008`. Sin tocar Google Play, build firmado 138, versiones, país/moneda ni migraciones de Supabase.
- Checklist de dispositivo: entrar en solicitud como conductor → comprobar ausencia de barra; rechazar/expirar → comprobar restauración; aceptar → esperar → viaje → llegada → pago/fin → reaparece; verificar los dos diálogos y el radar en pantallas pequeñas.

---

## 2026-10-08 · Primer viaje en Iquique: cotización segura y sin mostrar $5 falso

- Video Android de 26 segundos confirma que **Iquique · CLP** se detecta,
  pero al abrir `Elige tu viaje` aparece por unos instantes
  `Sugerido $5` antes del mínimo real `$ 1.500`.
- El selector de tarifa espera la cotización oficial para coordenadas
  y categoría del servicio. El valor local predeterminado 5 jamás se
  anuncia como monto cotizado.
- Cambiar Express/Moto invalida la tarifa de la categoría anterior,
  descarta respuestas de red atrasadas y obliga a recibir una nueva
  cotización con moneda válida y mínimo positivo.
- Mientras se consulta no se puede confirmar ni editar el monto;
  si falla, se muestra `Reintentar` (sin enviar viajes incorrectos).
- Al confirmar origen se recalcula ruta+tarifa y se bloquea el envío
  si la nueva cotización falla. Se preservan reglas de negocio y
  validación del servidor.
- Formato CLP de la tarjeta central: `$ 1.500` sin decimales.
- Pruebas unitarias para cotizaciones CLP/BOB, faltantes e inválidas.
- No se cambia zona, precio, tipo de cambio, backend, Play ni APK firmado.
- Verificación en Web primero; Android requiere después un APK firmado nuevo.

---

## 2026-10-08 · Candidato único habilitado en la restricción de build_jobs

- Se amplía únicamente la lista de tipos permitidos en `build_jobs_artifact_type_check`, conservando todos los tipos anteriores.
- Se autoriza `single-app-candidate-apk+aab` para crear el candidato firmado de la única aplicación Android.
- Migración: `20261008133500_allow_single_app_candidate_artifact.sql`.
- No se modifican builds históricos, contador Google Play, APK publicado, firma ni datos operativos.

---

## 2026-10-08 · Gate Android sin APK Preview permanente

- Migración aditiva `20261008124200_single_app_android_release_gate.sql`: tabla de certificación de APK/AAB firmados y cinco RPC exclusivas de administrador.
- `android-build-worker` v37 comprueba firma de Producción y SHA-256 completos en `single-app-candidate-apk+aab`.
- `build-android.yml` compila el paquete oficial `com.express.usuario1`, `lib/mobile_main.dart` y publica un candidato QA inmutable por SHA/job.
- El administrador prueba el mismo APK, registra evidencia, aprueba y promueve sin recompilar; la publicación queda independiente.
- Sin cambios en firma, Google Play, versiones de usuarios, datos, proyectos Firebase o identidad Android.
- Se preserva el gate Preview antiguo como respaldo manual hasta aprobar pruebas del primer candidato unificado.
- Validar con `validate-single-app-release-gate.yml`. Ver `docs/SINGLE_APP_WEB_FIRST_2026-10-08.md`.

---

## 2026-10-08 · App única Express · QA Web primero, APK Android solo a petición

- El repositorio mantiene una sola base Flutter para Web/Android y el mismo `lib/mobile_main.dart` en builds nativos; no se bifurcan funciones para Preview.
- Nuevo `express-single-app-qa.yml`: pruebas compartidas y build Web en PR/main; build APK Android QA **solo por ejecución manual** `native_android=true`, artefacto temporal de 1 día y sin publicar una app/release paralela.
- `shorebird-preview-codepush.yml`, `express-qa.yml` y `shorebird-bootstrap-preview.yml` dejan de activarse automáticamente: continúan manuales por compatibilidad del gate de release hasta que sea migrado.
- Eliminado workflow obsoleto de parche de demanda Preview fijado a `1.5.79+120`.
- **No** se alteraron firma ni package Producción, versión `1.6.1+169`, secretos, migraciones Supabase, catálogo Play, canales de datos ni despliegue automático Web existente.
- **Pendiente:** desmantelar dependencia de `app_release_gate`/`android-build-worker` sobre Preview certificado y retirar workflows manuales legacy tras validar un gate seguro con APK/AAB Producción del mismo SHA; revisar y borrar ramas históricas solo si no poseen trabajo exclusivo.
- Documento de continuidad: `docs/SINGLE_APP_WEB_FIRST_2026-10-08.md`.

---

## 2026-10-07 · Política de documentos por país restaurada

- Producción: Bolivia exige únicamente `identity_card` (Carné de identidad); `driver_license` queda inactivo.
- Producción: Chile exige `identity_card` (Cédula de identidad) + `driver_license`, ambos activos.
- Se corrige el estado previo donde los cuatro requisitos estaban `active=false`.
- Preview recibe una copia independiente en `admin_environment_config.driver_document_requirements`; futuros cambios de Prueba no modifican Producción.
- El catálogo de onboarding ya filtra `active=true`, por lo que el cambio de backend entra en vigor sin recompilar la app.
- Migración: `20261007233500_driver_document_country_policy.sql`.

---

## 2026-10-07 · Backend Admin Runtime Scope · aislamiento Preview/Producción

- Supabase agrega permisos por entorno en `admin_users`: `allow_preview` y `allow_production`;
- `admin_access_context` expone entornos permitidos y entorno por defecto;
- nuevas guards: `admin_environment_allowed`, `admin_assert_environment`, `admin_user_runtime_environment` y `admin_assert_target_environment`;
- fichas y mutaciones sensibles de Admin reciben `p_channel` mediante RPC v2 y rechazan registros cuyo runtime pertenece al entorno contrario;
- se incluyen wrappers scoped para detalle/edición de usuario y conductor, documentos, detalle de viaje, aprobación, estado de cuenta y resolución SOS;
- `admin_audit_list_v2` clasifica eventos por entorno y corrige acciones legacy usando el runtime de la cuenta objetivo;
- AdminExpress puede usar el mismo correo para ambos entornos; la autorización queda separada en backend;
- migraciones: `20261007230500_admin_runtime_scope_isolation.sql` y corrección de retorno `20261007232000_admin_runtime_scope_document_fix.sql`;
- cambio backend/Admin únicamente; no modifica APK, package IDs ni contador Producción.

---

## 2026-10-07 · Express Motion System · animaciones Flutter nativas

- se crea `lib/express_motion.dart` como lenguaje central de movimiento de Express, sin dependencias externas nuevas;
- tiempos compartidos: 90/160/240/360 ms, curvas suaves y transición global fade + slide para navegación;
- el sistema respeta `MediaQuery.disableAnimations`: si Android/iOS/Web solicita reducir movimiento, las animaciones se colapsan;
- login/registro ahora anima cambio de encabezado, aparición de campos, estado del botón y cambio Login ↔ Crear cuenta;
- registro de conductor agrega progreso animado y transición entre pasos sin tocar validaciones, backend, GPS ni documentos;
- las rutas de Mobile y Web comparten la transición Express para que nuevas pantallas hereden una navegación visual consistente;
- no se agregó Lottie/Rive/flutter_animate: primera fase queda 100% Flutter nativo para minimizar peso y riesgo;
- cambio Dart-only/UI; no modifica package IDs, Supabase, build number ni contratos de Producción.

---

## 2026-10-07 · Moneda por zona inmediata + onboarding sin GPS repetitivo + edición admin segura

- se corrige la regresión donde Iquique podía mostrar temporalmente `Bs` aunque la tarifa ya estuviera calculada en CLP: el Home conserva/pasa la última zona autoritativa y resuelve zona con la ubicación cacheada antes de usar un fallback de moneda;
- una carga global de catálogo sin coordenadas ya no borra `activeZone`;
- el onboarding de conductor deja de pedir un fix GPS nuevo en cada apertura: en carga silenciosa usa ubicación local/cacheada y solo solicita permiso por una acción explícita del usuario;
- el backend `driver_onboarding_catalog` sigue siendo autoritativo para documentos; al 2026-10-07 Iquique (CLP) y Trinidad (BOB) tienen 0 requisitos documentales activos, por lo que la UI vigente debe omitir el paso de documentos;
- se aplica `admin_driver_status_preserve_gps_authority`: guardar datos de un conductor desde AdminExpress ya no hace un rebote `offline -> online` que disparaba falsamente `Activa el GPS antes de conectarte`;
- Admin puede forzar offline, pero no fabricar un estado online/busy para un conductor sin el GPS vivo de su dispositivo;
- no cambia package ID ni contador Google Play; validar primero en Preview antes de promover un nuevo candidato Producción.

---

## 2026-10-07 · GPS por niveles: caché suave fuera de tracking + tracking preciso

- el primer arranque ya no espera un fix GPS fresco para abandonar el splash: con permiso concedido y servicio de ubicación activo, Express entra y refina la posición en segundo plano;
- flujos que no necesitan mapa usan primero ubicación local/caché y un fix de consumo moderado solo cuando el caché está vencido;
- el contexto de pasajero reutiliza durante 15 minutos ciudad/moneda/servicios guardados y evita consultar zona al backend si el usuario se movió menos de 750 m;
- el mapa pinta primero la última ubicación local y luego la reemplaza por un fix GPS preciso sin bloquear la interfaz;
- pequeñas correcciones GPS (<200 m) no vuelven a consultar catálogo/zona solo para recentrar el mapa;
- tracking de conductor queda separado: alta frecuencia durante viaje/delivery activo y frecuencia reducida cuando solo está online esperando;
- el GPS local sigue recibiendo todos los puntos de tracking; las escrituras al backend se envían solo ante movimiento/giro relevante o heartbeat de seguridad (máximo ~12 s en viaje, ~30 s online);
- cambio Dart-only; no altera package IDs ni la secuencia de Producción 138→139→140.

---

## 2026-10-07 · Gate automático de trazabilidad Producción + contador 138→139→140

- se detecta deriva de identidad: se habían generado candidatos Producción build 166 aunque la secuencia solicitada para Google Play debe continuar en 138;
- baseline Producción se fija en 137 y siguiente candidato en **138**;
- candidatos 166 quedan invalidados para promoción;
- `next_production_build_number` pasa a ser derivado de `production_store_build_number + 1`;
- Preview/builds internos no pueden modificar el contador Google Play;
- `android-build-worker` valida candidato contra Preview vigente al reclamarlo y de nuevo al finalizarlo;
- CI bloquea Producción si `main` contiene cambios móviles posteriores al SHA candidato;
- CI valida contrato funcional mínimo: correo+teléfono+versión visible en Perfil, Mapbox, Ads Pasajero y entrypoint móvil compartido;
- el APK compilado se inspecciona para verificar package/versionName/versionCode;
- APK/AAB incluyen manifiesto de identidad con SHA fuente/tree y hashes SHA-256;
- tags de GitHub Release apuntan explícitamente al SHA realmente compilado;
- después de promover 138, el contador avanza automáticamente a 139; luego 140, etc.

---

## 2026-10-07 · Login/QA resiliente a timeouts transitorios de PostgREST

- QA 37652043017 dejó evidencia de arranque sano en Preview/Producción, pero los smokes autenticados coincidieron con `Warp server error: Thread killed by timeout manager` en PostgREST;
- `auth_entry.dart` reintenta una vez, con timeout corto, los RPC previos al login y la resolución de runtime;
- limpiar el login guard después de autenticación pasa a ser best-effort para no degradar un login válido por un timeout de bookkeeping;
- el harness QA reintenta una vez los smokes autenticados de pasajero/conductor tras 5 s y amplía la espera final de 30 s a 60 s;
- cambio Dart + harness, sin cambios nativos ni de package; debe intentar Shorebird patch sobre Preview 1.6.1+169 antes de crear nueva base;
- un segundo fallo sigue bloqueando el gate y requiere diagnóstico; no se certifica por reintento omitido.

---

## 2026-10-07 · AdMob app-ads.txt publicado para Express

- dominio de desarrollador: `https://expressviajes.online/`;
- se agrega `web/app-ads.txt` con la declaración autorizada de Google/AdMob para publisher `pub-2194475962505382`;
- el workflow `deploy-web.yml` copia explícitamente el archivo a `build/web/app-ads.txt` para garantizar `https://expressviajes.online/app-ads.txt` en cada despliegue;
- cambio exclusivamente web/configuración: no modifica la lógica móvil, no requiere nueva APK/AAB y no activa anuncios de Producción por sí solo;
- después del despliegue, AdMob debe volver a rastrear/verificar el archivo desde su consola.

---

## 2026-10-06 · 1.6.0+165 — candidato de Internal Testing con entorno resuelto por cuenta

- cambio aditivo y reversible; Preview 164 y Producción candidato 132 quedan congelados como respaldo;
- el APK Preview sigue siendo estricto y conserva su comportamiento actual;
- un candidato Android de Producción puede resolver, después del login, una cuenta QA ya autorizada hacia `preview`;
- las cuentas normales permanecen en `production`;
- el cliente no puede autodeclararse QA: Supabase resuelve el entorno desde `account_runtime_bindings` / membresía QA activa;
- `ExpressRuntimeChannel` separa ahora modo compilado de entorno de sesión resuelto por servidor;
- login por correo y gate post-auth usan el mismo resolver;
- wallet, pagos, tarifas, moneda por zona y suscripciones siguen consumiendo el mismo `runtime_channel`, ahora resuelto por cuenta;
- objetivo de release: generar AAB real de Producción, probarlo en Google Play Internal Testing y promover ese mismo artefacto sin recompilar si QA pasa;
- no publicar a Producción hasta completar QA funcional sobre el AAB definitivo.

---

## 2026-10-06 · QA #784 — falso rojo por conflicto UiAutomation

- Producción startup smoke pasó y quedó viva con 0 fatales de Express.
- Backend terminó `healthy` sin fallos nuevos confirmados.
- El watchdog QA competía con Maestro por Android UiAutomation mediante `uiautomator dump`.
- Los dos fatales observados eran del launcher de UiAutomator del sistema, no del package Express.
- Se elimina la concurrencia, se endurece el conteo de crashes por package y se añade retry/clasificación de infraestructura para fallos del driver Maestro.
- Se reejecuta QA sobre Preview 164 sin recompilar aplicación.

---

## 2026-10-06 · QA 782 — fallo de infraestructura por guard de tag obsoleto

- QA #782 no ejecutó emulador ni pruebas funcionales; se bloqueó en `Resolve audited Preview identity`;
- Preview 164 estaba correctamente registrada con SHA autoritativo `e825d908e0c103a6ca33db1fc8004ecfca60f6bb`;
- el tag visual de GitHub apuntaba al commit de recuperación/control-plane `6a8e212...`;
- el auditor todavía exigía erróneamente `tag SHA == preview_base_sha`;
- regla corregida: identidad autoritativa = `preview-build-identity.json` + `app_release_gate` + SHA-256 real del APK;
- el tag GitHub queda como referencia navegacional y ya no puede bloquear QA por sí solo;
- se inicializan carpetas de evidencia al inicio para evitar el error secundario `backend_snapshot_unreadable:FileNotFoundError` cuando QA termina antes del emulador;
- se relanza QA reutilizando exactamente Preview 164; no se recompila la aplicación.

---

## 2026-10-06 · Preview 164 — recuperación del módulo Auth Android

- Producción 132 confirmó arranque correcto, pero registro, recuperación y Google fallaban antes de llegar a Supabase;
- causa eliminada del camino crítico: `auth_entry.dart` construía el callback Android mediante `PackageInfo.fromPlatform()`, haciendo Auth dependiente de un plugin nativo antes de iniciar OAuth/signup/recovery;
- callback ahora se deriva exclusivamente de `EXPRESS_FIREBASE_PACKAGE_NAME`, la misma identidad explícita que CI usa para Preview/Producción;
- callbacks esperados: Preview `com.express.usuario.preview://login-callback/`, Producción `com.express.usuario1://login-callback/`;
- se agrega `test/auth_redirect_test.dart`;
- CI Producción queda fijado a Flutter 3.47.5, igual que Shorebird Preview, evitando toolchains 3.47.5/3.47.6 diferentes;
- CI analiza `auth_entry.dart` y ejecuta el test del callback antes del build caro;
- Preview avanza a 164; Producción candidata conserva versionCode 132 mientras 132 no haya sido publicada en Play;
- el login email/password sí alcanzó Supabase en Producción y un login válido fue registrado; los intentos con contraseña incorrecta también llegan al guard y Auth correctamente.

---

## 2026-10-06 · Trazabilidad candidata Producción 132 verificada

- Preview 163 y Producción candidata 132 fueron compiladas desde el mismo SHA funcional `a3006e4d703e8ac12c87ccf74abc0fb068fd2999`;
- ambos usan `lib/mobile_main.dart`; Preview compila con `EXPRESS_PREVIEW_MODE=true` y Producción con `false`;
- Producción usa package `com.express.usuario1`, build/versionCode 132, mientras Preview conserva build 163;
- APK Producción candidato SHA-256: `b455b702656ff62685a5ec57d1a67fedfc199981023bc62b6fff7196f2b34239`;
- AAB Producción candidato SHA-256: `a5ffde21978236df7f2854df8805d1e0b9b8cbe7b12a6ceec439ba04f314235a`;
- se detectó una anomalía solo de metadatos: el tag GitHub del candidato 132 se creó apuntando a `main` aunque el job hizo checkout y compiló el SHA `a3006e4d...`;
- el builder queda endurecido para que futuros tags de candidato/Producción usen `--target` con el `source_sha` auditado;
- esta anomalía de tag no cambia los bytes ya generados, pero se documenta porque la trazabilidad visual del release debe coincidir con el SHA real de compilación.

---
## 2026-10-06 · Build counters separados + Producción 132 precompilada

- se corrige la regla anterior que obligaba a Preview y Producción a compartir build number;
- Preview conserva contador independiente de pruebas: 163, 164, 165...;
- Producción conserva contador independiente para Google Play: baseline informado 131, siguiente candidato 132;
- identidad Preview→Producción = mismo SHA + mismo código funcional + mismo `version_name`, no mismo build number;
- APK y AAB de Producción sí comparten entre sí el mismo build number;
- nuevo tipo `candidate-apk+aab`: Producción se compila firmada antes de terminar la prueba Preview;
- si Preview pasa QA/aprobación, el candidato se promueve sin recompilar;
- si Preview falla y el versionCode Producción todavía no fue subido a Play, ese número puede reutilizarse;
- nuevo gate: `next_production_build_number` y `production_candidate_*`;
- nueva RPC: `admin_promote_production_candidate(uuid)`;
- migración aplicada: `127_independent_preview_production_build_numbers.sql`;
- candidato actual: Preview 163 / Producción candidato 132 / SHA `a3006e4d703e8ac12c87ccf74abc0fb068fd2999`.

---
## 2026-10-06 · 1.6.0+163 — Preview y Producción unificados sobre un solo entrypoint

- se elimina la arquitectura efectiva de dos startups Android que permitía que Preview funcionara mientras Producción fallaba;
- `lib/mobile_main.dart` pasa a ser el **único entrypoint funcional oficial** para Preview y Producción;
- `lib/preview_main.dart` queda como wrapper mínimo de compatibilidad, sin inicialización propia;
- Preview compila `lib/mobile_main.dart` con `EXPRESS_PREVIEW_MODE=true`;
- Producción compila el mismo archivo con `EXPRESS_PREVIEW_MODE=false`;
- Shorebird, QA Preview, smoke Production-mode y builder APK/AAB quedan alineados al mismo entrypoint;
- diferencias permitidas se limitan a package, Firebase/configuración, runtime channel, herramientas QA, firma y formato del artefacto;
- bootstrap Supabase/auth, viajes, ofertas, PIN, cancelación, mapas, llamadas, ratings y demás lógica funcional no pueden tener variantes separadas;
- Producción solo puede compilar el mismo SHA/version/build certificado por QA;
- los commits solo documentales posteriores a un candidato no cambian el SHA de aplicación que el gate debe promover;
- candidato inicial de la nueva arquitectura: `1.6.0+163`, SHA `a3006e4d703e8ac12c87ccf74abc0fb068fd2999`, Shorebird run #387;
- +162 pertenece al circuito anterior y no debe promoverse;
- documento autoritativo nuevo: `docs/PREVIEW_PRODUCTION_RELEASE_ARCHITECTURE.md`.

---

## 2026-10-06 · Preview 1.6.0+156 — base segura posterior a +155

- nueva base Preview creada porque Shorebird bloqueó el patch de +155 al detectar diferencias nativas durante la reconstrucción;
- no se fuerza `--allow-native-diffs`: se evita mezclar Dart nuevo con librerías Android distintas a la base;
- +156 conserva el comportamiento funcional de +155 y añade únicamente el feedback visual inmediato de llamadas privadas: **Conectando llamada…**, animación, bloqueo de doble toque y limpieza automática en éxito/error;
- la corrección de ofertas flotantes permanece en backend Preview: `ride_request` se entrega como FCM data-only de prioridad alta para permitir que el handler de segundo plano abra el overlay;
- no se actualizan plugins, permisos, firma, Firebase ni configuración de Producción en este corte;
- Preview continúa siendo **APK solamente**; no se publica AAB;
- Producción permanece bloqueada hasta validar manualmente llamada, ventana flotante, sesión persistente, bloqueo Atrás y tarjeta activa.

## 2026-10-06 · QA +155 — auditor reparado sin ampliar permisos de usuarios

- el primer QA posterior a +155 quedó rojo por **infraestructura QA**, no por una regresión confirmada: el APK reconstruido por el harness falló en `shared_preferences` y el sembrador recibió 403 al leer `service_zones`;
- el backend del mismo run salió `healthy`, sin nueva evidencia confirmada de producto;
- el auditor ahora usa el **APK Preview publicado exacto** y resuelve zona/servicio con el RPC seguro `app_zone_context`, igual que la app;
- no se concedió lectura directa de `service_zones`/`zone_service_catalog` al rol `authenticated`;
- se debe volver a ejecutar el auditor antes de aprobar el release gate de +155.
## 2026-10-06 · Preview 1.6.0+155 — llamadas, viaje activo y ofertas flotantes

- **Llamadas privadas:** ZEGOCLOUD sigue siendo audio 1:1, pero la UI de llamada se fuerza a modo voz: cámara apagada, barra superior oculta, duración visible y barra inferior limitada a **Micrófono / Altavoz / Colgar**. Los textos de invitación, permisos y controles quedan en español.
- **Pasajero durante viaje activo:** desde `driver_assigned` hasta `in_progress/emergency` el viaje queda bloqueado como superficie principal. Se bloquean flecha/menú, navegación inferior, gesto y botón Atrás de Android. El bloqueo se libera al desaparecer el viaje activo por finalización o cancelación válida.
- **Tarjeta activa:** el viaje activo deja de depender de una altura fija del `DraggableScrollableSheet`; usa contenido intrínseco dentro de un límite de pantalla, por lo que elimina el espacio blanco sobrante y crece solo cuando hay más información.
- **Ventana flotante de ofertas:** se agrega una superficie Android opcional sobre otras apps mediante `flutter_overlay_window`. Solo funciona cuando coinciden tres condiciones: AdminExpress permite la función en el entorno, el conductor activa su switch y Android concede `SYSTEM_ALERT_WINDOW`.
- **Aceptar desde la ventana:** guarda el `ride_request_id`, abre Express y entrega la solicitud al flujo real de ofertas; Rechazar o expirar cierra la ventana.
- **Separación de entornos:** Preview queda habilitado para validar +155. Producción queda apagado por defecto. El admin nunca puede conceder el permiso Android por el conductor.
- **Backend:** migraciones `20261006095823_driver_floating_offer_preview155.sql` y `20261006100145_harden_driver_floating_offer_admin_rpc.sql`.
- **Build:** `pubspec.yaml` pasa a `1.6.0+155`. Preview debe generar **APK solamente**; no se publica AAB de Preview.
- **Pendiente de validación manual:** confirmar persistencia de sesión cerrando/reabriendo Express, permiso Android real del overlay y flujo completo Aceptar/Rechazar/Expirar con dos dispositivos.

## 2026-10-06 · Conductor: disponibilidad bloqueada durante servicio activo

- video manual confirmó una regresión: con un viaje activo el badge superior aparecía **Offline**, pero todavía permitía tocarlo y pasar a **En línea**;
- durante cualquier viaje o delivery activo, el control de disponibilidad queda visualmente en **Offline** y deshabilitado;
- el conductor no puede volver a `online` hasta que el servicio termine o sea cancelado correctamente;
- la app agrega defensa adicional en `setDriverOnline(true)` y muestra un mensaje claro si un cliente viejo intenta conectarse con un servicio activo;
- backend endurecido con migración `126_lock_driver_online_during_active_service.sql`: el trigger rechaza `online_status='online'` mientras exista viaje/delivery activo;
- cualquier disponibilidad antigua `online` con servicio activo se normaliza a `busy`, conservando seguimiento del servicio pero evitando nuevas solicitudes;
- al terminar el servicio, la regla deja de bloquear la disponibilidad;
- cambio de UI/servicio es Dart-only y puede viajar como patch Shorebird sobre Preview +154; la migración backend ya está aplicada en el proyecto oficial;
- Producción Android no se promociona por este cambio.

---

## PENDIENTE · Preview 1.6.0+155 · Ventana flotante de ofertas del conductor

- decisión de producto documentada: el conductor podrá activar voluntariamente una **Ventana flotante de ofertas** para recibir solicitudes reales sobre otras apps mientras esté online y Express esté en segundo plano;
- Android usará `SYSTEM_ALERT_WINDOW` / **Mostrar sobre otras aplicaciones** únicamente con consentimiento explícito del conductor;
- habrá dos controles: switch global en Adminexpress + switch individual en la app del conductor;
- Admin nunca podrá conceder ni forzar el permiso Android;
- la ventana mostrará Express, tiempo restante, tarifa, origen/destino y **Aceptar / Rechazar**;
- rechazar o expirar cierra la ventana y deja al conductor donde estaba; aceptar abre Express directamente en la solicitud real;
- la superposición solo aplica a solicitudes vigentes y compatibles mientras el conductor esté online;
- no se usará `USE_FULL_SCREEN_INTENT` para simular llamadas con ofertas;
- llamadas privadas siguen siendo un flujo separado;
- requiere trabajo nativo Android y por tanto **nueva base Preview**, no patch Dart-only;
- estado: **pendiente de implementar y validar**; Producción no cambia.

---

## 2026-10-06 · Preview +154: sesión persistente al cerrar/reabrir la app

- se confirmó la causa de que Preview pidiera credenciales después de cerrar o reiniciar: `preview_main.dart` inicializaba Supabase con `EmptyLocalStorage` y PKCE en memoria;
- esa protección se había introducido históricamente para evitar el fallo de arranque de +150 relacionado con `shared_preferences_android`;
- la base +154 ya es una base Android nueva y Producción utiliza el almacenamiento persistente estándar de Supabase, por lo que Preview vuelve a usar el mismo mecanismo persistente;
- se elimina `EmptyLocalStorage` y el storage PKCE temporal de Preview;
- después de recibir este patch, la primera apertura puede requerir **un último inicio de sesión**, porque la sesión anterior nunca fue guardada; los siguientes cierres/reinicios deben conservar la sesión;
- cambio Dart-only: se intenta como patch Shorebird sobre +154;
- Producción no se modifica.

---

## PENDIENTE · Preview 1.6.0+155 · UI de llamadas Express

- reservado para +155 el pulido visual de llamadas privadas;
- todos los textos visibles de ZEGO deben mostrarse en español;
- retirar el recuadro flotante que parece una ventana de videollamada;
- mantener llamada solo audio;
- diseño objetivo: avatar/nombre central, duración y controles **Micrófono · Altavoz · Colgar**;
- conservar privacidad de números, roles del viaje y seguridad actual;
- OTP sigue separado de la llamada;
- estado: **pendiente de implementar y validar**, no realizado todavía.

---

## 2026-10-06 · Llamadas +154: corregido ZEGO 50013 por userID de 34 caracteres

- la prueba manual de las 05:38 CL mostró el fallo real de invitación;
- ZEGOCLOUD devolvió `301001003` / ZIM `50013 userid length limit err`;
- Express construía el ID ZEGO como `u_` + UUID sin guiones = 34 caracteres;
- se elimina el prefijo y se usa UUID sin guiones = 32 caracteres;
- signaling podrá autenticarse con un userID dentro del límite y `send()` deja de partir desde estado desconectado por ese error;
- no se cambia OTP, roles, seguridad de viaje ni privacidad de números;
- cambio solo backend `zego-call`: **no requiere nueva APK ni patch Shorebird**;
- Preview +154 sigue siendo el APK de prueba; Producción permanece intacta.

---

## 2026-10-06 · QA +154: evitar cancelaciones por flujo Maestro colgado

- Preview 1.6.0+154 fue publicada correctamente como nueva base APK;
- QA #741 resolvió versión/build/SHA correctos, pasó el smoke externo y reportó backend `healthy` con 0 fallos nuevos confirmados;
- el run no certificó porque el job tenía `timeout-minutes: 35` y un flujo Maestro autenticado quedó esperando hasta que GitHub canceló el job;
- se amplía el límite global futuro a 60 min y se añaden timeouts por flujo Maestro (180/240 s) para que un test atascado no impida generar `device-verdict.json`;
- este cambio es solo harness/documentación; **la APK +154 no cambia** y Producción sigue intacta.

---

## 2026-10-06 · Preview 1.6.0+154: nueva base obligatoria para la corrección ZEGOCLOUD

- el intento de publicar la corrección de llamadas como patch sobre `1.6.0+153` compiló, pero Shorebird bloqueó la publicación por diferencias nativas/DEX;
- diferencias reportadas: ZIM/ZEGOCLOUD, `GeneratedPluginRegistrant`, Firebase Messaging, Kotlin/coroutines y Didit;
- no se usa `--allow-native-diffs`; se mantiene la regla de no forzar parches cuando Shorebird detecta incompatibilidad nativa;
- Preview pasa a **1.6.0+154** para crear una base APK nueva y limpia con la corrección incorporada;
- la base incluye OTP desacoplado de llamadas, `useSystemCallingUI` antes de `runApp`, `navigatorKey` compartido, una sola instancia de signaling y telemetría ZEGO;
- Preview continúa generando **solo APK**;
- Producción permanece intacta hasta aprobación explícita y certificación del mismo SHA.

---

## 2026-10-06 · ZEGOCLOUD +153: OTP desacoplado y señalización corregida

- OTP se mantiene como función de cuenta, pero deja de ser requisito para iniciar o recibir llamadas privadas;
- `zego-call` v7 ya no evalúa `phone_verified_at` para `bootstrap` ni `prepare`;
- la seguridad de llamada sigue basada en viaje activo, participantes asignados, canal y cooldown;
- ZEGOCLOUD registra `useSystemCallingUI` antes de `runApp`;
- `MaterialApp` y CallKit reutilizan la misma instancia de `navigatorKey`;
- se reutiliza una sola instancia de `ZegoUIKitSignalingPlugin` para registro e inicialización;
- se agregan diagnósticos de init, estado de signaling, envío/recepción y errores de invitación;
- la corrección de app es Dart-only y se publica primero como patch Shorebird sobre Preview 1.6.0+153;
- Producción no se promueve automáticamente.

---

## 2026-10-06 · QA +153: zona dinámica y corrección del falso rojo geográfico

- QA #736 ejecutó la app y el emulador sin crash; backend final healthy y 0 fallos nuevos confirmados de producto.
- El Evidence Gate quedó rojo por `driver_request_seed_failed`: el harness fijaba Iquique (`-20.22843,-70.13847`) mientras el conductor QA pertenece a Trinidad.
- Se eliminan del flujo sintético las coordenadas, moneda y servicio hardcodeados de Iquique.
- `qa_driver_request_flow.py` ahora resuelve `zone_id`, centro, moneda y servicio habilitado desde el perfil/zona reales del conductor QA.
- El emulador toma GPS desde `driver-request-seed.json`, exactamente igual al viaje sintético.
- `express-qa-provision` fija de forma determinista las identidades QA al grupo `qa-core`, entorno Preview y zona Trinidad activa.
- Este cambio es de harness/backend QA; **no cambia la APK +153 ni Producción**.
- La misma Preview +153 debe reauditarse después del despliegue del aprovisionador QA.

---

## 2026-10-06 · QA usa ubicación real del conductor provisionado

- se corrigió `.github/scripts/qa_driver_request_flow.py`, que todavía forzaba coordenadas de Iquique durante el smoke del conductor;
- el auditor ahora lee `latitude/longitude/city/zone_id` del conductor QA provisionado y no cambia de ciudad artificialmente;
- la solicitud sintética usa `motorcycle`, compatible con el vehículo QA y con el catálogo activo de Trinidad;
- la moneda deja de estar hard-coded en CLP y se toma de `dynamic_pricing_quote`;
- el test de tarifa mínima respeta precisión por moneda (CLP entero, otras monedas con centavos);
- el fallo anterior fue del harness: el backend rechazó correctamente mover al conductor de Trinidad a una zona fuera de cobertura;
- Producción no fue modificada.

---

## 2026-10-06 · Preview +153 recuperada, identidad por manifiesto y QA endurecido

- Shorebird +153 compiló y publicó internamente correctamente; APK generado desde SHA fuente `b0093637d363ed3e19b38fc5ab206502bb79976e`;
- el primer intento de Release falló con HTTP 403 al usar `--target "$GITHUB_SHA"`; GitHub rechazó crear una ref directa al SHA porque la historia incluye cambios de workflows y el token automático no tiene permiso especial `workflows`;
- se descartó usar el SHA del tag como identidad autoritativa;
- +153 se recuperó sin recompilar usando el artifact original del run `37413043227`;
- Release público: `preview-shorebird-v1.6.0-build153`;
- el Release incluye `app-release.apk` y `preview-build-identity.json`;
- el manifiesto registra versión, build, SHA fuente, run de build y SHA-256 del APK;
- QA ahora descarga APK + manifiesto y bloquea si versión/build/SHA/hash no coinciden con el gate;
- el gate de +153 fue registrado correctamente sobre SHA `b0093637d363ed3e19b38fc5ab206502bb79976e`;
- la recuperación oficial se integró en `Express Preview Shorebird Code Push` mediante marcador `[recover-preview]`; el workflow provisional separado fue eliminado;
- un QA manual anterior fue cancelado por colisión de concurrencia con el `workflow_run` automático de recuperación; se separaron los grupos para que el run automático saltado no cancele el QA manual;
- el guard de llamadas privadas dio un falso positivo por comparar texto multilinea con espacios exactos; ahora valida semánticamente las tarjetas `_PassengerActiveTripCard` y `_DriverActiveTripCard`, exige `ExpressPrivateVoiceCall.startTripCall` y bloquea `callExpressNumber` dentro de esos bloques;
- el nuevo QA ya pasó resolución de identidad y guard de llamadas privadas;
- no hay regresión funcional de llamadas confirmada en este incidente;
- Producción permanece intacta.

---

## 2026-10-06 · Revisión de app: +152 bloqueada por identidad, +153 lanzada

- Preview +152 terminó Shorebird en success y publicó `app-release.apk`;
- gate de +152 quedó en SHA `c5f397c8ce617b97fb1f3b723f38c6b00c6835c3`;
- QA resolvió correctamente la identidad +152, pero bloqueó porque el tag `preview-shorebird-v1.6.0-build152` apuntaba a `fc47121cce8206ec38b1e8ff43baa0e1e74a7c9d` y no al SHA del build;
- causa raíz: `gh release create` no fijaba `--target "$GITHUB_SHA"`, por lo que el tag podía tomar el HEAD actualizado por commits documentales durante una build larga;
- corrección CI: commit `dd0beb8ca3b8d1ed98e4d1775a370ffc5c2d794b`, el release/tag ahora queda fijado al SHA exacto del workflow;
- +152 queda **no certificada** aunque el APK exista;
- se lanzó nueva base Preview **1.6.0+153** desde `b0093637d363ed3e19b38fc5ab206502bb79976e`;
- código de viaje activo revisado en el SHA de +152: pasajero y conductor usan `ExpressPrivateVoiceCall.instance.startTripCall(...)`; los `tel:` restantes pertenecen a Delivery, no al viaje de pasajeros;
- QA tenía un error secundario de evidencia cuando se bloqueaba temprano y no existía `artifacts/backend`; corregido en commit `b430a40baab8a9096cc316d6b60b0eed430629ae`;
- no hay fallo funcional nuevo confirmado de producto en este incidente;
- Producción permanece intacta.

---

## 2026-10-06 · Handoff maestro para continuidad entre IAs

- se creó `docs/AI_HANDOFF_2026-10-06_MASTER.md` como fuente autoritativa vigente para estado, arquitectura, reglas de producto, Preview/Producción, Shorebird, QA, llamadas, OTP, mapas, flujos de viaje y continuidad;
- `AGENTS.md` ahora obliga a leer primero el handoff maestro y trata handoffs anteriores como historial;
- `docs/DOCUMENTATION_POLICY.md` apunta al handoff maestro del 2026-10-06;
- `docs/PRIVATE_VOICE_CALLS.md` documenta por qué el fix de +151 no se forzó como patch y por qué se creó la nueva base +152;
- regla permanente reafirmada: **CODE CHANGED = DOCS MUST CHANGE**;
- se documentó la regla de artefactos: Preview = **solo APK**; Producción = **APK + AAB**;
- se documentó la cadena de trazabilidad obligatoria: commit → Shorebird → artefacto → release/tag → gate → QA exacto → aprobación → Producción mismo SHA;
- se documentó que cualquier autoaceptación usada por QA es exclusiva de pruebas y no debe convertirse accidentalmente en lógica de Producción;
- se documentaron las reglas funcionales de viaje, conductor, mapas/rutas, llamada privada ZEGOCLOUD, notificaciones, dark mode, OTP, países/monedas y separación Adminexpress;
- se distinguió explícitamente entre **REGLA**, **CONFIRMADO** y **PENDIENTE DE VALIDAR** para evitar que otra IA confunda requisitos solicitados con implementación certificada;
- estado Android al registrar este handoff: candidato `1.6.0+152`, SHA de creación/pinning `c5f397c8ce617b97fb1f3b723f38c6b00c6835c3`, workflow Shorebird aún en `Shorebird base release`, Producción sin cambios;
- los commits exclusivamente documentales posteriores no reiniciaron Shorebird; solo activaron el flujo web, por lo que el build +152 continúa ligado al SHA de aplicación indicado.

---

## 2026-10-05 · Release traceability, QA ordering and mandatory documentation

- candidato Preview actual: **1.6.0+151**;
- se identificó que el nombre visible de un run podía mostrar +151 mientras el `app_release_gate` seguía en +150;
- QA #728 no ejecutó pruebas funcionales: se bloqueó porque `main` declaraba 1.6.0+151 y el gate seguía en 1.6.0+150;
- se identificó además que un workflow Android puede quedar verde sin construir nada; Build Express Android #669 terminó `success` con “No hay builds Android en cola”, por lo que un verde sin artefacto no cuenta como build válido;
- `Express QA Auditor` dejó de dispararse por `push` de app para evitar que corra antes de que Shorebird publique la nueva Preview;
- commit del cambio de orden QA: `c8f3ba3c8b7042ef9b010e87b541faf15e3c6499`;
- la base +151 está vinculada al SHA de app `cb588ae43f81e77152078e0d65f225ced7928dc1`; entre ese SHA y el commit de ajuste QA solo cambia `.github/workflows/express-qa.yml`;
- regla de trazabilidad reforzada: versión + build + SHA + artefacto + tag/release + gate + QA deben coincidir antes de certificar;
- regla Shorebird: si el patch es compatible se conserva la misma base; si falla por diferencias nativas, se crea automáticamente una nueva base Preview limpia en vez de forzar native diffs;
- Preview genera **APK solamente**; Producción genera **APK + AAB**;
- se creó `docs/AI_HANDOFF_2026-10-05_RELEASE_TRACEABILITY.md` como handoff autoritativo vigente;
- se creó `docs/DOCUMENTATION_POLICY.md` con la regla permanente **CODE CHANGED = DOCS MUST CHANGE**;
- todo cambio, incluso pequeño, debe documentarse antes de considerarse terminado o promoverse;
- `AGENTS.md` y `START_HERE_EXPRESS.md` fueron actualizados para obligar a leer la documentación vigente antes de editar.
- `Build Express Android` dejó de ejecutarse por cualquier `push` a `main`; commit `d7d4ccda7db95195c3d250eb894cfe5020d23717`. El builder conserva ejecución manual y sondeo programado, evitando verdes vacíos por cambios documentales.
- gate de +151 reparado con un nuevo build `ready` sin sobrescribir el intento fallido anterior; build id `9319f4b4-decd-40b1-b5b8-b17b6d1c7a06`, SHA `cb588ae43f81e77152078e0d65f225ced7928dc1`;
- `android-build-worker` v29 agrega `preview_base_published` para registrar automáticamente una base Shorebird exacta antes de cerrar el workflow;
- Shorebird falla si versión/build/SHA/APK no quedan reflejados exactamente en el gate; QA ya no puede caer silenciosamente en una Preview anterior;
- QA automático queda atado al SHA del Shorebird que lo dispara y diferencia SHA base de SHA current para soportar patches correctamente;
- cambios exclusivos del workflow Shorebird ya no generan patches automáticos; commit `73d7945aa8ef48b250cb09347bf519fd44187e46`.
- fallo real detectado en Preview +151: la tarjeta principal de viaje activo seguía usando `tel:` mediante `callExpressNumber`, por lo que Android abría Teléfono/Zoom en vez de la llamada privada;
- pasajero y conductor en viajes activos ahora usan `ExpressPrivateVoiceCall.startTripCall(...)` desde la tarjeta principal; commit `df5959499e58cdf258372baa81e2321fd3e3e32b`;
- QA incorpora un guard estático que bloquea el candidato si esas dos rutas vuelven a abandonar ZEGOCLOUD; commit `169a32387c6101a8b7169018d941d3c6dcf7e9f9`.

---

## 1.5.99 · build 144 — OTP telefónico multi-proveedor

- verificación de teléfono migra de Supabase SMS a router propio autenticado;
- Firebase Phone Auth cubre como máximo 10 reservas en cualquier ventana móvil de 24 horas por proyecto Firebase, evitando sobrepasar el tramo gratuito por diferencias de horario;
- al agotar el cupo, Chile queda preparado para LETEL y Bolivia para Unimatrix;
- si faltan credenciales del proveedor secundario, el backend corta el envío y no continúa cobrando Firebase;
- límites antiabuso: 60 s entre reenvíos, topes por usuario/número y máximo de intentos;
- el número verificado se confirma en backend antes de actualizar `phone_verified_at`;
- secretos de LETEL/Unimatrix quedan exclusivamente en Supabase Edge Functions;
- nueva dependencia nativa `firebase_auth`: requiere nueva base Preview antes de QA;
- Producción conserva switches SMS apagados hasta certificación.

## 1.5.98 · build 143 — Cobertura operativa completa

- al apagar un país o una zona, conductores conectados pasan a offline;
- un conductor solo puede conectarse si su GPS está dentro de su zona activa y el país está activo;
- viajes y deliveries disponibles para conductor respetan país/zona activa;
- Producción muestra “Zona no disponible” en vez de un error genérico;
- pasajero, registro de conductor y conductor conectado usan el mismo resolvedor de cobertura (radio/polígono + país + zona).

## 1.5.97 · build 142 — Cobertura global administrable

- países y ciudades dejan de estar codificados a Chile/Bolivia: el backend usa catálogo administrable;
- un país maestro puede activarse/desactivarse sin publicar otra app;
- cada zona puede activar/desactivar registro de conductores;
- GPS fuera de cobertura bloquea el inicio de servicios y muestra “Todavía no hemos llegado a esta zona”;
- registro nuevo de conductor exige GPS dentro de la misma zona activa y ya no permite saltar a otra ciudad manualmente;
- Didit se habilita por país y resuelve Workflow desde configuración segura o `DIDIT_*_WORKFLOW_<ISO2>`;
- la selfie verificada sigue siendo la foto oficial cuando Didit está activo;
- documentos adicionales, como licencia, siguen configurándose por país/zona desde Admin;
- backend versionado en migración `106_global_country_zone_coverage_controls.sql`.


## 1.5.96 · build 141 — Didit Chile en Producción

- Chile (`CL`) usa el flujo de identidad verificada de Didit Production igual que Bolivia.
- La variable esperada en Supabase es `DIDIT_PROD_WORKFLOW_CL`.
- La cédula de identidad manual queda desactivada en Chile para evitar captura duplicada.
- La licencia de conducir continúa como documento adicional obligatorio.
- La selfie verificada por Didit se utiliza como foto de perfil del conductor.
- Producción no debe volver al flujo manual antiguo para Chile mientras el workflow de Didit esté configurado.

# Express — Changelog activo de desarrollo


## 2026-10-06 — Ventana flotante de ofertas — requisito +155

- documentado el requisito de **Ventana flotante de ofertas** para conductores con Express en segundo plano;
- requiere doble control: flag global Admin + activación voluntaria del conductor + permiso Android **Mostrar sobre otras aplicaciones**;
- Admin no puede saltarse ni conceder el permiso del sistema;
- oferta real vigente: Aceptar abre el viaje; Rechazar/expirar/cancelar cierra el overlay;
- no se utilizará una oferta disfrazada como llamada/full-screen intent;
- Preview y Producción deben mantener configuración separada;
- documento: `docs/FLOATING_DRIVER_OFFERS.md`;
- estado: **PENDIENTE DE IMPLEMENTAR**, objetivo funcional +155; no confundir documentación con feature terminada.


## 2026-10-05 · edición aislada del conductor + contexto pasajero por GPS

- **Vehículo y documentos** deja de reutilizar el formulario completo para todos los accesos.
- Cada acceso abre únicamente su sección: **País y zona**, **Documento de identidad**, **Foto de perfil**, **Datos del vehículo** o **Documentos adicionales**.
- Identidad muestra solo la verificación y el estado/foto de perfil asociado; vehículo y documentos ya no exponen atajos a otros pasos.
- Cambiar país/zona del conductor lo deja **pendiente de revisión** y fuera de línea hasta nueva aprobación.
- Foto, vehículo y documentos tienen guardado independiente y revisión independiente del resto del formulario.
- En Pasajero, el GPS resuelve la zona antes de fijar el contexto operativo.
- Si el GPS detecta otra ciudad del mismo país, la zona se actualiza automáticamente.
- Si detecta otro país, Express pide confirmación antes de cambiar moneda, billetera, precios y métodos de pago.
- Si el GPS no está disponible, el pasajero puede reintentar o elegir manualmente su ubicación en el mapa.
- Crear un viaje ya no puede cambiar de país silenciosamente: exige que el cambio haya sido confirmado desde Inicio.

---

## v1.5.93 · build 138 — Didit nativo dentro de Express

- Didit deja de abrir Chrome durante el registro de conductor.
- Integración Flutter nativa con `didit_sdk_autodetection`: documento, prueba de vida y coincidencia facial permanecen dentro de Express.
- El cliente recibe únicamente el `session_token` efímero creado por `didit-identity`; la API key y Workflow IDs continúan solo en Supabase.
- Al cerrar el SDK, Express reconcilia el resultado contra Didit/Supabase antes de mostrar aprobación; el callback local no se trata como fuente autoritativa.
- `refresh` ya no depende de que la ciudad del onboarding se haya guardado, evitando el 409 visto al regresar de una verificación.
- Webhook reforzado: valida timestamp y firma HMAC; acepta V2 canónica y la firma raw oficial como fallback criptográfico.
- Sesiones webhook desconocidas ya no pueden crear verificaciones usando solo `vendor_data`.
- Android mínimo pasa a API 23, requisito del SDK nativo.
- Este cambio agrega una dependencia nativa: requiere una **nueva base Preview**; no puede distribuirse como simple patch Shorebird sobre la base anterior.
- Producción permanece sin promover hasta completar Preview → QA → aprobación → mismo SHA.


---

## Páginas legales en dominio Express

- dominio público confirmado de Expressdelivery: `https://expressviajes.online/`;
- nuevas URLs limpias:
  - `https://expressviajes.online/privacidad/`
  - `https://expressviajes.online/terminos/`
  - `https://expressviajes.online/eliminar-cuenta/`
- se mantienen `privacy.html`, `terms.html` y `delete-account.html` por compatibilidad;
- botones legales de la app y Centro de privacidad apuntan al dominio Express;
- Google Play submission documenta las URLs nuevas;
- no se modifica DNS ni Producción Android.

---

## v1.5.91 · build 135 · Google Auth habilitado en Preview

- Google OAuth ya estaba implementado en `auth_entry.dart`, pero la bandera `EXPRESS_GOOGLE_AUTH_ENABLED` se compilaba en `false` y ocultaba el botón;
- Preview Shorebird y el parche manual ahora compilan Google Auth en `true`;
- el valor por defecto de la app pasa a `true` para Web;
- futuros builds Android usan `true` cuando la variable de GitHub no está definida;
- se fuerza una nueva base Preview `1.5.91+135` porque `1.5.90+134` nunca tuvo release Shorebird y no podía recibir patch;
- Producción Android no se genera automáticamente.

---

## v1.5.90 · build 134 · cuenta única Pasajero/Conductor

Objetivo: una sola identidad Express por correo, con Conductor como capacidad opcional de la misma cuenta.

- registro nuevo sin selector Cliente/Conductor; todas las cuentas nuevas entran como Pasajero;
- perfil muestra **Conducir con Express**, **Continuar registro de conductor** o **Cambiar a modo Conductor** según el estado real;
- al intentar entrar a Conductor se abre el onboarding si faltan datos/vehículo y se mantiene al usuario como Pasajero mientras la aprobación está pendiente;
- `active_mode` se sincroniza por Realtime entre dispositivos para evitar sesiones visualmente desactualizadas;
- `ratings.rated_role` separa reputación de Pasajero y Conductor;
- 50 calificaciones históricas migradas sin pérdida: 25 Conductor + 25 Pasajero;
- prioridad del conductor usa solo calificaciones como Conductor;
- ranking de pasajeros usa solo calificaciones como Pasajero;
- Admin detalle de conductor/usuario también separa ambos resúmenes;
- migración `098_unified_account_role_reputation.sql` aplicada y verificada;
- Producción Android no se publica automáticamente; candidato sujeto a Preview/QA.

---

## v1.5.89 · build 133 · reducción de consumo Supabase/logs

Objetivo: reducir requests repetitivos que elevaban Log Ingestion/Log Query sin perder actualizaciones críticas de viaje.

- diagnóstico de las últimas 24 h: la mayor fuente era el gateway (`edge_logs`), dominado por dos clientes Android;
- Realtime y push siguen siendo la vía primaria para ofertas/estados;
- respaldo de ofertas de pasajero pasa de 900 ms a 2 s y solo consulta mientras existe una solicitud abierta;
- respaldo crítico de pasajero pasa de 1.4 s a 3 s;
- polling de respaldo del conductor pasa de 5 s a 12 s;
- `my_viewed_ride_request_ids` deja de consultarse en cada refresco y se carga una sola vez por sesión de Home;
- prioridad del conductor usa caché de 1 minuto;
- calificación pendiente del conductor usa caché de 30 s;
- `cleanup_expired_ride_requests` deja de ejecutarse en cada lectura de solicitudes porque el RPC ya filtra expiradas;
- GPS conserva actualización local continua, pero la escritura remota se limita a ~3 s con servicio activo y ~10 s mientras espera online;
- `updateDriverDetails` ya no relee `driver_profiles` antes de cada escritura GPS;
- no se generó APK/AAB de Producción; el candidato debe pasar Preview/QA.

---

## v1.5.88 · build 132 · aislamiento runtime Pasajero/Conductor

Objetivo: mantener Pasajero y Conductor dentro de una sola app sin dejar procesos ni disponibilidad del conductor activos al cambiar de rol.

- respaldo previo: `backup/2026-10-04-role-runtime-isolation-pre` desde `de72cbae6066ed4df3e102e888a07be36f902642`;
- rama de trabajo: `feature/097-role-runtime-isolation`;
- cambiar de Conductor a Pasajero deja al conductor `offline` de forma autoritativa en Supabase;
- el backend bloquea un cambio a Pasajero si existe viaje o delivery activo;
- un perfil solo puede entrar en `online/busy` cuando la cuenta está activa y en `active_mode=driver`;
- el dispatch/push de solicitudes exige además `active_mode=driver`, evitando que un pasajero reciba solicitudes por un estado viejo;
- se limpian perfiles `online` incompatibles sin tocar servicios activos;
- `DriverMapHome` reactiva GPS continuo al reconstruirse durante un servicio activo;
- el tracking se cancela si el conductor queda fuera de línea;
- al salir del shell Conductor se siguen cancelando timers, streams y canales Realtime;
- Producción Android 1.5.87+131 permanece sin reemplazar hasta que este candidato pase Preview/QA y sea aprobado.

---

## 2026-10-04 — Handoff IA, branding, SMS, pagos y laboratorio QA

- se agregó `AGENTS.md` y `docs/AI_HANDOFF_2026-10-04.md` como documentación autoritativa para futuras IAs/agentes;
- Producción Android vigente documentada como `1.5.87+131`, SHA aprobado `45c2aff26cd27229e445461d2f129023bf6f60df`;
- marca global unificada a **Express** y logo oficial protegido/reutilizable;
- verificación SMS separada para Pasajeros y Conductores, ambos switches OFF por defecto;
- Chile: CLP y viajes en efectivo; Bolivia: BOB y viajes en efectivo + QR del conductor;
- Mercado Pago administrativo reservado para suscripciones/recargas, no tarifa ordinaria de viaje;
- aislamiento runtime `preview` / `production` consolidado;
- laboratorio QA corregido para channel correcto, CLP en Iquique, cleanup aislado y errores legibles;
- laboratorio QA ahora soporta `mixed`, `car` y `motorcycle`;
- escenario QA de Iquique validado con Auto/Moto y visibilidad correcta en pasajero;
- se documentó que un QA rojo puede ser infraestructura/harness y debe leerse el verdict antes de clasificarlo como fallo de producto.

---

## Express Delivery V2 · UI/flujo V4

Objetivo: cerrar los problemas detectados en la revisión guiada posterior a
Preview 1.5.83+127.

- respaldo: `backup/pre-delivery-polish-v4-2026-10-03` desde
  `826f22d96d74a2b0334749464baa7bad94fdad47`;
- Atrás en Viajes/Delivery vuelve al selector principal;
- Viajes incluye acceso lateral directo a Restaurantes;
- menú lateral deja de reservar altura vacía;
- se eliminan accesos redundantes del Home Delivery;
- banners, Promo y Carrito corregidos para claro/oscuro y Preview Shorebird;
- restaurante amplía imagen; horario/opiniones ausentes se representan solo
  como contenido DEMO de Preview;
- carrito muestra sugeridos reales del local, subtotal, volver al local e ir a
  pagar;
- checkout permite seleccionar o crear dirección y actualiza su mini-mapa;
- pedido creado abre seguimiento vivo;
- Pedidos permite abrir el detalle/estado de cada pedido;
- seguimiento muestra mapa, local, cliente, repartidor, etapas, productos,
  pago, total y código de entrega, ocultando mapa al finalizar/cancelar;
- Producción continúa sin modificaciones.

---

## Express Delivery V2 · UI polish V3

Objetivo: corregir la revisión visual guiada posterior al primer Preview V2 y compactar la experiencia tomando lo mejor de las dos referencias mostradas.

Cambios:

- backup previo exacto: `backup/pre-delivery-ui-polish-2026-10-04` desde `7534f12d5b25eb99a21f4ecba1d5f5f561e4ed2d`;
- elimina la doble barra inferior al entrar a Express Delivery, incluso si Marketplace es el módulo predeterminado;
- añade selector lateral izquierdo para Viajes Express / Restaurantes / Conductor y regreso al selector de servicios;
- añade accesos directos compactos Viaje Express / Restaurantes dentro del Home;
- fuerza iconos y contraste en la navegación inferior Delivery;
- aplica superficies/textos/bordes adaptativos a modo claro y oscuro;
- corrige el selector de país/zona, tabs de restaurante, opiniones, producto, notas, cantidades y carrito en dark mode;
- categorías admiten dos líneas y dejan de cortar nombres;
- reemplaza el icono ambiguo del producto por un chevron “Ver producto”;
- compacta restaurante, producto, banners y carruseles para reducir scroll;
- carrito muestra comercio, ítems, extras, notas, cantidades, unitario y total;
- checkout añade mini-mapa comercio→cliente;
- instrucciones y propinas quedan en una sola fila horizontal;
- métodos de pago pasan a tarjetas horizontales con selección animada;
- facturación y donación pasan a acciones compactas;
- no cambia backend comercial, monedas, zonas, cupones ni reglas financieras;
- Producción continúa protegida y OFF.


Este archivo resume las versiones recientes que cambiaron la arquitectura o el comportamiento de la aplicación.

> Para arquitectura, backend, roadmap y handoff completo, leer primero:
> `docs/START_HERE_EXPRESS.md`

---

## Express Delivery V2 · Preview activo

Objetivo: consolidar los dos recorridos de referencia revisados el 3 de octubre en una experiencia Delivery multi-zona/multi-país, manteniendo Producción protegida.

Cambios:

- respaldo exacto creado antes de V2 para App y AdminExpress;
- nueva experiencia `ExpressDeliveryV2Page` con Inicio / Mercados / Promos / Pedidos / Perfil;
- selector de país/zona y direcciones geocodificadas;
- notificaciones, pedidos, facturación y preferencias aislados por país;
- categorías con filtros, productos transversales y tags;
- comercio con Menú / Opiniones / Información y secciones internas;
- producto con promociones, modificadores/extras, reglas mínimo/máximo, nota y reseñas;
- carrito persistente, venta cruzada y último paso de checkout;
- cupón, propina, prioridad, instrucciones, facturación, donación y métodos de pago por zona;
- PIN seguro de entrega y reseñas verificadas;
- Home dinámico con secciones programables, patrocinados y skeleton loading;
- AdminExpress V2 para Home, cupones, menús, modificadores, promociones, venta cruzada y comercio;
- migraciones candidatas 085–088 aditivas, con RLS/permisos explícitos;
- QA SQL con rollback confirma aislamiento CL/CLP vs BO/BOB, cupones por zona, extras obligatorios, PIN y separación de pedidos/notificaciones;
- migraciones 085–088 aplicadas para Preview y verificadas por país/zona;
- Producción Marketplace permanece OFF.

Documentación completa: `docs/EXPRESS_DELIVERY_V2_IMPLEMENTATION.md`.

---

## v1.5.69 · build 110 · siguiente parche Shorebird

Objetivo: pulir el flujo map-first de pasajero/conductor y corregir las inconsistencias visuales detectadas en la revisión guiada del 1 de octubre.

Cambios:

- el mapa principal centra al usuario con una vista inicial más consistente y los vehículos cercanos reducen su tamaño al alejar el zoom, recuperando su tamaño normal al acercar;
- el selector de destino deja de mostrar el SnackBar inferior cuando origen y destino coinciden; conserva el mensaje inline y añade una guía animada que enseña a mover el mapa;
- la búsqueda de direcciones recibe una barra visual renovada, debounce más corto y sugerencias visibles al escribir o al pulsar buscar, sin seleccionar automáticamente la primera coincidencia;
- al solicitar un viaje, la transición visual entra directamente en “Ofreciendo tu tarifa”, evitando el doble estado “Buscando conductor”;
- las ofertas del conductor muestran el contador real de hasta 30 segundos en vez de truncarlo visualmente a 15 segundos;
- el panel activo del pasajero queda bloqueado a una altura adaptada a la etapa del viaje: crece cuando aparecen acciones como Cancelar y se compacta durante el viaje para no dejar espacio vacío;
- el panel del conductor y la espera de confirmación respetan el modo oscuro;
- Inicio / Historial / Pagos / Perfil mantienen la navegación inferior en las vistas principales; durante la preparación o un viaje activo se oculta, el menú se convierte en botón de regreso y el proceso puede minimizarse sin cancelar el viaje, dejando un acceso compacto para volver al seguimiento;
- Historial y detalle de viaje usan superficies, bordes, textos y contrastes adaptativos para modo claro/oscuro;
- la experiencia conectada usa un tema adaptativo al modo del sistema y corrige el índice de Perfil del pasajero;
- se mantiene la base Preview 1.5.69+110 para publicar estos cambios como parche Shorebird sobre la instalación existente; no se genera APK/AAB automáticamente.

---

## v1.5.48 · build 89

Objetivo: cerrar definitivamente la recepción visual de ofertas del conductor en la pantalla del pasajero.

Cambios:

- las filas de `driver_offers` recibidas por Supabase Realtime se aplican inmediatamente al estado visual del pasajero, sin esperar al siguiente RPC;
- `passenger_home_state()` y el sondeo cada 2 segundos se mantienen como respaldo y enriquecimiento de perfil/conductor;
- se elimina el borrado del estado de oferta legado que ocurría en cada refresco y podía interferir con la experiencia;
- la bandeja de ofertas conserva cada presentación durante 15 segundos;
- las reofertas del mismo conductor se agregan debajo como una nueva presentación sin pisar la anterior;
- al vencer una presentación antigua no se rechaza una reoferta más nueva del mismo conductor;
- se fuerza marcador de versión web y service worker a v1.5.48 build 89 para evitar probar código cacheado;
- verificado en Supabase LIVE que `driver_offers` está en la publicación Realtime, que el pasajero tiene política SELECT sobre sus ofertas y que `passenger_home_state()` devuelve ofertas `pending` vigentes;
- no se genera APK/AAB automáticamente.

---

## v1.5.35 · build 76

Objetivo: cerrar el flujo de recepción de solicitudes del conductor y llevar la alerta entrante a una experiencia de pantalla completa.

Cambios:

- solicitud entrante del conductor pasa a modal de pantalla completa sobre el mapa;
- el mapa encuadra conductor, origen y destino al abrir la solicitud;
- se dibuja ruta conductor → origen y origen → destino mientras se revisa la solicitud;
- popup automático mantiene temporizador de 45 segundos;
- se muestran tarifa del pasajero, categoría, distancia al origen, ETA, distancia/tiempo del viaje, forma de pago, origen y destino;
- agregado botón principal “Aceptar por Bs …”;
- agregados tres montos rápidos para contraofertar y opción “Ofertar otro monto”;
- “Cerrar solicitud” cierra el popup sin borrar la solicitud activa del pasajero;
- cuando no hay solicitudes, el panel de Inicio del conductor queda más bajo y compacto;
- agregado quinto acceso en navegación: “Solicitudes”, con badge/contador de solicitudes activas;
- la nueva bandeja de Solicitudes muestra solicitudes activas y su tiempo restante;
- desde la bandeja se puede aceptar la tarifa del pasajero o enviar otra oferta;
- el conductor deja de depender del SELECT directo de ride_requests: se agregó RPC de despacho para devolver solicitudes abiertas a conductores aprobados y en línea;
- se verificó en Supabase que un conductor aprobado/en línea recibe una solicitud activa mediante el nuevo RPC;
- se verificó en una transacción de prueba revertida que una oferta insertada aparece en passenger_home_state();
- durante preview se permite ver la solicitud creada por la misma cuenta al cambiar Pasajero ↔ Conductor, para facilitar pruebas; la asignación real sigue protegida en backend;
- no se genera APK/AAB automáticamente.

---

## v1.5.34 · build 75

Objetivo: completar el flujo posterior a aceptar una oferta y acercarlo al flujo de referencia Pasajero/Conductor.

Cambios:

- pasajero ve una tarjeta completa del conductor asignado con estado, ETA aproximada, calificación, viajes completados, vehículo y patente;
- se muestra foto/avatar del conductor cuando existe;
- se genera un PIN de abordaje de 4 dígitos por viaje;
- el PIN se muestra al pasajero antes de iniciar el viaje;
- el conductor debe ingresar el PIN correcto para pasar de “Llegué” a “Viaje en curso”;
- el backend bloquea el inicio del viaje sin validar el PIN;
- se mantienen Mapa, Chat y Llamar y se agregan Compartir viaje y Emergencia/SOS para el pasajero;
- Compartir intenta abrir WhatsApp y, como respaldo, copia los datos del viaje;
- SOS registra una emergencia asociada al viaje;
- el panel activo del conductor ahora muestra pasajero, ruta, tarifa, estado y acciones principales;
- cuando el conductor está esperando, la UI recuerda pedir el PIN antes de iniciar;
- el mapa de seguimiento dibuja Conductor → origen mientras va a buscar al pasajero;
- durante el viaje, el seguimiento usa Conductor → destino cuando hay ubicación en tiempo real;
- el seguimiento muestra distancia y ETA aproximada;
- la pantalla secundaria de Servicios del conductor también exige PIN para iniciar;
- no se genera APK/AAB automáticamente.

---

## v1.5.33 · build 74

Objetivo: corregir duplicación de solicitudes en modo Conductor y alinear la bandeja con el flujo de referencia.

Cambios:

- la solicitud prioritaria sigue apareciendo como popup automático;
- se elimina la tarjeta duplicada de la misma solicitud dentro del panel inferior;
- el panel del conductor ahora muestra un único botón “Solicitudes” con contador de solicitudes activas;
- al tocar “Solicitudes” se abre una bandeja con todas las solicitudes vigentes;
- tocar una solicitud de la bandeja vuelve a abrir su popup de detalle;
- el contador se actualiza según las solicitudes activas;
- un conductor ya no puede ver ni responder una solicitud creada por esa misma cuenta en modo Pasajero;
- no se genera APK/AAB automáticamente.

---

## v1.5.32 · build 73

Objetivo: completar la renovación de rondas para que una búsqueda continuada vuelva a ser visible como nueva para los conductores.

Cambios:

- al continuar otros 3 minutos se limpian las marcas de visualización de la ronda anterior;
- los conductores pueden volver a recibir popup automático de esa solicitud renovada;
- la lista de solicitudes sigue conservando el acceso manual;
- se renueva el marcador de caché Web para publicar todos los cambios de despacho;
- no se genera APK/AAB automáticamente.

---

## v1.5.31 · build 72

Objetivo: cerrar el flujo de despacho tipo marketplace entre Pasajero y Conductor.

Cambios:

- “Elige tu viaje” queda estático; solo la lista interna de categorías/servicios se desplaza;
- solicitudes del conductor aparecen automáticamente como popup individual de 45 segundos;
- solo se muestra un popup a la vez;
- prioridad automática: solicitud más cercana y, en empate, la más antigua;
- el popup automático solo considera solicitudes dentro de 10 km cuando hay GPS;
- al cerrar o vencer un popup, se muestra la siguiente solicitud pendiente;
- las solicitudes vistas no vuelven a abrirse automáticamente para ese conductor;
- la lista “Solicitudes cerca de ti” conserva todas las solicitudes vigentes y permite reabrir cualquier popup manualmente;
- pasajero recibe ofertas del conductor como popup sobre el mapa, no dentro de la tarjeta inferior;
- cada oferta visible dura 15 segundos, con aceptar/rechazar y cola secuencial;
- ofertas revisadas por el mismo conductor pueden volver a mostrarse si cambia su vigencia;
- ronda de búsqueda del pasajero reducida a 3 minutos;
- al llegar a cero se pregunta si desea seguir 3 minutos, subir oferta o cancelar;
- si no responde la decisión, la solicitud se cancela;
- si abandona la app/pantalla durante esa decisión, se solicita cancelación y, además, el backend deja de mostrar la solicitud a conductores al vencer;
- backend conserva una gracia corta para permitir renovar la ronda y luego cancela solicitudes abandonadas;
- ofertas del conductor mantienen una ventana backend de 30 segundos para garantizar 15 segundos completos de visualización en UI;
- refresco Pasajero/Conductor reducido a 2 segundos durante esta etapa de pruebas;
- no se genera APK/AAB automáticamente.

---

## v1.5.30 · build 71

Objetivo: ajustar la pantalla “Confirma tu ruta” al espacio real disponible en cada sistema de navegación.

Cambios:

- la confirmación de ruta deja de reservar siempre el 50% de la pantalla;
- la altura se calcula según el alto real del dispositivo;
- navegación por gestos: el panel baja y elimina espacio vacío debajo del CTA;
- navegación Android por 3 botones: el panel se eleva automáticamente para respetar la barra del sistema;
- Web: la tarjeta queda más compacta y ajustada al contenido;
- el padding inferior de “Confirmar ruta y continuar” también se adapta al sistema;
- al volver desde “Elige tu viaje” se recupera la altura correcta de confirmación;
- el encuadre del mapa usa la nueva altura del panel;
- no se genera APK/AAB automáticamente.

---

## v1.5.29 · build 70

Objetivo: estabilizar el despacho Pasajero/Conductor, corregir autoaceptación y encuadrar el panel del conductor.

Cambios:

- corregido el filtro de solicitudes del conductor cuando aún no existe un vehículo activo;
- un conductor sin vehículo cargado ya no queda con la lista vacía durante pruebas/onboarding;
- las ofertas del conductor duran 2 minutos en vez de 20 segundos;
- autoaceptación del pasajero se ejecuta inmediatamente al activar el switch si ya hay ofertas;
- autoaceptación prioriza ofertas iguales o menores a la tarifa del pasajero y luego menor ETA;
- pasajero y conductor refrescan solicitudes/ofertas cada 4 segundos;
- el modo conductor abre su panel en una altura estable y coherente con sus snap points;
- el panel del conductor ya no reinicia a una posición intermedia que tape “Solicitudes cerca de ti”;
- agregado botón de un toque “Aceptar tarifa” para enviar la misma tarifa propuesta por el pasajero;
- se mantiene “Ofertar otro monto” para contraofertas;
- corregido el caso de calificación a la misma cuenta durante pruebas Pasajero/Conductor;
- backend actualizado para extender el vencimiento predeterminado de ofertas y omitir auto-calificación;
- no se genera APK/AAB automáticamente.

---

## v1.5.28 · build 69

Objetivo: encuadrar la selección de servicios y evitar que opciones o acciones queden cortadas.

Cambios:

- nueva hoja de “Elige tu viaje” inspirada en la referencia visual;
- al entrar, la hoja abre en 68% de la pantalla;
- puede bajar hasta 58% y subir hasta 92%;
- cabecera, tarifa y acciones principales quedan encuadradas;
- la lista de servicios es la zona desplazable para ver Express, Comfort, XL, Moto y futuros servicios;
- “Cuándo”, “Pago” y el botón de confirmar quedan fijos en la parte inferior;
- nuevo control de tarifa con botones menos/mas y edición directa;
- el mapa se reencuadra usando la altura real de la hoja de servicios;
- tarjetas de servicio usan el azul oficial Express;
- no se genera APK/AAB automáticamente.

---

## v1.5.27 · build 68

Objetivo: corregir definitivamente el marcador del punto de encuentro y eliminar los CTA naranjas del flujo de taxi.

Cambios:

- botones principales “Confirmar Express” y “Solicitar” usan azul Express;
- el marcador del punto de encuentro queda fijo visualmente en el centro del mapa;
- al mover el mapa se actualiza el punto real de recogida según el centro visible;
- al detener el mapa se ejecuta reverse geocoding y se actualiza la dirección;
- “Solicitar” queda deshabilitado mientras el mapa todavía se está moviendo o resolviendo la dirección;
- el botón de recentrado vuelve al último punto confirmado;
- se evita confirmar una coordenada distinta del marcador visible;
- no se genera APK/AAB automáticamente.

---

## v1.5.26 · build 67

Objetivo: unificar las pantallas de ubicación con el tema visual de Express y estabilizar el encuadre previo a solicitar conductor.

Cambios:

- agregado tema oscuro global para Web y Android según el modo del sistema;
- selector de ubicación y confirmación de punto de encuentro usan la misma paleta Express;
- la pantalla de punto de encuentro ya no vuelve a blanco cuando el dispositivo está en modo oscuro;
- el mapa de confirmación aplica el mismo tratamiento oscuro usado por el Home;
- dirección, botón Cambiar, controles de mapa y superficies se adaptan a claro/oscuro;
- se conserva azul Express para acciones secundarias y naranja para el CTA final Solicitar;
- el panel “Elige tu viaje” queda fijado al 50% mientras se configura el viaje;
- el panel principal sin destino continúa fijo al 42%;
- la cámara de la ruta usa mayor padding inferior y lateral para dejar visibles origen, destino y ubicación del pasajero por encima del panel;
- la ruta se vuelve a encuadrar al confirmar sin expandir el panel;
- no se genera APK/AAB automáticamente.

---

## v1.5.25 · build 66

Objetivo: aplicar las nuevas referencias visuales al flujo de ubicación/viaje y dejar temporalmente la experiencia pública en modo solo taxi.

Cambios:

- rediseñado el selector de destino con mapa a pantalla completa, buscador flotante y panel inferior redondeado;
- eliminadas las coordenadas GPS visibles al pasajero;
- el destino muestra dirección legible, botón Cambiar, ayuda breve y “Confirmar el destino”;
- antes de crear la solicitud se abre una pantalla específica para confirmar el punto de encuentro;
- la pantalla de recogida muestra mapa, dirección, botón Cambiar y CTA “Solicitar”;
- al confirmar “Solicitar” se crea recién la solicitud y comienza la búsqueda de conductores;
- la selección de servicio adopta tarjetas verticales inspiradas en la referencia de video;
- “Pon tu precio” queda visible como acción de edición de la oferta;
- opciones de viaje Express / Comfort / XL / Moto se presentan como lista seleccionable;
- Delivery queda oculto de los flujos nuevos de pasajero y conductor durante esta etapa;
- el backend y código histórico de Delivery se conservan para reactivarlo más adelante;
- textos de login, splash e interfaz pública se ajustan temporalmente a Viajes;
- no se genera APK/AAB automáticamente.

---

## v1.5.24 · build 65

Objetivo: eliminar el vacío visual entre el splash y el Home del pasajero y fijar la altura del panel principal.

Cambios:

- el splash entrega al Home el estado de pasajero que ya fue precargado;
- “Buenos días / ¿A dónde vas?”, buscador y Lugares guardados están disponibles desde el primer frame del mapa;
- el Home deja de esperar una segunda consulta antes de dibujar su contenido inicial;
- el refresco completo continúa en segundo plano para completar datos secundarios;
- el panel principal del pasajero queda fijo en 42% de la pantalla;
- el panel inicial ya no se puede subir ni bajar;
- búsqueda, ruta y servicio activo conservan sus alturas dinámicas cuando corresponde;
- no se genera APK/AAB automáticamente.

---

## v1.5.23 · build 64

Objetivo: mover la comprobación inicial del servicio al splash y eliminar el estado técnico de verificación sobre el mapa.

Cambios:

- nuevo splash animado de Express con entrada de logo y marca;
- el splash se muestra al abrir Web y Android;
- mientras el splash está visible se carga el perfil y se precarga `passenger_home_state()`;
- el Home consume ese estado precargado al entrar;
- eliminado del mapa el panel “Verificando tu servicio…” y su temporizador;
- se evita un segundo loader de cuenta antes de mostrar la experiencia conectada;
- si la precarga falla, el Home conserva su reintento normal sin bloquear la sesión;
- no se genera APK/AAB automáticamente.

---

## v1.5.22 · build 63

Objetivo: simplificar el Home del pasajero según la referencia visual enviada.

Cambios:

- retirado “Viajes recientes” del panel principal;
- retirada la barra inferior fija Viaje/Delivery del Home;
- el panel inicial deja únicamente saludo, “¿A dónde vas?”, buscador y Lugares guardados;
- Casa y Trabajo permanecen como accesos rápidos;
- el selector Viaje/Delivery aparece después de escoger destino para no perder funcionalidad;
- panel inicial más bajo para dejar más mapa visible.

---

## v1.5.21 · build 61

Objetivo: corregir el caso reproducido en video donde el backend cancelaba correctamente el viaje, aparecía “Viaje cancelado correctamente”, pero el panel “Buscando conductores” seguía visible y su contador continuaba.

Cambios:

- se verificó nuevamente en la base LIVE que la solicitud mostrada en el video sí cambia a `cancelled`;
- después de una cancelación confirmada ya no se intenta reciclar el mismo estado de `PassengerMapHome`;
- el Home del pasajero se desmonta completamente y se crea una instancia nueva;
- el `DraggableScrollableSheet`, el estado interno de `_OffersCard` y su temporizador quedan destruidos al cancelar;
- la nueva instancia consulta nuevamente `passenger_home_state()`, que ya no devuelve la solicitud cancelada;
- el reset duro se aplica también a cancelación de viaje asignado y delivery;
- se incrementó un `passengerHomeEpoch` en el shell del pasajero para garantizar que Flutter no reutilice el State anterior;
- esta release es únicamente web/QA por ahora: no genera APK/AAB automáticamente.

---

## v1.5.20 · build 60

Nota operativa: el build 60 automático fue cancelado antes de generar una release. Desde este punto los pushes ya no disparan APK/AAB; Android se compila únicamente desde una solicitud iniciada por Adminexpress.

Objetivo: limpiar Express después de separar Adminexpress y corregir de forma estructural la cancelación que podía quedar visualmente atrapada en “Buscando conductores”.

Cambios:

- `Expressdelivery` queda reservado a Pasajero + Conductor + Delivery;
- retirados `admin_panel.dart` y `admin_control_sections.dart`;
- retirada la antigua entrada `lib/main.dart`;
- retirados modelos/servicios del prototipo antiguo de órdenes;
- retirados previews antiguos de login, viajes, delivery y experiencia;
- eliminado un shell duplicado que creaba una dependencia circular entre Centro Express y la experiencia conectada;
- la configuración de vehículo/documentos del conductor se conserva y queda accesible desde Perfil → Vehículo y documentos;
- `lib/web_main.dart` deja de reconocer rutas Admin (`?admin=1`, `#admin`, etc.);
- Adminexpress pasa a ser el único frontend administrativo;
- la cancelación mantiene tombstones locales por ID para que un snapshot antiguo nunca pueda volver a dibujar un servicio cancelado;
- una trip antigua ligada al `ride_request_id` cancelado también se oculta;
- `cachedData` es ahora la fuente visual de verdad del Home del pasajero, evitando que `FutureBuilder` restaure datos de una Future anterior;
- si la cancelación realmente falla en backend, se elimina el tombstone y se restaura el servicio;
- se verificó nuevamente la base LIVE: la solicitud más reciente observada pasó correctamente a `cancelled`, confirmando que el fallo reproducido en video era de estado visual;
- documentación actualizada para dejar clara la separación Express/Adminexpress;
- preparada nueva release Android build 60.

---

## v1.5.19 · build 56

Objetivo: corregir definitivamente el caso donde la cancelación se confirmaba en backend pero el panel de “Buscando conductores” seguía vivo con su contador.

Cambios:

- se invalidan cargas antiguas del estado del pasajero mediante revisiones secuenciales;
- una respuesta de red iniciada antes de cancelar ya no puede volver a inyectar una solicitud antigua en la UI;
- al cancelar se fuerza una reconstrucción completa del panel inferior;
- el temporizador interno de “Buscando conductores” se desmonta al cambiar al panel principal;
- después de la confirmación del backend se fuerza nuevamente el panel principal;
- se mantiene el bloqueo visual de la solicitud cancelada hasta que una carga actual confirme que ya no existe;
- se verificó en base de datos que las solicitudes de prueba sí estaban cambiando a estado cancelled, por lo que el fallo era exclusivamente de sincronización visual.

---

## v1.5.18 · build 55

Objetivo: eliminar los saltos visuales entre paneles durante creación/cancelación y mantener visibles todos los controles de búsqueda en móvil.

Cambios:

- al tocar “Buscar conductores” se crea inmediatamente un estado optimista de búsqueda;
- ya no aparece por un instante el panel principal antes de pasar a “Buscando conductores”;
- FutureBuilder prioriza el estado optimista mientras llega la respuesta nueva del backend, evitando reapariciones de pantallas antiguas;
- al cancelar, el viaje desaparece de la UI y vuelve al panel principal sin esperar a que finalice un refresco de red;
- la solicitud cancelada permanece bloqueada en la UI hasta que el backend confirma que ya no está activa;
- se evita que un refresco automático vuelva a mostrar temporalmente una solicitud ya cancelada;
- el panel de búsqueda aumenta su altura inicial y su rango de expansión para que “Aceptar automáticamente” y “Cancelar búsqueda” queden visibles;
- se agregó margen inferior según el área segura del dispositivo/navegador;
- el mapa continúa centrado en el punto de recogida durante la búsqueda.

---

## v1.5.17 · build 54

Objetivo: terminar de alinear el flujo visual del video con el tipo de vehículo real y simplificar la cancelación del cliente.

Cambios:

- el filtro del mapa durante una búsqueda usa la categoría guardada en la solicitud activa, incluso después de recargar la página;
- el vehículo activo guardado por el conductor es la fuente de verdad para mapa y solicitudes disponibles;
- al guardar un vehículo, los demás vehículos del conductor quedan inactivos para evitar tipos duplicados en el despacho;
- Moto muestra motos, XL muestra XL y Express/Comfort muestran autos;
- radar del mapa reforzado con barrido giratorio, pulsos concéntricos y punto central del pasajero;
- la cancelación dejó de usar un selector obligatorio;
- nuevo panel inferior de cancelación adaptado a móvil y modo oscuro;
- el motivo es opcional y el cliente puede tocar directamente “Cancelar ahora”;
- se conserva la verificación posterior contra backend para impedir que un viaje cancelado reaparezca por el refresco automático.

---

## v1.5.16 · build 53

Objetivo: sincronizar el tipo de vehículo elegido por el pasajero con los vehículos realmente guardados por los conductores y corregir la cancelación que podía quedar visualmente pegada.

Cambios:

- el mapa filtra los vehículos cercanos por la categoría seleccionada;
- Moto muestra únicamente conductores con vehículo activo guardado como motorcycle;
- XL muestra únicamente conductores con vehículo activo guardado como xl;
- Express y Comfort muestran conductores con vehículo activo guardado como car;
- cambiar de categoría refresca inmediatamente los vehículos del mapa;
- el conductor sólo recibe solicitudes compatibles con su vehículo activo guardado;
- se conserva el diseño visual específico de auto, moto y XL en el mapa;
- la cancelación oculta inmediatamente la solicitud/viaje mientras se procesa;
- la UI mantiene un bloqueo temporal para que el refresco de 8 segundos no vuelva a mostrar un servicio que se está cancelando;
- después de cancelar, el cliente verifica el estado real del backend;
- si la respuesta de red falla pero el backend sí canceló, la UI reconoce la cancelación y no restaura el servicio;
- cancelación robusta aplicada a búsqueda de viaje, viaje activo y delivery.

---

## v1.5.15 · build 52

Objetivo: acercar la búsqueda visual de conductores a la referencia enviada, manteniendo datos reales de Express.

Cambios:

- radar grande animado directamente sobre el mapa durante la búsqueda;
- vehículos rediseñados en vista superior, con sombra, orientación visual y microanimación;
- auto, moto y XL mantienen diseños diferenciados;
- los vehículos mostrados siguen siendo conductores reales aprobados y en línea;
- estados dinámicos de búsqueda: “Buscando conductores”, “Ofreciendo tu tarifa”, “Esperando respuestas” y “Buscando más opciones”;
- contador y barra de progreso visibles durante la búsqueda;
- mini fotos de perfil de los conductores que ya vieron la solicitud, superpuestas y con contador +N;
- las fotos y nombres provienen de los perfiles reales de los conductores;
- tarjetas de ofertas rediseñadas con foto, nombre, calificación, viajes completados, vehículo, ETA y tarifa;
- aceptar/rechazar conserva expiración de 20 segundos;
- opción “Aceptar automáticamente al más cercano”, basada en menor ETA y luego menor tarifa;
- backend incorpora RPC seguro para devolver los perfiles de quienes vieron una solicitud;
- las ofertas del pasajero ahora incluyen identidad básica del conductor para la tarjeta visual;
- migración documentada en supabase/migrations/006_rider_search_visual_identity.sql.

---

## v1.5.14 · build 51

Objetivo: corregir el encuadre de rutas, terminar el modo oscuro en estados visibles y hacer la cancelación de servicios más resistente.

Cambios:

- el mapa reajusta automáticamente origen, destino y geometría completa de la ruta;
- el encuadre reserva el espacio ocupado por el panel inferior para que ningún punto quede tapado;
- al pasar de “Confirma tu ruta” a “Elige tu viaje” el mapa se vuelve a centrar según la nueva altura del panel;
- “Revisar ruta” vuelve a encuadrar ambos puntos en la zona visible;
- resumen de distancia/tiempo y categoría seleccionada adaptados al modo oscuro;
- diálogo de cancelación adaptado completamente al modo oscuro;
- al confirmar una cancelación, la búsqueda desaparece de la UI de forma inmediata mientras el backend confirma;
- cancelaciones repetidas son idempotentes;
- si un conductor fue asignado justo mientras el pasajero cancelaba, se cancela también el viaje si todavía no comenzó;
- backend de viajes y delivery reforzado para evitar estados visualmente “pegados”.

---

## v1.5.13 · build 50

Objetivo: mostrar los vehículos disponibles también en el mapa principal del pasajero.

Cambios:

- los vehículos cercanos ya no dependen de que exista una solicitud abierta;
- el Home usa el origen seleccionado o la ubicación GPS actual para consultar conductores disponibles;
- al terminar de resolver el GPS se refresca inmediatamente el estado del mapa;
- radio visual de vehículos cercanos ampliado a 10 km;
- los marcadores siguen mostrando sólo conductores reales aprobados y en línea;
- los vehículos continúan diferenciando auto, moto y XL.

---

## v1.5.12 · build 49

Objetivo: acercar la experiencia de búsqueda de viaje al flujo de movilidad en tiempo real de la referencia visual y ampliar la selección de métodos de pago.

Cambios:

- selector de ubicación con modo oscuro completo, incluyendo buscador, panel inferior y campos;
- controles y tarjetas de Rider más compactos para aprovechar mejor pantallas móviles;
- búsqueda de conductores con radar animado;
- conteo real de conductores que visualizaron la solicitud;
- marcadores de vehículos cercanos en el mapa, diferenciando auto, moto y XL;
- posiciones de conductores expuestas al pasajero de forma aproximada y sin identidad;
- ofertas de conductor con tarjeta grande, aceptar/rechazar y expiración visual de 20 segundos;
- ofertas vencidas se invalidan también en backend;
- mensaje de cancelación de búsqueda más limpio cuando el estado ya cambió;
- métodos de pago declarativos: Efectivo, PagoRUT, Mercado Pago, Banco Santander, MACH y Tenpo;
- estos métodos sólo indican cómo pagará el pasajero y no ejecutan pagos online;
- backend actualizado para registrar los nuevos identificadores de pago;
- nueva tabla de visualizaciones de solicitudes y RPC seguros para búsqueda en tiempo real;
- migración documentada en supabase/migrations/004_rider_live_search_and_payment_labels.sql.

---

## v1.5.9 · build 46

Objetivo: separar el flujo de destino en tres etapas como la referencia de video: buscar destino, verificar ruta y recién después mostrar precios/opciones.

Cambios:

- al elegir destino desaparecen saludo, “¿A dónde vas?”, buscador, lugares guardados y recientes;
- nueva etapa “Confirma tu ruta” con origen y destino editables;
- origen y destino pueden corregirse antes de continuar;
- la etapa de verificación muestra distancia y tiempo, pero no precio;
- la cotización de tarifa se solicita después de confirmar la ruta;
- después de confirmar se muestra “Elige tu viaje” con categorías, precio, horario y pago;
- botón “Revisar ruta” permite volver a la verificación sin perder los puntos;
- editar origen o destino invalida automáticamente la confirmación anterior;
- tarjetas de origen/destino adaptadas al modo oscuro.

---

## v1.5.8 · build 45

Objetivo: replicar la interacción de selección de ubicación observada en la referencia de video.

Cambios:

- el pin deja de arrastrarse de forma independiente;
- el pin queda fijo en el centro mientras el usuario mueve el mapa;
- al comenzar el movimiento, el pin se eleva visualmente;
- al detenerse el mapa, el pin cae con rebote sobre el punto central;
- la coordenada seleccionada se toma del centro real del mapa;
- reverse geocoding se ejecuta sólo después de que el mapa se detiene;
- las respuestas de geocodificación antiguas ya no pueden sobrescribir la selección más reciente;
- el botón de confirmación queda deshabilitado mientras el mapa se mueve o se resuelve la dirección;
- tocar otro punto del mapa centra ese punto debajo del pin;
- el selector de ubicación usa OpenStreetMap con filtro local en modo oscuro, sin API key.

---

## v1.5.7 · build 44

Objetivo: corregir el mapa oscuro después del cambio de CARTO que empezó a exigir API key en sus basemaps.

Cambios:

- retirado CARTO del Home para evitar el mosaico “API KEY REQUIRED”;
- OpenStreetMap queda como proveedor base sin clave;
- en modo oscuro se aplica un filtro local a los mosaicos para conservar apariencia oscura;
- eliminada la atribución CARTO porque ya no se usa ese proveedor;
- corregida la clave de limpieza de caché web;
- actualización de versión web.

---

## v1.5.6 · build 43

Objetivo: separar la navegación fija Viaje/Delivery del panel deslizable y permitir que el contenido del Home suba completo antes de desplazarse internamente.

Cambios:

- barra inferior Viaje Express / Delivery movida fuera del panel y dejada fija;
- el panel principal conserva su posición base y ahora puede expandirse hasta el 92 % de la vista;
- el gesto hacia arriba prioriza expandir la pestaña antes de desplazar su contenido;
- Viajes recientes vuelve a mostrar hasta 4 accesos compactos;
- tarjetas de viajes recientes adaptadas a modo claro y oscuro;
- actualización de versión y clave de caché web.

---

## v1.5.5 · build 42

Objetivo: corregir el Home del pasajero según comparación directa con la referencia visual.

Cambios:

- calificación pendiente retirada del Home;
- Centro Express movido al menú;
- botones flotantes globales retirados;
- Viajes recientes simplificado;
- buscador principal más visible;
- panel base ajustado;
- modo oscuro real para el Home;
- mapa oscuro cuando el dispositivo usa tema oscuro;
- botones superiores adaptados;
- badge de versión reducido.

---

## v1.5.4 · build 41

Objetivo: compactar el inicio del pasajero y estabilizar su panel principal.

Cambios:

- panel base fijo al 56%;
- el panel ya no puede bajar por debajo de su posición principal;
- expansión sólo hacia arriba;
- menos padding vertical;
- saludo y título compactados;
- buscador más compacto;
- Casa y Trabajo reducidos;
- Viajes recientes compacto;
- selector Viaje Express / Delivery en una sola fila;
- toda la información principal visible sin arrastrar.

---

## v1.5.3 · build 40

Objetivo: simplificar el inicio de Express Rider usando la referencia visual enviada.

Cambios:

- mapa más limpio con solo menú y botón de centrar ubicación;
- se elimina el selector visible Pasajero/Conductor del encabezado;
- panel inicial centrado en “¿A dónde vas?”;
- buscador principal grande y único;
- origen oculto del inicio porque usa la ubicación actual por defecto;
- Casa y Trabajo como accesos directos;
- enlace “Ver todos” para lugares guardados;
- bloque de viajes recientes;
- selector simple Viaje Express / Delivery al pie del panel;
- categorías, pago, tarifa y horario aparecen únicamente después de elegir destino;
- navegación inferior global oculta mientras se está en Inicio para evitar duplicidad;
- Historial, Pagos y Perfil siguen disponibles desde el menú y recuperan navegación al abrirse.

---

## v1.5.2 · build 39

Objetivo: estabilizar el selector de ubicación y el panel principal del pasajero.

Cambios:

- el pin se renderiza siempre como marcador real del mapa;
- el área táctil de arrastre queda separada del marcador visual;
- destino inicia en la ubicación actual/origen aunque coincida;
- la validación de origen=destino ocurre únicamente al confirmar;
- tocar, buscar o arrastrar ya no dispara la advertencia antes de guardar;
- panel Viaje/Delivery con altura inicial fija;
- panel con posiciones de snap más estables y menos extremas.

---

## v1.5.1 · build 38

Objetivo: corregir el arrastre manual del pin de ubicación.

Cambios:

- pin separado del sistema de gestos del mapa;
- área táctil ampliada;
- arrastre real del pin;
- mapa bloqueado sólo mientras se arrastra el pin;
- actualización de dirección al soltar;
- feedback visual durante el movimiento;
- toque sobre mapa conservado como alternativa.

---

## v1.5.0 · build 37

Objetivo: mejorar funciones y experiencia de Express Rider y Express Conductor.

Cambios:

- cálculo de ruta con distancia y duración;
- tarifa sugerida desde las reglas configuradas;
- distancia/duración guardadas en solicitudes;
- Conductor ve distancia al origen, distancia total, ETA aproximada y pago;
- tarjetas de solicitud rediseñadas;
- calificación pendiente visible después de completar servicios;
- calificación con estrellas y comentario;
- historial Rider sin duplicados;
- filtros de historial y viajes programados;
- ganancias del conductor por período;
- total, promedio y desglose Viajes/Delivery;
- notificaciones con fecha/hora;
- marcar todas las notificaciones como leídas.

---

## v1.4.3 · build 36

Objetivo: pulido visual y responsive del Express Admin.

Cambios:

- tema visual exclusivo del Admin;
- inputs, botones, chips, menús y diálogos normalizados;
- transición a drawer en pantallas medianas para evitar headers apretados;
- app bar móvil más limpia;
- Conductores y Usuarios compactados;
- acciones de conductor agrupadas;
- Despacho responsive;
- Zonas y Tarifas con filas administrativas más limpias;
- headers con botones adaptables a móvil;
- App Builder responsive en 1, 2 o 3 columnas;
- aviso de actualización reducido y flotante;
- badge de versión menos invasivo.

---

## v1.4.2 · build 35

Objetivo: alinear visualmente Express Admin con la referencia mostrada en video.

Cambios:

- sidebar claro con grupos de navegación;
- tarjeta de empresa actual;
- selección activa en azul suave;
- header administrativo compacto;
- botón Nuevo viaje;
- accesos de actualización, bug, notificaciones, idioma y cuenta;
- Dashboard reorganizado con KPIs principales;
- Acciones rápidas;
- Estado del sistema;
- componentes visuales reutilizables;
- listas más compactas;
- búsqueda local en listas;
- filtros por estado;
- badges de estado;
- Configuración con pestañas horizontales;
- App Builder en tarjetas Android / iOS / Código Fuente;
- historial de builds visualmente renovado;
- responsive mantenido.

---

## v1.4.1 · build 34

Objetivo: corregir el acceso al Panel Administrador.

Cambios:

- ruta Admin estable mediante `?admin=1`;
- se mantiene compatibilidad con `#admin`;
- también se acepta `?mode=admin`;
- las cuentas con permiso administrativo muestran un botón `Panel administrador` dentro de la app;
- el acceso al Admin ya no depende únicamente de que el navegador conserve el fragmento de URL.

---

## v1.4.0 · build 33

Objetivo: convertir Express Admin en un centro de operaciones real inspirado funcionalmente en la arquitectura revisada de CabGo.

Cambios:

- nuevo Dashboard administrativo;
- KPIs de conductores online, búsquedas, viajes, delivery, cancelaciones, SOS y cobros;
- mapa operativo;
- actividad reciente;
- vistas reales de Viajes y Delivery;
- administración de Conductores y Usuarios;
- resolución de SOS;
- Zonas de operación;
- jerarquía de tarifas Global → Servicio → Zona+Servicio;
- tarifa base, km, minuto, mínimo, surge y comisión;
- Pagos/Billetera y resumen financiero;
- Reportes por período;
- configuración global de módulos y métodos de pago;
- dispatch broadcast, progressive y manual;
- despacho manual con validación de conductor disponible;
- auditoría de acciones sensibles;
- estructura segura del Build Center sin exponer tokens de GitHub.

---

## v1.3.7 · build 32

Objetivo: evitar rutas inválidas y mejorar interacción del mapa en pantallas pequeñas.

Cambios:

- el destino no puede ser igual al origen;
- se considera inválido un destino a menos de ~25 m del punto de recogida;
- la validación se hace tanto en el selector como antes de crear el servicio;
- si se intenta usar la misma ubicación, se muestra un mensaje claro y no se crea la solicitud;
- al abrir el selector de destino ya no se selecciona automáticamente el mismo punto del origen;
- el mapa se centra alrededor del origen para que el usuario elija otro destino;
- área de agarre del pin ampliada a 108 px;
- todo el entorno visible del pin responde al gesto de arrastre;
- si al arrastrar el pin termina sobre el origen, vuelve al punto anterior;
- panel inferior de Pasajero y Conductor limitado al 60 % de altura;
- nuevos puntos de snap: 23 %, 42 % y 60 %;
- se evita que el panel cubra controles superiores.

---

## Próxima release: v1.3.6 · build 31

Objetivo: mejorar selección de ubicación y eliminar el parpadeo de verificación inicial.

Cambios:

- pin de ubicación arrastrable;
- mientras se arrastra el pin, el mapa no se desplaza;
- tocar el mapa también cambia el punto;
- reverse geocoding al mover el pin;
- autocompletado de direcciones mientras se escribe;
- hasta 6 sugerencias;
- búsquedas sesgadas hacia la zona actual para mejorar resultados locales;
- seleccionar una sugerencia centra el mapa y actualiza la dirección;
- la misma experiencia se usa en origen y destino;
- verificación de servicio silenciosa durante los primeros 450 ms;
- solo se muestra “Verificando tu servicio…” cuando la consulta realmente tarda;
- refresh periódico mantiene el último estado válido y no vuelve a mostrar carga intermedia;
- cuenta de conductor de prueba aprobada directamente en backend para QA del flujo real.

---

## v1.3.5 · build 30

Objetivo: corregir cancelación, acelerar Inicio y hacer útil Mis servicios.

Cambios:

- agregado `ride_requests.updated_at`;
- trigger `touch_ride_request_updated_at`;
- corregido error:
  - `42703 column "updated_at" of relation "ride_requests" does not exist`;
- validación de `cancel_ride_request`;
- nuevo RPC `passenger_home_state()`;
- carga del estado del pasajero en una sola llamada;
- pantalla inicial “Verificando tu servicio…”;
- ocultar estados incorrectos antes de conocer la situación real;
- cierre/filtrado de solicitudes de viaje expiradas;
- ofertas pendientes de solicitudes expiradas pasan a declined;
- los conductores dejan de ver búsquedas vencidas;
- tarjetas de Mis servicios preparadas para abrir detalle;
- detalle de servicio:
  - estado;
  - origen;
  - destino;
  - tarifa;
  - método de pago;
  - categoría;
  - fecha;
  - programación;
  - conductor/repartidor;
  - vehículo;
  - rating.

---

## v1.3.4 · build 29

Objetivo: resolver actualizaciones web que detectaban una versión nueva pero seguían cargando JavaScript viejo.

Cambios:

- botón Actualizar ahora recibe versión de destino;
- cache-busting por URL;
- limpieza de caches;
- eliminación/desregistro de service workers anteriores;
- ejecutable Flutter Web con nombre único por versión;
- workflow deja de depender solo de `main.dart.js`;
- bootstrap versionado;
- `version.json` sigue siendo fuente de versión publicada.

---

## v1.3.3 · build 28

Objetivo: completar funciones alrededor de un servicio activo.

Cambios:

- tarjeta de servicio activo mejorada;
- persona asignada;
- vehículo;
- rating;
- Mapa;
- Chat;
- Llamar;
- cancelación con motivo;
- controles del conductor:
  - Ir al pasajero;
  - Llegué;
  - Iniciar viaje;
  - Completar;
- controles Delivery:
  - Paquete recogido;
  - Salir a entregar;
  - Marcar entregado;
- Viajes programados;
- `scheduled_for`;
- Billetera Express;
- wallet accounts;
- wallet transactions;
- settlement de pagos wallet;
- accesos directos a Lugares guardados;
- acceso directo a Seguridad/SOS.

---

## v1.3.2 · build 27

Objetivo: eliminar el parpadeo de “Buscando conductores…”.

Cambios:

- conservar último estado válido durante refresh;
- no sustituir temporalmente búsqueda real por estado vacío;
- misma idea aplicada a modo Conductor.

Después se mejoró todavía más con `passenger_home_state()` en build 30.

---

## v1.3.1 · build 26

Objetivo: pulir la experiencia map-first.

Cambios:

- botón ☰ convertido en menú real;
- accesos a Historial, Pagos y Perfil;
- menú separado para Conductor;
- cargas de Historial/Pagos con estructura visible;
- ruta vial por OSRM en vez de solo línea recta;
- fallback a línea directa si routing no responde.

---

## v1.3.0 · build 25

Objetivo: cambio mayor de experiencia visual.

Cambios:

- mapa como Inicio;
- panel inferior deslizable;
- experiencia Pasajero;
- experiencia Conductor;
- Viaje / Delivery;
- origen;
- destino;
- categorías:
  - Express;
  - Comfort;
  - XL;
  - Moto;
- tarifa propuesta;
- método de pago;
- lugares guardados;
- búsqueda de conductor;
- ofertas;
- solicitudes para conductor;
- online/offline;
- tracking.

---

## v1.2.9 · build 24

Objetivo: detector automático de actualización.

Cambios:

- `version.json`;
- polling de versión publicada;
- banner:
  - Actualización disponible;
  - número de versión;
  - Actualizar ahora;
- badge de versión actual permanece visible.

Posteriormente el mecanismo de recarga fue endurecido en v1.3.4.

---

## v1.2.8 · build 23

Objetivo: reparar carga de perfil autenticado.

Cambios:

- `ensure_my_profile`;
- autorreparación de perfil;
- pantalla de error útil;
- botón Reintentar;
- correcciones RLS;
- eliminación de recursión entre policies.

Error importante corregido alrededor de esta etapa:

`42P17 infinite recursion detected in policy for relation "delivery_requests"`

---

## Versiones anteriores

Antes de esta etapa existían:

- flujo Delivery original;
- login básico;
- previews separados;
- esquema inicial `profiles/orders`;
- primeras migraciones 001-003.

Esos archivos siguen presentes en parte por compatibilidad/historia, pero **no deben asumirse como representación de la experiencia actual**.

---

## Regla de changelog

Cuando una build cambie:

- arquitectura;
- backend;
- RLS;
- flujo principal;
- versión;
- deployment;
- pagos;
- seguridad;

agregar aquí un resumen breve y actualizar también `START_HERE_EXPRESS.md` si cambia la forma de continuar el proyecto.


## Promoción Android 1.5.91+135 · 2026-10-04

- Se inicia promoción manual de la Preview validada `1.5.91+135`.
- SHA fijado para Preview/Producción: `acb744e700babef87a608fa7b99570ee62b764ba`.
- El build de Producción debe usar exactamente ese SHA mediante `app_release_gate`.
- Google Auth debe permanecer habilitado en el build Android normal.

- Producción 1.5.91+135 en cola tras aprobar Preview normal con el mismo SHA.


## 1.5.92+137 · onboarding de conductor por país/ciudad

- Nuevo registro de conductor en 5 pasos: ubicación/servicios, perfil, vehículo, documentos y revisión.
- País sugerido por GPS + reverse geocoding; selección manual siempre disponible.
- Ciudad limitada a zonas Express activas del país.
- Servicios del conductor filtrados estrictamente por `zone_service_catalog`; Trinidad e Iquique no comparten servicios globales.
- Foto de perfil y hasta 4 fotos del vehículo desde cámara o galería.
- Documentos configurables por admin, con frente/reverso/selfie y almacenamiento privado.
- AdminExpress puede crear, editar, activar/desactivar y borrar requisitos por país o ciudad.
- Ficha del conductor permite abrir fotos/documentos mediante URLs firmadas temporales.
- Preparado para comparación selfie ↔ documento y liveness; proveedor actual: revisión manual.
- Seguridad: el conductor no puede autoaprobar documentos y solo puede referenciar archivos de su carpeta privada.
- Nueva base Preview requerida por dependencia nativa `image_picker`; versión `1.5.92+137`.

- 2026-10-05: Didit Live habilitado para onboarding de conductores en Producción (Bolivia). Trinidad usa identidad verificada por Didit y la selfie aprobada como foto de perfil; carné/licencia manuales de alcance país quedan desactivados para permitir requisitos por zona.

---

## 1.6.0+161 · hardening de arranque y QA Android

- Se invalida la promoción de +159 tras reproducir en dispositivo real `Express no pudo iniciar`.
- +160 queda como build genérico de diagnóstico y **no es promovible**.
- Preview y Producción comparten el mismo bootstrap resiliente de Supabase/auth.
- Firebase push y UI de llamadas pasan a ser servicios no críticos para el montaje inicial.
- Se agrega prueba de regresión para sesión/PKCE corruptos en SharedPreferences.
- El builder Android falla antes de compilar si `pubspec`, número de build y SHA solicitado no coinciden.
- El auditor compila y ejecuta un smoke del entrypoint real de Producción `com.express.usuario1`.
- QA amplía el viaje sintético hasta finalización y comprueba calificación pendiente en ambos roles.
- El release gate exige certificado QA exacto antes de permitir aprobación y Producción.
- Solo la release Preview Shorebird puede actualizar el Preview autoritativo; un `preview-android` genérico no puede reemplazarlo.

## 1.6.0+162 · candidato limpio tras auditoría de trazabilidad

- +161 publicó un APK, pero el tag de GitHub quedó apuntando a un commit distinto del SHA auditado porque `gh release create` no fijaba `--target`.
- +161 queda invalidado para promoción aunque su APK exista.
- El workflow normal y el recovery ahora fijan explícitamente el tag al SHA auditado.
- +162 es el primer candidato que combina bootstrap compartido, smoke de Producción, viaje QA completo, ratings bidireccionales y release gate con certificado QA.
## 2026-10-23 · Bloqueo por deuda de ajuste administrativo

- Backend compartido bloquea solicitudes Taxi del pasajero y conexión/ofertas/asignación de conductor mientras tenga deuda administrativa pendiente; conserva Envíos del pasajero.
- La deuda se mantiene separada de comisiones y cancelaciones; se muestra motivo y monto en billetera y se aplica el pago verificado al saldo pendiente.
- Migración coordinada con Adminexpress: primero `20261023192317_admin_adjustment_wallet_debt`, después `20261023192321_enforce_admin_adjustment_debt`.
- Pendiente validar la migración en Preview y verificar la UI compartida en la web/aplicación oficial antes de desplegar.
## 2026-10-23 · Topes de deuda en billetera por zona y tipo de cuenta

- Los guards compartidos de Supabase suman deudas de ajustes administrativos y de cancelación pendientes para el rol activo, canal Preview/Producción y zona. Pasajeros quedan limitados al solicitar Taxi; conductores al conectarse y aceptar Taxi, Envíos o Delivery. No se altera Envíos solicitado por pasajeros ni el saldo de comisiones.
- El bloqueo es estricto: `deuda_total > tope`. El tope configurado en Admin tiene campos separados de pasajero y conductor; una zona sin configuración conserva el valor 0 y el bloqueo existente ante deuda positiva.
- Si se reduce el tope del conductor y queda por debajo de su deuda, se desconecta solo si no tiene viaje o entrega activa. Trabajo activo puede finalizar; los guards impiden iniciar trabajo nuevo.
- Mensajes de deuda/tope usan la tarjeta inferior de billetera, muestran monto y límite cuando el servidor los devuelve y evitan mostrar códigos SQL.
- Migraciones compartidas `20261023221937_wallet_debt_threshold_settings` y `20261023221938_enforce_wallet_debt_thresholds`, en ese orden. La primera crea configuración/auditoría; la segunda instala los guards con umbrales.
- Pruebas focalizadas: `test/wallet_debt_threshold_contract_test.dart`, `test/cancellation_debt_messages_test.dart` y `test/admin_adjustment_debt_contract_test.dart`. No prueba pagos ni modifica cuentas reales.
# Actualización de producto — 2026-10-24

- Los repartidores comerciales usan el mismo Express Principal, con la interfaz y el flujo existentes; el servicio se distingue con el permiso `market` y una etiqueta apropiada.
- Express Restaurante será la app separada de operación del comercio. Se conserva el portal `/restaurantes/` mientras se valida Android.
- Esta decisión reemplaza las propuestas del 2026-10-14 que describían una app Express_Repartidor. Ver `EXPRESS_DELIVERY_PRODUCT_DECISIONS_20261024.md`.
