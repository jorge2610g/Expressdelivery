# Market / Express Delivery: pedidos de restaurante

Guía del módulo de pedidos a restaurantes y locales. Está vigente al 2026-12-19. Si el código dice otra cosa, manda el código y hay que corregir este archivo.

## Idea del producto (palabras del propietario)

Un pedido de restaurante es **el mismo flujo y las mismas pantallas que un viaje de taxi**, con otros datos:

| | Taxi | Restaurante |
|---|---|---|
| Quién | Conductor | Repartidor (el mismo conductor, con el permiso `market`) |
| Recoge | Al pasajero | El pedido en el local |
| Lleva a | El destino | La casa del cliente |
| Precio | Ofertas | Precio fijo, sin ofertas |

- «No quiero que te inventes tarjetas ni módulos»: se reutilizan las tarjetas, el mapa, la llamada y el chat del taxi.
- El repartidor usa la app Express de siempre. No existe una app «Express_Repartidor».
- El local opera desde el portal `/restaurantes/` (y la app separada Express Aliados, antes Express Restaurante, repo `jorge2610g/Express_Restaurante`).

## Archivos principales

| Archivo | Qué hace |
|---|---|
| `lib/express_delivery_v2_page.dart` | Inicio de Delivery, locales, carrito y seguimiento del cliente (`_DeliveryOrderTrackingPage`) |
| `lib/marketplace_checkout_page.dart` | Pago: efectivo, Mercado Pago, transferencia y QR |
| `lib/marketplace_merchant_page.dart` | Panel del pedido para el local: pasos de la transferencia y «Estado del pedido» |
| `lib/restaurant_portal_pages.dart`, `lib/restaurant_shell.dart`, `lib/restaurant_product_editor.dart` | Portal del restaurante |
| `lib/restaurant_courier_page.dart` | «Solicitar repartidor» y el mapa en vivo del repartidor para el local |
| `lib/tracked_market_order.dart` | Recuerda el pedido en seguimiento (SharedPreferences `tracked_market_order_id_v1`). Al recargar, el cliente vuelve a su pedido y no al mapa de taxi |
| `lib/widgets/express_trip_card.dart` | `ExpressTripCard`: la tarjeta del viaje de taxi del pasajero, compartida con el seguimiento del pedido |
| `lib/widgets/express_active_card.dart` | `ExpressActiveCard`: la tarjeta activa del inicio para envíos |
| `test/market_transfer_flow_contract_test.dart`, `test/tracked_market_order_test.dart` | Pruebas de contrato del flujo |

## Estados del pedido (`marketplace_orders`)

- **`status`:** `pending`, `awaiting_payment`, `awaiting_merchant`, `awaiting_transfer`, `payment_review`, `confirmed`, `preparing`, `ready`, `searching_driver`, `driver_assigned`, `picked_up`, `delivering`, `delivered`, `cancelled`.
- **`payment_status`:** `pending`, `awaiting_merchant`, `awaiting_receipt`, `under_review`, `paid`, `rejected`, `qr_pending`.

La entrega la hace un `delivery_requests` con `marketplace_order_id`. El repartidor está en `courier_id`, el cliente en `customer_id`, y las transiciones van con `advance_delivery_v2`: `accepted` → `picked_up` → `in_transit` → `delivered`.

## Métodos de pago por país

| País / zona | Métodos |
|---|---|
| Chile / Iquique | Mercado Pago (cuenta propia de cada local), transferencia y efectivo |
| Bolivia / Trinidad | QR automático (VeriPagos `global_qr`) y efectivo. Sin transferencia manual: el disparador `marketplace_prepare_global_qr_order` convierte la transferencia en QR |

Cada local configura sus métodos y sus cuentas bancarias (`marketplace_merchant_bank_accounts`). La comisión de Express al local está en el PR #932.

## Flujo de transferencia (Iquique)

1. El cliente elige transferencia y el pedido queda en `awaiting_merchant` / `awaiting_merchant`.
2. El local toca «Enviar estos datos al cliente» (`marketplace_merchant_send_bank_account`). El pedido pasa a `awaiting_transfer` / `awaiting_receipt` y se guarda un mensaje `bank_details` con `sender_role = 'merchant'`.
3. El cliente ve los datos (botón «Copiar») y sube la foto del comprobante (`marketplace_send_order_message`, tipo `receipt`). El pedido pasa a `payment_review` / `under_review`.
4. El local revisa con `marketplace_review_transfer`:
   - Si aprueba, el pedido pasa a `preparing` (pagado) y se guarda `preparing_at`.
   - Si rechaza, se vuelve a pedir el comprobante.
5. **A los 15 min en `preparing`**, la tarea cron `market-auto-dispatch-prepared` (función `marketplace_auto_dispatch_prepared()`) lo pasa a `searching_driver` y crea su `delivery_request`. El local también puede marcarlo listo antes.
6. El repartidor acepta, recoge y entrega. Al entregar se inserta un `payment_transactions` con `method = 'transfer'`.

Desde #1149 el local vuelve a tener **chat con el cliente** en cada pedido, además de su nombre, teléfono y correo. En la transferencia ve el comprobante, «Sí, recibí el pago» / «No llegó» y la tarjeta «Estado del pedido».

## Tiempo real

- La tabla `marketplace_order_live` está en la publicación `supabase_realtime`. La llenan los disparadores `zz_marketplace_order_live` sobre pedidos y mensajes.
- El cliente escucha el canal `market-order-{id}`. El local filtra por `merchant_id`.
- La posición del repartidor en el mapa del cliente se vuelve a leer cada 4 s con `driverProfileById` (mismo mecanismo de sondeo que el taxi). `can_read_driver_profile` ya da la ubicación al cliente de un envío no entregado ni cancelado.

## Seguimiento del cliente (PR #968)

- Mapa a pantalla completa con hoja deslizable, igual que el taxi. Botón de pantalla completa arriba a la derecha y botón para recentrar.
- Ruta por calles con `ExpressMapProvider.drivingRoute`. Se recalcula al cambiar de etapa o cuando el repartidor se mueve más de 80 m. Si falla, dibuja una línea recta.
- Tarjeta `ExpressTripCard` con:
  - Chat: `ServiceChatPage(deliveryId: …)`.
  - Llamar.
  - Código de entrega.
  - Tira de etapas: Pedido → Preparando → Repartidor → En camino → Entregado.
- Para el cliente **no hay Waze**. El repartidor sí tiene Waze.
- Debajo, en la misma hoja, van el local, los productos, el pago y los datos bancarios.
- `passenger_home_state_v2` no devuelve los envíos que tienen `marketplace_order_id`. Por eso un pedido de restaurante no abre la tarjeta de envío en el mapa de taxi.

## Llamada y datos del repartidor

- Misma llamada del taxi en ambos sentidos: `openDeliveryContact` (`lib/trip_contact_options.dart`) arma un objetivo con `deliveryCallTarget` y reutiliza `startTripCall` / `callCounterpartByPhone` de `lib/private_voice_call.dart`. Sin WhatsApp.
- Backend: `call_route_for_counterpart` acepta un `delivery_requests` activo entre `customer_id` y `courier_id`; `delivery_counterpart_phone(p_delivery_id)` da nombre y teléfono solo a participantes de un envío activo; `private_voice_calls` admite `delivery_id` (con `trip_id` nulo); la Edge `zego-call` acepta `deliveryId` en `prepare`.
- `driver_profile_for_viewer` devuelve `full_name` solo si el que mira tiene un viaje o envío activo con ese conductor.
- La llamada por internet sigue el interruptor `zego_calls_enabled`.

## Pantalla del repartidor

La pantalla del repartidor para pedidos de restaurante ya sigue el flujo del taxi:

- barra «Al local · Recoger · En camino · Entrega»;
- Waze, Llamar y Chat;
- «Navegar» dentro de la app: al local mientras está aceptado y al cliente después de recoger; se oculta al tocar «Llegué al local» o «Llegué con el cliente»;
- «Llegué con el cliente».

El propietario la usa como referencia. No cambiarla sin pedido.

## Reparto del pedido: precio fijo, un repartidor a la vez (2026-12-19)

Pedido del propietario: la solicitud de restaurante es de precio fijo, sin «Pedir más por este viaje», se ofrece a un repartidor cada 30 segundos y, si no contesta o rechaza, pasa al siguiente. No debe quedarse en la bandeja.

- Interruptor por alcance `marketplace_fixed_dispatch_enabled`: Prueba encendido, Producción apagado. Apagado = como antes (el pedido se muestra a todos y gana el primero).
- Encendido: al crear la entrega, `delivery_requests.dispatch_style = 'sequential'`. `delivery_fixed_dispatch_advance_v1` ofrece el turno al repartidor libre más cercano con permiso `market` durante `app_settings.fixed_dispatch_seconds` (30 s). Turnos en `delivery_dispatch_attempts`; el cron `delivery-fixed-dispatch-tick` (cada 5 s) vence turnos y pasa al siguiente. Si nadie acepta en una vuelta, a los 30 s empieza otra desde el más cercano. El pedido no se cancela solo.
- `available_deliveries_for_driver_v2` solo devuelve el pedido al repartidor de turno; `claim_delivery` exige el turno vigente. La app toma el plazo de `my_delivery_fixed_attempts_v1` y la X llama a `driver_decline_delivery_fixed_dispatch_v1`.
- La tarjeta de restaurante nunca muestra «Pedir más» (con o sin interruptor) y conserva «TARIFA DEL PEDIDO». Los pedidos uno a uno no se listan en «Solicitudes».
- «Solicitar repartidor» del portal del local ya era precio fijo uno a uno (va por `ride_requests`) y no cambia.

## Empresas de envíos (2026-12-24)

Una empresa de paquetes usa el mismo portal, sin menú ni pedidos:

- **Panel:** crear el local con el tipo «Empresas de envíos» (`companies`) y su ubicación. En «Servicios y tarifas», «Solo solicitar repartidor», por distancia o con tarifa fija. En «Accesos», crear la cuenta.
- **Precio por distancia:** `marketplace_courier_fee_internal` cotiza Envíos a precio fijo de la ciudad.
- **Textos:** `courierWording` y `merchantNoun` (`lib/merchant_noun.dart`) dicen «empresa», «paquete» y «destinatario». No pasar por ahí lo que escribe una persona.
- **Conductor:** `lib/merchant_courier_cash.dart` arma el aviso de dinero, la hora en que está listo y la nota del local. Los dos últimos se leen de `parcel_details`: si cambia ese texto en `marketplace_merchant_request_courier`, cambiarlo también ahí.
- **Módulo de envíos en la app (2026-12-24)**, migraciones `20261226100000_modulo_envios_empresas` y `20261226110000_fotos_de_envio` (sin aplicar todavía):

- Solo comercios «companies», sin interruptor nuevo. RPC `merchant_shipment_*` y `merchant_shipments_v1`: cotizar, crear (con `client_id` contra el doble envío y código correlativo EN-1001 por comercio), lista, detalle, direcciones e informe.
- Dinero: paga la empresa o el destinatario, con o sin valor del paquete. Las apps viejas cobran bien porque se guardan las columnas de siempre; por eso, si paga la empresa, el valor no puede ser menor que el envío.
- El conductor ve contacto de recogida, qué es, tamaño, referencia y nota.
- Fotos al recoger y al entregar en TODO envío (`service_mode='parcel'`), de empresa o pedido en la app; no en viajes, fletes ni «Solicitar repartidor» de restaurante. Solo cámara; si no puede, queda el motivo. El servidor no las exige.
- Quién ve cada foto (lo hace cumplir el servidor): empresa (sus envíos) y administrador con permiso, las dos; pasajero que pidió el envío y destinatario del enlace, solo la de entrega al terminar.
- Seguimiento público del envío con lo que paga quien recibe; la foto se firma con la Edge `shipment-proof`.

**No tiene todavía:** varias entregas en un recorrido, cuenta mensual ni código de entrega.

## Local: aceptar, asignar, cancelar y cobrar (2026-12-23 y 24)

- **Alarma:** un pedido nuevo tapa el portal y suena en bucle hasta aceptarlo (`lib/restaurant_order_alarm.dart`). Con la app cerrada avisa `merchant-push`.
- **Asignación automática o manual** por local, desde Inicio. Todos parten en manual.
- **Pago al retirar:** el repartidor confirma que pagó; el local ya no libera el pedido.
- **Cancelar con motivo:** el cliente recibe el aviso. El reembolso de Mercado Pago es automático solo con `marketplace_auto_refund_enabled` (ver abajo, «Devolución al cancelar el local»); apagado, lo hace el administrador principal desde el panel (`admin-order-refund`).
- **Balance por país:** en Chile el local transfiere a la cuenta de Express (`express_settlement_accounts`) y sube comprobante. En Bolivia sube su QR y Express le paga cada lunes, descontando la comisión del efectivo.
- **Cuentas:** solo se crean en el panel. Entrada con correo o Google.
- **Menú propio:** `expressviajes.online/local/<nombre>` (`marketplace_merchants.share_slug`, `lib/local_store_page.dart`).
- **Acceso del administrador:** «Ir al panel del restaurante» entra 30 minutos con una cuenta temporal del entorno elegido (`admin-restaurant-access`). Al vencer se cierra la sesión, también si la página estaba cerrada o dormida.

## Devolución al cancelar el local (preparada 2026-12-27, sin aplicar ni publicar)

Migración `20270102000000_devolucion_automatica_mercado_pago`. Solo pedidos pagados con el Mercado Pago del local y con `marketplace_auto_refund_enabled` (Prueba encendido, Producción apagado). El reembolso real está sin probar.

- **Sin repartidor:** `marketplace_merchant_cancel_order_v1` anota la devolución en `processing`. **Con repartidor:** el local elige (`p_refund` `yes` / `no`), una sola vez; una app antigua la deja en `pending` para Express.
- **Envío:** `marketplace-refund-worker` (llamada por la base y por el cron `marketplace-refund-tick`). La lógica está en `supabase/functions/_shared/merchant_refund.ts`, compartida con `admin-order-refund`.
- **«Devuelto»** solo con confirmación de Mercado Pago (también por `merchant-mercadopago-webhook`). En proceso se consulta cada 15 min y, pasado un día, cada hora con un aviso.
- **Fallos:** sin respuesta se reintenta (1, 2, 5 y 10 min) y al quinto fallo seguido queda `failed`; un rechazo queda `failed` al momento. El administrador recibe el motivo y puede reintentar desde el panel.

## Diseños aprobados

- Lienzo «Métodos de pago Express Delivery»: https://claude.ai/artifact/75Xk2g47TACfqdpkBrerQv
- Prototipo «Pago con transferencia», aprobado con «Listo así mismo y que los cambios de estado se hagan en tiempo real»: https://claude.ai/artifact/QC6jDCd1RMtHzXeAhbJd5u

## Historial de PRs del módulo (diciembre)

| PRs | Cambio |
|---|---|
| #924–#928 | Portal de restaurantes rediseñado |
| #927 | Métodos de pago por local, cuentas bancarias y comprobantes |
| #929 | El despacho de Prueba hereda el entorno del pedido |
| #930 | Editor de producto |
| #931 | Mercado Pago por restaurante |
| #932 | Comisión de Express |
| #935–#940 | Solicitar repartidor, mapa en vivo para el local y ruta del repartidor |
| #939 | Llamar sin llamada por internet |
| #961 | Ícono del carrito |
| #962–#964 | Transferencia por pasos, tiempo real, arreglo de la entrega y repartidor automático |
| #965 | Sin chat en el local |
| #966 | Volver al pedido al recargar |
| #967 | Datos bancarios con cuenta cliente y local |
| #968 | Seguimiento igual al taxi |
| #1129, #1131, #1137, #1138 | Pago con Mercado Pago dentro de la app y pedidos en curso a la vista |
| #1139, #1144–#1146 | Boleta, cuentas solo desde el panel, compartir seguimiento y menú propio |
| #1149–#1153 | Alarma, asignación, cancelar, avisos, balance por país y «Pedidos y viajes» |
| #1156, #1166 | Carga con la forma de Inicio y acceso temporal del administrador |
