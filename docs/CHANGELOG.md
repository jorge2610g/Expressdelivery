# Registro de cambios de Express
- (PR pendiente) Se guarda la maqueta «Pedir un viaje, pantalla por pantalla (modelo E)» en `docs/maquetas/` con su revisión y pendientes (`docs/maquetas/LEEME.md`). Solo documentación; sin cambios en la app ni interruptor.
- (PR pendiente) El agente revisor `explore` (Haiku) pasa a llamarse `explorador` (`.claude/agents/explorador.md`) para no confundirse con el agente «Explore» que trae Claude Code. Solo documentación de agentes; sin cambios en la app ni interruptor.
- (PR pendiente) **«Descargar» del QR de pago guarda la imagen:** en Android e iPhone el QR queda en la galería de fotos (paquete `gal` 2.3.x; permiso `WRITE_EXTERNAL_STORAGE` solo hasta Android 10 y texto `NSPhotoLibraryAddUsageDescription` en iOS); en la web el navegador descarga el archivo. Antes abría la hoja de compartir. En teléfonos llega con la próxima build. Sin interruptor.
- (PR pendiente) **Rediseño de la pantalla para fijar destino/punto en el mapa:** mapa completo, botón «volver» flotante, y hoja «Fija tu destino» (o «Fija el punto de encuentro») con campo de dirección y botón «Buscar destino»/«Confirmar destino». Mismo comportamiento (búsqueda, mi ubicación, confirmar). Sin interruptor (cambio de diseño).
- (PR pendiente) **Barra de servicios solo con los servicios activos de la zona:** la barra del pasajero dibuja únicamente los servicios que no están en «Muy pronto», en el orden elegido en el panel (`landing.service_bar_order`; sin orden o inválido, Viajes, Restaurante, Envíos, Supermercado). Con un solo servicio activo en la zona, en su lugar van los accesos Inicio · Historial · Billetera · Perfil (sin el botón de perfil de arriba). Migración `20261221160000_orden_barra_servicios` aplicada. Sin interruptor nuevo (sigue `passenger_service_bar_enabled`).
- (PR pendiente) **Socure guardado en `archivo/socure/`:** las Edge Functions `socure-docv-start`/`socure-docv-webhook` y su test de contrato salen de `supabase/functions/` y `test/` y quedan guardadas con un LEEME para recuperarlas. La migración `20261221120000_socure_docv.sql` sigue en su lugar (ya aplicada). Sin interruptor.
- (PR pendiente) **Se quita la verificación con Socure de la app** a pedido del propietario: se borran `lib/socure_verification_page.dart`, su test y la entrada «Verificar identidad» del perfil (con la lectura de `socure_docv_enabled`). NO se tocan las Edge Functions `socure-docv-start`/`socure-docv-webhook` ni la migración `20261221120000_socure_docv.sql` (ya aplicada); `test/socure_docv_contract_test.dart` se mantiene porque prueba esos archivos. Sin interruptor.
- (PR pendiente) **Versión sin el rediseño:** el código de la app vuelve a como quedó tras el arreglo del QR (#1002, 2026-12-20) y se le suma la verificación con Socure (#1012, #1013, #1015; colores adaptados a los tokens de antes). Quedan fuera #1004, #1005, #1006, #1007 y #1014. Recupera todo lo de #956 a #1002 (Market, conductor, pantalla de bloqueo, portal de restaurantes, cambio de modo) que la vuelta a la 205 (#1017) había sacado. Sin interruptor nuevo.
- (PR pendiente) **Vuelta al código de la build 1.6.16+205** (commit `d527d5d`, #955) a pedido del propietario: `lib/`, `test/`, `web/`, `assets/`, `android_overlay/`, `ios_overlay/`, `third_party/`, `scripts/`, `pubspec`, `analysis_options.yaml`, `.github/scripts/apply_floating_overlay.py` y los workflows `deploy-web.yml` y `express-single-app-qa.yml` quedan exactamente como en la 205. Se deshacen en la web #956 a #1015 (rediseño Estilo v3, menos pantallas, inicio nuevo, Market nuevo, Socure, cambio de modo, etc.). NO se tocan `supabase/` (migraciones aplicadas y Edge Functions), `docs/`, `CLAUDE.md` ni `AGENTS.md`: las migraciones aplicadas siguen en la base. Sin interruptor.
- (PR pendiente) Inicio de Viajes nuevo: cabecera azul con «¿A dónde vamos?» (y reloj «Programar»), lugares guardados en tarjetas, tarjeta de mapa con conductores cerca, tarjeta de viaje gratis con progreso; ícono de persona pidiendo viaje en la barra; el panel «Confirma tu ruta» ya no parpadea al calcular la ruta (esqueleto de servicios). Sin «Volver a ir» (pendiente). Sin interruptor.
- (PR pendiente) Verificación Socure: selector «País de tu carnet» (Bolivia por defecto, Chile, Perú, Argentina) que se envía como `document_country` a `socure-docv-start`; solo acepta BO, CL, PE, AR (si no, 400 `invalid_country`) y manda sobre el país de la zona; con país elegido no se reutiliza la verificación pendiente. Sin migración ni interruptor.
- (PR pendiente) Botón «Verificar identidad» (Socure DocV) en Cuenta (`ExpressProfileHubPage`, pasajero y conductor), visible solo con el interruptor por alcance `socure_docv_enabled` encendido: página `SocureVerificationPage` con estado (en curso, verificada, rechazada, en revisión), «Empezar verificación» (abre Socure en el navegador) y «Ya terminé, revisar resultado». Sin migración nueva ni interruptor nuevo.
- (PR pendiente) Verificación de identidad con Socure RiskOS DocV (solo servidor, sin cambios en la app): tabla `socure_docv_checks` (RLS, solo lectura propia), interruptor por alcance `socure_docv_enabled` (Prueba encendido, Producción apagado) y Edge Functions `socure-docv-start` (JWT) y `socure-docv-webhook` (token `SOCURE_WEBHOOK_TOKEN`, re-consulta la evaluación). Migración nueva `20261221120000_socure_docv` (sin aplicar).
- (PR pendiente) Viaje en curso con menos pantallas: «Llamada normal» llama directo desde la hoja «Llamar»; el aviso del cobro de cancelación va dentro de la hoja de motivos (sin diálogo «Cancelar con cobro» para el pasajero); calificación y pregunta de sombrilla (Moto Plus) en una sola hoja; QR de pago como hoja (`showTripPaymentQrSheet`) con Ampliar/Descargar; Waze visible entre las acciones; recibo del historial como hoja. Sin migración ni interruptor.
- (PR pendiente) Estilo v3 en TODA la app: los ~1.170 colores escritos a mano (`Color(0x...)`) y los degradados/difuminados pasan a los tokens de `lib/design/express_tokens.dart` (`ExpressColors`, nuevos `ExpressDarkColors` y `ExpressOverlay`); un solo azul de marca, sin naranja/ámbar/morado, grosores solo 500 y 700, sombras suaves. Prueba nueva `test/design/no_loose_colors_test.dart` (lista blanca: colores reales de pintura de vehículos). Sin interruptor.
- #1006 (2026-12-21) Pedir viaje con menos pantallas: la ruta se confirma sola (fuera el panel intermedio «Confirma tu ruta» y la pantalla «Punto de encuentro» al pedir; queda «Punto de encuentro · Cambiar» opcional); un solo botón «Solicitar <servicio> · Bs N» que corre las verificaciones; el punto de recogida se pega a la esquina y respeta 200 m automáticamente (`snapPickupAutomatically`, con respaldo sin red); «Cuándo» en una sola hoja (`passenger_schedule_sheet.dart`); oferta con − / + y monto en línea (fuera «Tu oferta» y «Ajusta tu oferta» en viajes); «¿Seguimos buscando?» dentro de la tarjeta de búsqueda; una sola entrada a cupones. Sin migración ni interruptor.
- #1005 (2026-12-21) Estilo v3: azul del logo `#004AAD` como único color de marca, letra Inter empaquetada, tema único claro/oscuro, botones de 52 y radios 8/12/16; inicio sin degradados (cuadros grises con ícono azul), barra de servicios con el elegido en azul, barra de pedido en curso azul, tarjeta de viaje blanca con botones grises, y oferta del conductor con «ACEPTAR» azul ancho y «Rechazar» gris. Sin interruptor.
- #1004 (2026-12-21) Limpieza: se borran 19 pantallas que nada abría (diseños de prueba del pasajero, segunda pantalla de llamada, delivery y marketplace antiguos, preferencias de llamada, viajes extra en moto y restos de `connected_experience.dart`), unas 7.300 líneas. Conductor: el aviso «Tu foto de perfil fue rechazada», con el motivo, vuelve a verse en Cuenta (`ExpressProfileHubPage`) y ahora lee el rechazo real del panel (`review_parts` del carné), no solo la marca antigua. Sin migración ni interruptor.
- (PR pendiente) Market QR: el código QR ya no parpadea cada segundo (la imagen se decodifica una sola vez y usa gaplessPlayback). Sin interruptor.
- (PR pendiente) Market: el pedido con QR se paga ANTES del seguimiento. Nueva pantalla «Paga con QR» (QR grande, cuenta regresiva, detección automática cada 5 s, «Ya pagué», «Cancelar», «Reintentar»), «¡Pago recibido!» (abre el seguimiento a los 3 s) y «El QR venció / Pago cancelado»; el seguimiento redirige ahí si el pedido sigue sin pagar. Migración nueva `20261220240000_market_qr_oculto_al_local` (el local no ve pedidos global_qr sin pagar en `marketplace_merchant_orders`).
- (PR pendiente) Market: Restaurantes y Supermercado tienen cada uno su inicio propio en la app (buscador, banners con foto, categorías con foto que filtran los locales por etiqueta y secciones del inicio) configurable desde el panel. Migración nueva `20261220220000_market_inicio_por_servicio` (sin aplicar): `merchant_category_key`/`image_url` en banners, `merchant_category_key` en secciones, tabla `marketplace_service_categories`, `marketplace_merchants.tag_keys`, RPC `marketplace_service_home_v1` y RPC de administración `_v2`. El inicio general sigue mostrando solo banners y secciones sin servicio; en Restaurantes ya no aparece el supermercado entre las categorías.
- (PR pendiente) Market: QR Veripagos real de prueba (1 Bs) para cuentas de Prueba en Iquique. Interruptor por alcance `marketplace_veripagos_real_test_enabled` (solo Prueba, CL, Iquique; Producción apagado): el pedido sigue en CLP pero el pago por transferencia genera un QR real de Veripagos por 1 Bs, sin simulador, y se confirma verificando con Veripagos. Migración nueva `20261220210000_market_qr_veripagos_prueba_real` (sin aplicar) y función `marketplace-payments`.
- (PR pendiente) Market: las fotos de productos vuelven a llenar todo el recuadro (cover) en tarjetas, ficha y tienda; en el supermercado la foto de la tarjeta es más alta y ya no queda espacio vacío. Sin interruptor.
- (PR pendiente) Market: las fotos de productos se ven completas y centradas (BoxFit.contain sobre el fondo suave del tema, con padding) en la portada del Market y dentro del supermercado (ofertas, más vendidos, categorías, vista de categoría y búsqueda); portadas de comercio (incluida la del supermercado), logos y banners siguen en cover como antes. Sin interruptor.
- #996 Usuario nuevo: pantalla «¿Cómo quieres usar Express?» (Pasajero / Conductor) una sola vez; Conductor abre el registro (web producción: registro web de conductor). Migración nueva `20261220200000_modo_inicial_elegido` (columna `users.mode_chosen_at` con relleno para todos los existentes y RPC `mark_mode_chosen_v1`; aplicada). Sin interruptor.
- (PR pendiente) Portal de comercios: el enlace de «¿Olvidaste tu contraseña?» ya funciona al abrir el correo en otro dispositivo o navegador (flujo de autenticación implícito solo en el portal; la web principal y la app no cambian) y, si el enlace venció o ya se usó, el login lo avisa. Sin interruptor.
- (PR pendiente) Portal de comercios: los textos dicen «supermercado» si el comercio es `markets` (helper `merchantNoun`) y «comercio» en el login; autoregistro e ingreso con Google desactivados sin borrar código (`lib/restaurant_portal_flags.dart`); cuenta sin comercio vinculado muestra aviso y Cerrar sesión; «Cambiar contraseña» en el menú y «¿Olvidaste tu contraseña?» en el login (maneja passwordRecovery). Sin interruptor.
- (PR pendiente) Market: los comercios `markets` se ven como supermercado (portada, info, categorías con foto, banner de ofertas, ofertas del día, más vendidos, filas por categoría, «Ver todo», búsqueda y barra de carrito); el comercio configura todo desde su portal (foto por categoría, banner en Perfil, etiqueta de la oferta). Migración nueva `20261220190000_supermercado_tienda_config` (sin aplicar). Sin interruptor.
- (PR pendiente) Supermercado demo: fotos asignadas por id del local (el local se había renombrado).
- (PR pendiente) Market: la cabecera del local usa la portada y el logo va en un recuadro; servidor envía cover_image_url (migración 20261220165546, aplicada).
- (#991) Supermercado Express DEMO: fotos de productos (Unsplash, sin marcas).
- (#990) Cupón de viaje gratis: el aviso solo sale en Viajes y solo si la zona tiene activo un servicio de viaje donde valga; el cupón ganado respeta el tipo de vehículo del programa; los programas de fidelidad de Iquique (Prueba) y Trinidad (Producción) pasan a solo moto.
- (#989) Inicio nuevo: al tocar Envíos el mapa ya no se recarga (mismo padre en el árbol entre Viajes y Envíos) y, mientras se confirma la barra de servicios, no se pinta la barra clásica Inicio / Historial / Pagos / Perfil. Sin interruptor.
- (#987) Inicio nuevo: sin destello del inicio clásico, mapa conservado al volver de Restaurante/Supermercado, «Mis pedidos» en pantalla propia y título/buscador de Envíos.
- (#986) Pasajero. El botón redondo de perfil del inicio abre directamente la pantalla Perfil; se elimina la hoja «Mi cuenta». «Mis pedidos de comida y súper» pasa a ser una fila de Perfil (sección Cuenta); Historial y Pagos siguen en Perfil. Sin interruptor.
- (#985) Módulos por entorno. Restaurante y Supermercado se separan entre Prueba y Producción: se quitan los disparadores que forzaban Prueba = Producción en Market, nueva tabla `zone_market_module_env` (RPC `admin_zone_market_modules_v1` y `admin_set_zone_market_module_v1`), `landing.market_modules` en el contexto de zona y la barra de servicios deja de depender de si hay locales. Supermercado demo solo en Prueba (Iquique). Migración `20261220060000_modulos_por_entorno` (aplicada). Sin interruptor.

Lo más nuevo va arriba. Cada PR unido añade una línea: fecha, número de PR y qué cambió para el usuario. Si hubo migración, también su nombre. El estado general de cada momento vive en `docs/ESTADO_ACTUAL.md`.

El registro anterior, que va hasta el 2026-11-25 y tiene 166 KB, está en `docs/historico/CHANGELOG_ACTIVE.md`. Lo que se unió del 2026-11-26 al 2026-12-10 está resumido en `docs/historico/CURRENT_STATE_HANDOFF_20261027.md`.

## 2026-12-20

- (PR pendiente): Conductor y pasajero. Mapa sin destellos en blanco y con carga fiable (web y Android): el mapa del conductor arranca con el último interruptor vectorial y la última posición, con fondo del color del estilo y sin recrearse; si el mapa vectorial falla o tarda más de 12 s se cae al raster; la descarga fallida de Mapbox GL se puede reintentar. Sin interruptor.
- (PR pendiente): Pasajero. El mapa ya no se reinicia al cambiar entre Viajes y Envíos y no muestra cuadrícula al abrir: interruptor vectorial leído antes de `runApp`, fondo del color del estilo (claro/oscuro del sistema), inicio en la última posición conocida y precarga de Mapbox GL en web. Web y Android. Sin interruptor.
- (PR pendiente): Pasajero. Nuevo inicio con barra flotante de servicios Viajes · Restaurante · Envíos · Supermercado, con interruptor por alcance `passenger_service_bar_enabled` (Prueba encendido, Producción apagado). Historial, Pagos y Perfil pasan al botón de cuenta («Mi cuenta»). Los servicios sin módulo, `coming_soon` o sin locales de la categoría `markets` se ven tachados con «Muy pronto». Archivos: `lib/passenger_service_bar.dart`, `lib/connected_experience.dart`, `ExpressDeliveryV2Page` (`initialCategoryKey`, `embeddedInServiceBar`). «Mis pedidos de comida y súper» en Mi cuenta; el carrito se conserva al cambiar de servicio. Migración `inicio_barra_servicios` (también incluye `marketplace_pickup_release_enabled` en la lista de claves).
- (PR pendiente): Market (cliente). El interruptor Abierto/Cerrado del local ahora se respeta. El servidor rechaza cotizar y crear pedidos a un local cerrado (`marketplace_compute_quote`), y el cliente ve «Cerrado por el momento» en vivo, sin recargar, en listas (atenuado y al final), menú (aviso), producto («Local cerrado»), carrito y pago (botones desactivados). El menú se puede ver. Nueva tabla espejo `marketplace_merchant_live` en Realtime (`lib/market_merchant_open.dart`); `marketplace_category_feed_v2` devuelve `open_override`. Migración `market_local_cerrado`. Sin interruptor.
- Market: el local libera el pedido antes del retiro. Con el interruptor por alcance `marketplace_pickup_release_enabled` (Prueba encendido, Producción apagado) el repartidor no puede marcar «recogido» hasta que el local lo libere («Ya le pagué el envío», «El cliente paga en efectivo» o «Liberar pedido»); el local puede cambiar el pago transferencia/efectivo antes del retiro y se recalculan las finanzas. Aviso en vivo también para el repartidor. Migración `20261220030000_market_local_libera_pedido` (sin aplicar). (PR pendiente)
- docs: el propietario confirmó que la web del restaurante se actualiza en tiempo real (#981).
- #981: Market (local). La web del restaurante recibe en tiempo real los cambios del cliente y del repartidor sin recargar. La regla de lectura de `marketplace_order_live` consultaba `marketplace_merchant_users`, que el encargado no puede leer, y Realtime no le entregaba nada; ahora usa `marketplace_is_merchant_member` (security definer). Los cambios del repartidor en `delivery_requests` (status, courier_id) también avisan (disparador `zz_marketplace_order_live`). Si llega un aviso durante una recarga, la página recarga una vez más al terminar. Migración `market_pedido_en_vivo_local`. Sin interruptor.

## 2026-12-19

- Android 206 (sin publicar): una oferta que llega con el teléfono bloqueado o con la pantalla apagada enciende la pantalla y muestra la misma barra encima del bloqueo (`LockOfferActivity`). Rechazar y deslizar funcionan sin desbloquear; Aceptar, «Pedir más» y abrir piden huella o PIN antes. En Android 14 o más el conductor permite «Ofertas con el teléfono bloqueado» en «Ventana flotante». Sin cambio de servidor ni interruptor. La web no cambia.
- docs: el propietario confirmó como probados el flujo Market hasta #978, el mapa que gira, la portada por zona, el GPS real y las llamadas Zego. Falta #979.
- #979: Market (repartidor). Antes de «Pedido recogido» la tarjeta pregunta «¿Estás seguro de retirar el pedido #XXXXXX?» y antes de entregar «¿Estás seguro de entregar el pedido #XXXXXX?». Después pide el código de entrega de 6 dígitos que ve el cliente: si no coincide no se entrega (5 intentos malos en 15 min obligan a esperar). El código del cliente ya no cambia cada vez que lo abre. Migración `market_codigo_entrega_repartidor` (tabla `marketplace_order_delivery_codes` sin acceso directo, RPC `marketplace_driver_deliver_with_code_v1`, `marketplace_issue_order_code` devuelve el mismo código). `advance_delivery` no cambia, así que la versión 205 de Android sigue entregando sin código hasta la 206. Sin interruptor.
- #977: Market (repartidor). La solicitud de restaurante es de precio fijo: sin «Pedir más por este viaje», con «TARIFA DEL PEDIDO» y la X como Rechazar. Con el interruptor por alcance `marketplace_fixed_dispatch_enabled` (Prueba encendido, Producción apagado) se ofrece a un repartidor a la vez durante 30 s; si rechaza o no contesta pasa al siguiente, y no queda en «Solicitudes». Si nadie acepta, otra vuelta a los 30 s, sin cancelar el pedido. Migración `market_pedidos_precio_fijo_uno_a_uno` (`delivery_dispatch_attempts`, cron `delivery-fixed-dispatch-tick`, `claim_delivery` exige el turno).
- #978: Conductor: «Navegar» también en pedidos de restaurante y envíos. Lleva al local (o al retiro) mientras el pedido está aceptado y al cliente después de recoger; se oculta al tocar «Llegué» y vuelve para el tramo siguiente. En viajes sigue igual: al ir a recoger y en viaje, no esperando al pasajero (`lib/driver_nav_target.dart`). Sin interruptor nuevo: usa `driver_in_app_navigation_enabled`.
- #976: Web (conductor y pasajero). El mapa de fondo vectorial (Mapbox GL) ahora gira junto con el mapa: recibe el rumbo (`bearing`, el mismo cálculo que Android en `lib/vector_basemap_bearing.dart`) al crear y al mover. Desde #974 la ruta y los marcadores giraban y el fondo se quedaba con el norte arriba, así que la ruta parecía pintada encima. Sin migración ni interruptor.
- #975: Market (cliente). La tarjeta del seguimiento del pedido va en un panel fijo abajo, montado como el taxi (`ExpressTripPanel`), sin la hoja deslizable que le robaba el gesto. Ahora sube y baja arrastrando desde cualquier parte, también desde las etapas, y al bajarla entera vuelve a subir. La información del local, los productos y el pago sube y baja con la tarjeta; los pagos pendientes (transferencia, Mercado Pago, QR) siguen a la vista. Abierta y más alta que la pantalla, el arrastre llega al final.
- #974: Conductor: el mapa gira con la marcha («rumbo arriba») en línea, en viaje, en pedido y en Navegar. El vehículo va en la parte baja, mantiene el rumbo parado, al arrastrar pausa 10 s y una brújula alterna norte/rumbo arriba (`lib/driver_heading_camera.dart`). Prueba: se apagó `passenger_identity_verification_enabled` para el entorno Prueba (dato, sin migración).
- #972: Market (conductor). El repartidor ve el pedido de restaurante con la misma tarjeta blanca del taxi en curso (`_DriverActiveTripCard`, arrastrable). Tiene Waze, Chat, Llamar y el botón azul del paso siguiente. La oferta sale por el popup del taxi y al entregar vuelve al mapa. Se quitaron la barra superior oscura y las tarjetas oscuras. «Califica al repartidor» se oculta durante un servicio activo.
- Market: llamada por internet (ZEGO, con plan B de llamada normal) entre cliente y repartidor en ambos sentidos, igual que el taxi; nombre real del repartidor en la tarjeta; posición del repartidor en vivo (cada 4 s) con ruta recalculada. Migración `llamada_y_datos_repartidor_pedidos` (`private_voice_calls.delivery_id`, `call_route_for_counterpart` acepta envíos activos, nueva `delivery_counterpart_phone`, `full_name` en `driver_profile_for_viewer` solo con servicio activo) y Edge `zego-call` con `deliveryId`. La llamada por internet sigue el interruptor `zego_calls_enabled`.
- Documentación reorganizada:
  - Nuevo punto de entrada `docs/START_HERE.md`.
  - Nuevo estado actual `docs/ESTADO_ACTUAL.md`.
  - Nueva guía `docs/modulos/MARKET_EXPRESS_DELIVERY.md`.
  - Los documentos viejos pasaron a `docs/historico/`.
- #968: Market. El seguimiento del pedido del cliente usa la misma pantalla y la misma tarjeta que el viaje de taxi (`ExpressTripCard`). Tiene mapa a pantalla completa, ruta por calles y botón de pantalla completa.
- #967: Market. «Enviar datos al cliente» funciona aunque la cuenta sea cliente y local a la vez. Migración `market_datos_bancarios_como_local`.
- #966: Market. Al recargar, el cliente vuelve al seguimiento de su pedido. Se quitó Waze del cliente y se agregaron las etapas dentro de la tarjeta. Migración `passenger_home_sin_pedidos_restaurante`.
- #965: Market. El panel del local ya no tiene chat. Muestra la tarjeta «Estado del pedido» y el aviso de los 15 minutos.
- #964: Market. Se arregló «Entregar pedido» con pago por transferencia y se agregó el repartidor automático a los 15 min en preparación (cron `market-auto-dispatch-prepared`). Migración `market_entrega_transferencia_y_auto_repartidor`.
- #963: Market. Pago con transferencia por pasos y en tiempo real (`marketplace_order_live`). Migración `market_pedido_en_vivo`.
- #962: Market. Flujo de transferencia al local y QR automático en Bolivia. Migración `market_transferencia_flujo_local`.
- #961: Market. El ícono del carrito quedó centrado.
- #960: La portada de pasajeros se arma por entorno: Prueba tiene su propia lista de servicios. Panel #345. Migración `portada_zona_por_entorno`.
- #959: El cupón personal de primer viaje se aplica solo. Migración `auto_cupon_personal_primer_viaje`.

## 2026-12-18

- #958: Los conductores de Prueba no tienen bloqueo de zona ni de distancia. Migración `preview_sin_bloqueo_de_zona`.
- #957: Moto plus. Descartar el reporte de sombrilla levanta la suspensión del día.
- #956: Al aceptar, el conductor entra directo al viaje.
- #955: Build **1.6.16+205** para Prueba interna. Ese mismo día quedó publicada como actualización obligatoria. También se agregó la regla de hablar siempre en español.
- #954: La ✕ ya no esconde la oferta, el rechazo del pasajero cierra la espera y los cupones se recargan al cambiar el pago.
- #952: Oferta única dentro y fuera de la app, una ✕ que recuerda la decisión y botones de seguimiento directos.
- #951: Oferta en segundo plano con aceptar o pedir más. Seguimiento del conductor en la notificación del pasajero.
- #950: Nuevo diseño de la barra de oferta y de la burbuja.
- #949: Se quitaron Llamadas, Notificaciones y las tarjetas de prueba. La app ya no corta la música al abrir.
- #948: El chat ya no parpadea al enviar.
- #947: Build 1.6.13+202 para Prueba interna.

## 2026-12-17

- #944: Los servicios de zona son independientes por entorno. Panel #342.
- #940–#935: Pedidos de restaurante:
  - ruta y local en el pedido;
  - mapa en vivo del repartidor para el local (panel #340);
  - motivo real del rechazo al solicitar repartidor;
  - barra de seguimiento.
- #942: Mis solicitudes se ven en una sola columna.
- #941: El panel de restaurantes valida antes de mostrar.
- #939: Llamar en pedidos de restaurante, sin llamada por internet.

## 2026-12-11 al 2026-12-16

Resumen. El detalle por PR está en `docs/historico/CURRENT_STATE_HANDOFF_20261027.md`.

- **Restaurantes (#924–#932):**
  - portal rediseñado;
  - pagos y cuentas bancarias por local;
  - Mercado Pago por local;
  - editor de producto;
  - comisión de Express;
  - el despacho de Prueba hereda el entorno.
- **Lluvia en Trinidad** con el METAR del aeropuerto SLTR (#923). El aviso del aeropuerto se apagó en #933 y se arregló en #934.
- **Conductor:**
  - métodos de cobro respetados en todo (#920);
  - tutoriales obligatorios (#899–#922);
  - cambio de número y de correo (#906, #907, #915);
  - finalizar un viaje nunca se bloquea (#911);
  - viajes sospechosos (#912);
  - retiro de saldo (#893, #895).
- **General:**
  - Llamar sin quedarse colgado (#919);
  - audio que no corta la música (#896);
  - banner de pantalla completa (#901–#904);
  - agentes `programador` y `explore` (#910).
- **Builds:** 1.6.11+200 (#897) y 1.6.12+201 (#908). La 201 fue obligatoria el 2026-12-12.
