# Fallas anotadas por el propietario al probar la web

Se anotan mientras prueba y se corrigen todas juntas cuando lo pida. Cada arreglo se hace también en la maqueta.

## Pasajero

1. **El descuento no dice de qué es** (2026-12-22, tarjeta de la ruta). *Corregido (PR #1102).* Con «Billetera» elegida se ve «Pagarás $ 65 · −$ 1.535» y debajo «Disfruta los cupones disponibles», sin decir de dónde salen los $ 1.535.
   - Comprobado: en ese caso no era un cupón, era el saldo de la billetera (la cuenta de Prueba tiene $ 1.535).
   - Causa: `_fixedPrice` en `lib/passenger_route_card.dart` suma cupón y billetera en una sola etiqueta sin nombre. El cupón automático solo muestra «Cupón aplicado · −monto»; que es el de primer viaje lo dice un aviso de 6 segundos.
   - Decisión del propietario (2026-12-22): en la fila de pago, al lado de «Billetera», se dice cuánto se descuenta de la billetera, para que el cliente sepa que sale de su saldo. Ejemplo: «Billetera · se descuentan $ 1.535 de tu saldo».
   - Hecho: «Billetera Express · −$ 1.535 de tu saldo · $ 65 en efectivo», y el cupón con su nombre («Cupón de primer viaje · −$ X»).

## Conductor y pasajero

2. **Las tarjetas de viaje no deben tener scroll interno** — *corregido: conductor (PR #1101) y pasajero (PR #1102)* (2026-12-22, video 65900, «Esperando al pasajero»). Regla del propietario: la tarjeta crece con su información, sube completa y baja completa. Al cambiar de alto, el mapa se vuelve a centrar en el punto A, el punto B y la ruta, en el espacio que queda libre.
   - Causa: cada tarjeta tiene un alto máximo fijo y lo que no cabe se desliza por dentro.
   - Conductor, servicio en curso (viaje, envío, restaurante, súper): máximo 64 % (`lib/video_style_home.dart`, `hasActiveDriverService`) y `DriverFadeScroll` en `lib/driver_service_card.dart`.
   - Conductor, solicitud nueva y espera de confirmación: máximo 62 % (`driverRequestCardMaxShare`, `lib/driver_request_card.dart`).
   - Conductor, calificación pendiente e Inicio: máximos 62 % y 78 %.
   - Pasajero, viaje en curso: máximo 72 %; buscando: 76 %; elegir precio: 84 % (se desliza la hoja entera).
   - Mapa del pasajero: hoy solo se desplaza (`shiftMapForPanelChange`); debe volver a encuadrar A, B y la ruta como ya hace el conductor (`_fitServiceRoute`).
   - Ayuda a que quepa: en «Esperando al pasajero» la recogida y el pago mixto salen dos veces; dejarlos una sola vez (por confirmar).
   - Límite: con letra muy grande o pantalla muy baja puede no caber todo; solo ahí se permite deslizar, para no perder botones.
   - No aplica a las listas (solicitudes activas, ofertas recibidas), que pueden tener muchas filas.

3. **«No se pudo solicitar el viaje» al ofertar** (2026-12-22, video 65901). *Corregido (PR #1099).* La app volvía sola a Billetera y a precio fijo.

4. **Llegan muchos avisos push seguidos** (2026-12-22, pedido de restaurante). Corregido en el PR #1103. En el último pedido salieron 11 avisos, 4 de ellos en dos décimas de segundo al recoger.
   - Pedidos: avisan dos partes a la vez, `marketplace_order_status_notification` (trigger del pedido) y `claim_delivery` / `advance_delivery` (reparto). Además la app marca «recogido» y «en camino» seguidos.
   - Viaje: al asignar y al llegar se suma el mensaje automático del chat (`trip_auto_chat_message_v1` → `notify_service_message`).
   - Quien cancela también recibe el aviso de su propia cancelación.
   - «Pedido confirmado» y «se está preparando» de una cuenta de Prueba quedan marcados como Producción: `notification_runtime_channel` no mira `marketplace_order_id`.
   - Promociones programadas en el panel: 10 al día por persona en Producción.
   - Propuesto, sin confirmar: un aviso por cambio importante.

5. **El pedido se podía calificar varias veces** (2026-12-22, foto 65902). *Corregido (PR #1101).* El botón desaparece al calificar y el servidor no acepta una segunda vez. Se quitó el botón repetido fijo de abajo. Una calificación por pedido: del comercio o de un producto.

6. **Tras cerrar sesión seguían llegando avisos** (2026-12-22, pasajero y conductor). *Corregido (PR #1101).* La app instalada no daba de baja el teléfono. El servidor ya no envía a un aparato cuya sesión se cerró (`push_close_signed_out_devices_v1`); vale para las versiones instaladas.
   - Límite: los aparatos registrados antes de este cambio quedan cubiertos cuando se abra la app una vez.

7. **Para colgar una llamada había que tocar dos veces** (2026-12-22, video 65903; viaje, envío, restaurante y súper). *Corregido (PR #1101), web.* Al cancelar antes de que contesten, debajo quedaba la pantalla de espera de Zego y el otro teléfono seguía sonando. Ahora se usa la función de cancelar de Zego y solo hay una pantalla.

8. **Se podía marcar «Llegué», recoger y entregar desde lejos** (2026-12-22, foto 65909). *Corregido (PR #1101) con interruptor* `service_arrival_radius_enabled`, por entorno, país y zona, apagado en todas partes. Encendido, exige estar a menos de 200 m (`app_settings.service_arrival_radius_m`). Vale para restaurante, súper y envíos; no para viajes de pasajeros. Lo exige el servidor, también en las versiones instaladas.

9. **«Entregar pedido» preguntaba antes de pedir el código** (2026-12-22, video 65916). *Corregido (PR #1101).* Pide el código directo y, con el sexto dígito correcto, se entrega solo. Si no coincide, se borra para escribirlo otra vez.

10. **Error técnico en «Seguimiento del pedido» al perder la conexión** (2026-12-22, foto 65917). *Corregido (PR #1101).* Se ve el esqueleto y se reintenta solo cada 3 segundos; si ya había datos, se quedan. Igual en inicio, local y lista de pedidos de Restaurante y Súper.

11. **Un mensaje del chat se veía dos veces** (2026-12-22, foto 65919). *Corregido (PR #1101).* Se guardaba una sola vez: al enviar, el chat vuelve a cargar la lista y a la vez llega el mismo mensaje en vivo, y se dibujaban los dos. Corregido en el chat del servicio, el del local y los dos de soporte, y en la lista de ofertas.

12. **El conductor veía «Califica al repartidor»** (2026-12-22, video 65926). *Corregido (PR #1102).* La barra decía «cliente», pero la ventana usaba siempre el texto del cliente. Ahora: el conductor califica al pasajero, al cliente o al cliente del envío; el pasajero, a su conductor o repartidor.
   - Además, el servidor mezclaba los dos papeles de una misma cuenta. Ahora cada modo pide calificar solo lo suyo (`pending_rating_service_v2`).

13. **Demasiados avisos push por pedido** (2026-12-22). *Corregido en el servidor (PR #1103); vale también para las apps instaladas.* Un pedido manda 5: confirmado, preparando, repartidor asignado, en camino y entregado. El saludo automático del conductor ya no manda push y quien cancela no recibe su propia cancelación. Los avisos se siguen guardando en la app.
   - Al cerrar sesión, el teléfono se da de baja antes del siguiente aviso (migración `20261223120000`, aplicada).

14. **Al llegar con el pedido, el cliente no recibía aviso** (2026-12-22). *Corregido en el servidor (PR #1104).* En restaurante y súper, «Llegué con el cliente» solo cambiaba la pantalla del repartidor. Ahora manda «Tu repartidor ya está afuera», una vez por pedido. En viajes ya se enviaba «Tu conductor llegó».
