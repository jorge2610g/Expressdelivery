# Avisos del viaje por WhatsApp · únicamente Prueba, Iquique

El pasajero originó y confirmó el viaje en el bot. Solo al número verificado vinculado a ese viaje. No cambia OTP, 7880, ni viajes ajenos al piloto.

| Estado real en Express | Aviso, una vez por transición confirmada |
| --- | --- |
| `trips.status = driver_arriving` al aceptar/asignarse y salir hacia recogida | «Tu conductor [nombre] va en camino. Mototaxi [modelo/color si están disponibles], placa [placa verificada]». |
| `driver_waiting`, marcado por conductor conforme a las reglas vigentes | «[Nombre] llegó a tu punto de recogida. Tu código de abordaje es [PIN]. Compártelo solo cuando estés frente al conductor y hayas comprobado la placa». |
| `completed` | «Tu viaje finalizó. ¡Gracias por viajar con Express! Aquí estamos si necesitas otro mototaxi». |

Identidad desde la asignación persistida y `users.full_name`. Usar `driver_vehicles.plate` del vehículo asociado a esa asignación; si no existe una asociación inequívoca, omitir la placa, no adivinar. El código es el `trips.boarding_pin` que ya verifica `start_trip_with_pin`, nunca un código nuevo ni el de inicio de sesión. No exponer en aceptación, consultas libres, logs ni persistirlo en el aviso pendiente. Leerlo justo antes de enviar y solo mientras el mismo conductor esté esperando, viaje y destinatario coincidan y el código siga siendo válido. Si el viaje ya empezó, descartar aviso de llegada atrasado.

Guardar el timestamp del último mensaje entrante validado y calcular la ventana a partir de ese dato (actualización monótona, sin reinicio por mensajes emitidos ni reintentos). Revalidar la ventana al enviar. Si el viaje sigue pendiente 15 minutos antes de vencer, un aviso con respuesta interactiva «Ver mi viaje» por viaje, sin bucles ni marketing. Responder al botón con el estado actual y actualizar ventana solo por recepción real. Fuera de ventana, sin envíos del piloto; el viaje sigue funcionando y el estado sigue disponible bajo demanda.

Implementación pendiente: la transición y el registro del aviso deben ser atómicos, con outbox interno limitado a viajes por WhatsApp de Prueba. No bloquear actualización del viaje con una llamada a Meta. Consumidor con control de duplicados y nueva validación del viaje, conductor, asociación del número y ventana antes de cada envío. Identificador único por viaje y evento de asignación/estado; no reenviar sin reconciliar resultados ambiguos. El PIN no se transporta en la cola. No sustituir ni reutilizar la plantilla OTP. No activar en producción.

Validación: un viaje de prueba con conductor aceptando, llegando, iniciando con el PIN real y finalizando; medir los tres avisos y probar repetición de evento, PIN incorrecto, mensaje fuera de ventana, llegada atrasada y conductor reasignado antes de la recogida. Estos avisos todavía no están implementados ni desplegados.
