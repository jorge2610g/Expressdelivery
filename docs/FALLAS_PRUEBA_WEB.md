# Fallas anotadas por el propietario al probar la web

Se anotan mientras prueba y se corrigen todas juntas cuando lo pida. Cada arreglo se hace también en la maqueta.

## Pasajero

1. **El descuento no dice de qué es** (2026-12-22, tarjeta de la ruta). Con «Billetera» elegida se ve «Pagarás $ 65 · −$ 1.535» y debajo «Disfruta los cupones disponibles», sin decir de dónde salen los $ 1.535.
   - Comprobado: en ese caso no era un cupón, era el saldo de la billetera (la cuenta de Prueba tiene $ 1.535).
   - Causa: `_fixedPrice` en `lib/passenger_route_card.dart` suma cupón y billetera en una sola etiqueta sin nombre. El cupón automático solo muestra «Cupón aplicado · −monto»; que es el de primer viaje lo dice un aviso de 6 segundos.
   - Decisión del propietario (2026-12-22): en la fila de pago, al lado de «Billetera», se dice cuánto se descuenta de la billetera, para que el cliente sepa que sale de su saldo. Ejemplo: «Billetera · se descuentan $ 1.535 de tu saldo».
   - Propuesto, sin confirmar: el cupón también con su nombre («Cupón de primer viaje · −$ X») y con qué se paga el resto («Faltan $ 65 en efectivo»).

## Conductor y pasajero

2. **Las tarjetas de viaje no deben tener scroll interno** (2026-12-22, video 65900, «Esperando al pasajero»). Regla del propietario: la tarjeta crece con su información, sube completa y baja completa. Al cambiar de alto, el mapa se vuelve a centrar en el punto A, el punto B y la ruta, en el espacio que queda libre.
   - Causa: cada tarjeta tiene un alto máximo fijo y lo que no cabe se desliza por dentro.
   - Conductor, servicio en curso (viaje, envío, restaurante, súper): máximo 64 % (`lib/video_style_home.dart`, `hasActiveDriverService`) y `DriverFadeScroll` en `lib/driver_service_card.dart`.
   - Conductor, solicitud nueva y espera de confirmación: máximo 62 % (`driverRequestCardMaxShare`, `lib/driver_request_card.dart`).
   - Conductor, calificación pendiente e Inicio: máximos 62 % y 78 %.
   - Pasajero, viaje en curso: máximo 72 %; buscando: 76 %; elegir precio: 84 % (se desliza la hoja entera).
   - Mapa del pasajero: hoy solo se desplaza (`shiftMapForPanelChange`); debe volver a encuadrar A, B y la ruta como ya hace el conductor (`_fitServiceRoute`).
   - Ayuda a que quepa: en «Esperando al pasajero» la recogida y el pago mixto salen dos veces; dejarlos una sola vez (por confirmar).
   - Límite: con letra muy grande o pantalla muy baja puede no caber todo; solo ahí se permite deslizar, para no perder botones.
   - No aplica a las listas (solicitudes activas, ofertas recibidas), que pueden tener muchas filas.
