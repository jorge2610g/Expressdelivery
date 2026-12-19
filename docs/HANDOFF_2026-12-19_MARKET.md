# Traspaso Express — 2026-12-19 (Market / Express Delivery)

Documento de traspaso para otra sesión de Claude. Leer junto con:

- `CLAUDE.md` (reglas permanentes del propietario; manda sobre todo).
- `AGENTS.md` (arquitectura y publicación).
- `docs/CURRENT_STATE_HANDOFF_20261027.md` (estado operativo al 2026-12-18: builds, migraciones y pendientes).

Este archivo agrega lo hecho del 2026-12-18 al 2026-12-19 y el trabajo en curso.

## 1. Datos básicos

| Cosa | Valor |
|---|---|
| Repos | `jorge2610g/Expressdelivery` (web y app `com.express.usuario1`) y `jorge2610g/Adminexpress` (panel) |
| Rama de trabajo | `claude/upbeat-brahmagupta-bjo6oh`. Tras cada unión: `git checkout -B <rama> origin/main` y `git push --force-with-lease` |
| Supabase | proyecto `zgpijrznvaskgcmauwxx` |
| Web | `https://expressviajes.online/` (confirmar con `/version.json`) |
| Panel | `https://admin.expressviajes.online/` |
| Flutter | `/home/user/fl/flutter/bin` |
| Zona Trinidad (BO) | `a6a6b163-77ee-454e-bc24-494748f6653d` |
| Zona Iquique (CL) | `c3fb9bfd-22b9-49e3-94fc-3b9f98fe5e89` |
| Último APK | 1.6.16+205, obligatorio en Producción desde el 2026-12-18. El siguiente build es el 206 y solo se genera con «genera APK» |

**Flujo de publicación (regla 3 de CLAUDE.md):**

1. Rama de trabajo.
2. PR en borrador.
3. `gh api -X POST repos/.../pulls/N/ccr/ready_for_review`.
4. Esperar CI verde.
5. Unir con `gh api -X PUT .../pulls/N/merge -f merge_method=squash`.
6. Aplicar la migración con `apply_migration` si la hay.
7. Comprobar `version.json`.
8. Informar en español.

Las migraciones aplicadas no se editan: cada cambio de base de datos es un archivo nuevo. Probar antes cada cambio en `execute_sql`, terminando en `raise exception 'PRUEBA …'` para que se revierta. Para simular un usuario: `set_config('request.jwt.claims', …)` + `set local role authenticated`.

## 2. Cuentas de Prueba usadas

| Cuenta | Uso |
|---|---|
| `pasajero@gmail.com` (uid `c787db2e-b81d-473f-af55-c9044cb62d32`) | Cliente de los pedidos de Prueba. También es encargado (`manager`) del local **Pizza Tattu** (`merchant_id 8fdf5840-2bf3-43fc-b7d5-09ba541c9cc4`, Iquique). Por eso hubo el fallo de la sección 4.4 |
| Repartidor de Prueba (uid `f1c8b3cf-880e-4675-aca8-58ee3ae2fd9f`) | Jorge Luis Carrillo Alvarez, «Express Moto» |

## 3. Unido y publicado (2026-12-18 / 19)

| PR | Qué |
|---|---|
| #959 | Cupón automático de primer viaje |
| #960 (+ Adminexpress #345) | Portada por zona según el entorno (interruptores de zona Prueba/Producción) |
| #961 | Ícono del carrito centrado |
| #962 | Flujo de transferencia del local. Migración `market_transferencia_flujo_local`. En BO la etiqueta es «QR · Pago automático con QR» (el disparador `marketplace_prepare_global_qr_order` convierte transferencia en QR VeriPagos en BO) |
| #963 | Seguimiento en vivo. Tabla `marketplace_order_live` en `supabase_realtime`, llenada por los disparadores `zz_marketplace_order_live` en pedidos y mensajes. Tarjeta de transferencia del cliente (datos con «Copiar», subir comprobante, rechazo y «Verificando tu pago») y pasos 1-3 del local. Migración `market_pedido_en_vivo` |
| #964 | **Arreglo «Entregar pedido»**: `payment_transactions_method_check` no aceptaba `transfer`. Añade `marketplace_orders.preparing_at`, la función `marketplace_auto_dispatch_prepared()` y la tarea cron `market-auto-dispatch-prepared` (cada minuto): a los 15 min en `preparing` el pedido pasa a `searching_driver` y se crea su `delivery_request`. Migración `market_entrega_transferencia_y_auto_repartidor` |
| #965 | Panel del local sin «Chat con el cliente» (ver detalle abajo). Widget `lib/widgets/express_active_card.dart` (`ExpressActiveCard`, extraído de `_ActiveCard` de `video_style_home.dart`) |
| #966 | Al recargar, el cliente vuelve al seguimiento de su pedido y no al mapa de taxi (ver detalle abajo). Sin Waze en el seguimiento del cliente; tira de etapas dentro de la tarjeta (Pedido → Preparando → Repartidor → En camino → Entregado). Migración `passenger_home_sin_pedidos_restaurante` |
| #967 | `marketplace_merchant_send_bank_account` guarda el mensaje `bank_details` directamente como `merchant`. Antes llamaba a `marketplace_send_order_message`, que elegía primero el rol cliente cuando la cuenta es cliente y local a la vez. Migración `market_datos_bancarios_como_local` |

Detalle de #965:

- Se quitó «Chat con el cliente».
- Hay una tarjeta «Estado del pedido» con frases del sistema.
- El comprobante solo se ve en `_transferStepCard`, junto a «Sí, recibí el pago» y «No llegó».
- En Preparando aparece el aviso «Se buscará repartidor automáticamente a los 15 min», con los minutos que faltan.

Detalle de #966:

- `passenger_home_state_v2` (las dos firmas) excluye los `delivery_requests` con `marketplace_order_id`.
- En la app, `lib/tracked_market_order.dart` contiene:
  - `passengerActiveDeliveryOrNull`.
  - La persistencia del pedido en seguimiento en SharedPreferences, clave `tracked_market_order_id_v1`.
  - `restorableTrackedMarketOrder`.
- `connected_experience.dart` reabre Delivery con `restoreMarketOrderId`.

Último despliegue web verificado: commit `bd0f520` (#966), 2026-12-19 06:53 UTC. El #967 era solo de base de datos.

## 4. Flujo vigente de pago con transferencia (Iquique / CL)

1. El cliente elige transferencia y el pedido queda en `awaiting_merchant` / `awaiting_merchant`.
2. El local toca «Enviar estos datos al cliente» (cuenta guardada en `marketplace_merchant_bank_accounts`). El pedido pasa a `awaiting_transfer` / `awaiting_receipt` y se guarda un mensaje `bank_details`.
3. El cliente ve los datos y sube la foto del comprobante con `marketplace_send_order_message` tipo `receipt`. El pedido pasa a `payment_review` / `under_review` con `transfer_receipt_url`.
4. El local aprueba con `marketplace_review_transfer`. Aprobado = `preparing` (pagado). Rechazado = vuelve a pedir comprobante.
5. A los 15 min en `preparing`, la tarea cron lo pasa a `searching_driver` (o antes, si el local lo marca listo).
6. El repartidor acepta, recoge y entrega con `advance_delivery_v2`. Al entregar se inserta un `payment_transactions` con `method='transfer'` (arreglado en #964).

Todo se actualiza en tiempo real con `marketplace_order_live`. En el cliente el canal es `market-order-{id}`; en el local, el filtro es por `merchant_id`.

En Trinidad (BO) no hay transferencia manual: se usa QR automático (VeriPagos `global_qr`) y efectivo. Iquique usa Mercado Pago, transferencia y efectivo.

Pedido de Prueba #6BF18D (`6bf18daa-…`): entregado correctamente el 2026-12-19 15:01 UTC después de los arreglos.

## 5. Seguimiento del cliente igual al taxi (PR #968, en publicación)

Pedido del propietario (2026-12-19), con sus palabras: el seguimiento del pedido del **cliente** debe ser **exactamente el mismo flujo y las mismas pantallas que un viaje de taxi**, con datos distintos:

- **Restaurante:** el repartidor va al local, recoge y entrega al cliente.
- **Taxi:** el conductor va al usuario, lo recoge y lo lleva al destino.
- **Envío:** recoge, entrega al destinatario y finaliza.

Lo que pidió en concreto:

- «No quiero que te inventes tarjetas ni módulos».
- Mapa a pantalla completa con la ruta **por calles** (hoy es una línea recta).
- Botón o forma de pantalla completa del mapa.
- La misma tarjeta del viaje de taxi del pasajero (`_PassengerActiveTripCard` en `lib/video_style_home.dart`, alrededor de la línea 25048).
- Llamar y Chat iguales al taxi (llamada usuario a usuario). El chat del pedido puede usar `ServiceChatPage(deliveryId: order['delivery_request_id'])`.
- Sin Waze para el cliente.
- Se mantienen visibles las etapas del pedido.
- La información del local, los productos, el pago y los datos bancarios va debajo, en la misma hoja.

Implementado en el PR #968 con `lib/widgets/express_trip_card.dart` (`ExpressTripCard`, extraído de `_PassengerActiveTripCard`), mapa a pantalla completa con hoja deslizable, ruta por calles (`ExpressMapProvider.drivingRoute`) y botón de pantalla completa.

Limitaciones:

- `driver_profile_for_viewer` no devuelve el nombre ni el teléfono del repartidor: la tarjeta dice «Tu repartidor» y Llamar solo aparece si llega el teléfono.
- La llamada por internet del taxi depende de `trips`; el pedido usa `tel:`.

Guía original:

- Reutilizar el helper de ruta por calles del taxi (`_refreshPassengerActiveRoadRoute` / `passengerActiveRoadRoute`, `video_style_home.dart` ≈7097).
- Extraer la parte visual de `_PassengerActiveTripCard` a un widget público sin cambiar cómo se ve el taxi.
- Usarlo en `_DeliveryOrderTrackingPage` / `_buildThemed` (`lib/express_delivery_v2_page.dart`).
- Prueba de contrato en `test/market_transfer_flow_contract_test.dart`.
- Después: PR, CI, unir y comprobar `version.json`.

La pantalla del **repartidor** para pedidos de restaurante (barra «Al local · Recoger · En camino · Entrega», Waze/Llamar/Chat, «Llegué con el cliente») ya sigue el flujo del taxi y el propietario la usa como referencia. No tocarla.

## 6. Pendientes abiertos (no empezar sin preguntar)

1. Activar Market en Trinidad y la configuración de pagos de Antojos: se preguntó en qué entorno y no hubo respuesta.
2. Pizza Tattu debe conectar su Mercado Pago (lo hace el local).
3. Pregunta antigua sin responder: otro cupón del 30%.
4. Los del handoff del 12-18:
   - PRs abiertos #909, #880 y #879.
   - Migración `20261023120000` sin aplicar (falta el secreto de Vault `driver_approval_service_role_key`).
   - Edge Functions temporales `didit-id-test`, `tmp-tutorial-upload` y `whatsapp-check`.
   - Advisors de seguridad.
   - GPS real sin validar.
5. El flujo Market (transferencia, seguimiento, recarga, despacho automático) está comprobado en CI y con pruebas en la base de datos; en teléfono solo lo ha probado el propietario en la web. No hay APK con estos cambios.
6. El workflow programado «Express Runtime Monitor» ya fallaba antes de estos cambios y no tiene relación con ellos.

## 7. Diseños de referencia (artefactos)

- Lienzo «Métodos de pago Express Delivery»: https://claude.ai/artifact/75Xk2g47TACfqdpkBrerQv
- Prototipo interactivo «Prototipo: pago con transferencia» (aprobado por el propietario: «Listo así mismo y que los cambios de estado se hagan en tiempo real»): https://claude.ai/artifact/QC6jDCd1RMtHzXeAhbJd5u
