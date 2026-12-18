# Segunda prueba del mototaxi por WhatsApp

**Estado:** Guion acordado. Los casos nuevos no están desplegados. El piloto anterior quedó cerrado después de verificar los tres avisos. No habilitar producción, cargos ni QR reales con este guion.

## Preparación
- Un pasajero y un conductor de Prueba, un viaje a la vez. Reiniciar solo el saldo ficticio del pasajero de la prueba antes del recorrido.
- Bolivia: cargo de prueba de 2 BOB. Si se reutiliza Iquique, mantener su tarifa CLP, simular el cargo y QR de 2 BOB con datos aislados, sin deuda ni transacción real.
- No tocar 7880, OTP ni los viajes reales. El 6085 solo se reabre para una ventana de prueba explícita. Conservar la ventana de WhatsApp desde el último mensaje entrante del pasajero.

## Recorrido y aceptación
1. Pedir un mototaxi con dos pines, revisar precio y confirmar. WhatsApp: «Listo, envié tu solicitud a los conductores disponibles en tu zona». Botón «Ver mi viaje». En la vista de un pedido cancelable, ofrecer «Cancelar viaje».
2. Cancelar el primer pedido mientras sigue buscando. Confirmar: «Tu viaje fue cancelado sin costo». No debe existir deuda, y el pasajero puede pedir otro.
3. Pedir otro. El conductor acepta y WhatsApp muestra nombre, marca, modelo, color y placa del vehículo confirmado en Express. No inventar datos si no están disponibles. Mientras va a recogerlo, la opción de cancelar muestra: «Tu conductor ya va en camino. Si cancelas, quedarán Bs 2 pendientes», con «Confirmar cancelación» y «Seguir con el viaje». Tocar primero «Seguir con el viaje»: el viaje continúa y no aparece deuda. Volver a cancelar y ahora confirmar: se cancela y se registra un solo cargo ficticio de Bs 2, incluso con doble toque o reintento.
4. Hacer un tercer pedido. Tras confirmar la tarifa, mostrar cargo, motivo, fecha y hora local y referencia de origen/destino del viaje cancelado. Dar «Pagar por QR». No enviar el nuevo pedido a conductores antes del pago confirmado; generar QR ficticio no equivale a pagar. Simular pendiente, éxito y repetición de la misma confirmación. Solo el éxito debe saldar el saldo una vez y permitir volver a confirmar el pedido.
5. Completar el recorrido. Confirmar nuevo pedido, conductor acepta, marca «Llegué», pasajero recibe el PIN de abordaje ya emitido por Express y el conductor lo ingresa. Debe llegar «Tu viaje ha iniciado. Ya vas rumbo a tu destino». Al finalizar, llega el agradecimiento. Sin botón de cancelación con cargo en un viaje iniciado.

## Reglas para implementar antes de reabrir
- Cargo solo si hay un conductor asignado, se notificó al pasajero que iba en camino y el pasajero confirmó explícitamente el cargo mostrado. No basta con que el conductor aceptara: verificar el aviso por WhatsApp; si no se puede comprobar, no se cobra. Distinguir Meta aceptado vs entregado: usar confirmación de entrega, no solo HTTP 200. Hace falta correlacionar los estados de entrega con el aviso.
- Si el conductor acepta entre que se abrió una cancelación gratis y se tocó confirmar, el bot debe recalcular y, de corresponder, mostrar el cargo para una nueva confirmación. Nunca convertir un botón de cancelación gratis en aceptación de un cobro.
- Cancelación, registro de deuda y exclusión del despacho deben ser validados por el servidor; una deuda por viaje cancelado. Validar el pago QR real únicamente por comprobación del proveedor y usar identificadores de pago idempotentes. No usar capturas como comprobación. El guion usa exclusivamente simulación y no aprueba un proveedor ni el cobro en producción.
