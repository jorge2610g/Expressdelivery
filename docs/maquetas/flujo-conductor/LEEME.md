# Maqueta del conductor, pantalla por pantalla

Pedido del propietario (2026-12-22). Va aparte de la del pasajero (`../flujo-pasajero/`). Es solo diseño: no es código de la app ni se publica en la web.

**Cómo se trabaja:** primero se recrea cada pantalla tal como está hoy en la app, sin inventar nada; el propietario dice qué cambiar; se rediseña en la maqueta; y solo con su aprobación pasa a la app.

## Estado

| # | Pantalla | Código hoy | Estado |
|---|---|---|---|
| 1 | Inicio (mapa, en línea, ganancia de hoy, menú) | `lib/video_style_home.dart` (`DriverMapHome`, `_DriverBottomPanel`), `lib/connected_experience.dart` (`_DriverShell`) | Rediseñada con el modelo A en la maqueta principal; falta el visto bueno final para pasarla a la app |
| 2 | Solicitudes: la lista, cada solicitud que llega, la oferta y la espera | `_showDriverRequests`, `_DriverRequestPopup`, `_DriverOfferWaitingOverlay` (`lib/video_style_home.dart`) | Rediseñada en la maqueta principal; falta el visto bueno |
| 3 | (va junto con la 2) | | |
| 4 | Viaje en curso y navegación | `_DriverActiveTripCard`, `lib/driver_navigation.dart` | Pendiente |
| 5 | Pedido de restaurante y envío | `_DriverOrderTripCard` | Pendiente |
| 6 | Historial | `lib/express_account_pages.dart` (`_DriverHistoryPage`) | Pendiente |
| 7 | Ganancias | `_DriverEarnings` | Pendiente |
| 8 | Billetera, recargas y retiros | `ExpressWalletPage`, `lib/driver_withdrawal_card.dart` | Pendiente |
| 9 | Perfil, vehículo y documentos | `ExpressProfileHubPage`, `lib/driver_setup.dart` | Pendiente |
| 10 | Menú: retos, referidos, tutoriales, permisos y ventana flotante | `lib/benefits_page.dart`, `lib/driver_tutorials_page.dart`, `lib/driver_permissions_page.dart`, `lib/driver_floating_offers.dart` | Pendiente |

## Pantalla 1: Inicio, modelo A

- **Arriba, flotando:** menú, ganancia de hoy (abre el resumen) y estado. Debajo, a la derecha, «Tutoriales» con el número de videos nuevos (el propietario pidió conservarlo) y, a la izquierda, solo en moto, «Modo Express» o «Modo Plus».
- **Mapa:** ocupa toda la pantalla, con el calor en colores y el punto azul. A la derecha, la brújula (siempre visible, su aguja gira con el mapa y al tocarla alterna «norte arriba» y «rumbo arriba», como hoy) y, debajo, «Mi ubicación».
- **Abajo, una sola barra según el estado:** «Ponerme en línea», «Buscando viajes», «Solicitudes» con su número o «Aprobación pendiente». Encima, si corresponde, «Califica al pasajero» y el aviso de lluvia.
- **Barra inferior flotante**, como la del pasajero. «Tutoriales» está también en el menú.
- Colores: la paleta única del pasajero.
- Falta dibujar: el viaje programado aceptado y los anuncios del panel de administración, que en la app se conservan.

## Pantalla 2: Solicitudes

- **Lista:** se abre al tocar «Buscando viajes» o «Solicitudes» en Inicio. Junta viajes, envíos y pedidos de restaurante con servicio, distancia hasta la recogida, precio, recogida, destino, kilómetros, minutos y pago. Tocar una abre su detalle; al cerrarlo se vuelve a la lista. Como hoy, los viajes de precio fijo por turno no se listan: solo llegan como aviso.
- **Llega una solicitud:** el mapa deja el calor y muestra la ruta: punteada hasta la recogida y llena de A a B. Se ocultan los botones del Inicio.
- **Tarjeta:** cuenta atrás, foto y verificado del pasajero (solo si la tiene), calificación, precio, servicio, avisos, recogida y destino, «A recoger / Viaje / Pago» y botones.
- **Ofertado (30 s):** «Pedir más por este viaje» suma 250, 500 o 750 pesos (en Bolivia, Bs 1, 2 o 3); el botón pasa de «Aceptar» a «Contraofertar». Sin cupón ni billetera.
- **Precio fijo (15 s, turno del servidor):** solo aceptar o rechazar. Precio en verde y contador en rojo. Variantes: cupón, viaje gratis y billetera. El pago mixto de hoy usa el mismo aviso, con su texto.
- **Programado:** etiqueta con la hora; si falta más de una hora, el contador dice «Abierta».
- **Lluvia, viaje en espera, envío y pedido de restaurante:** los mismos textos y reglas de hoy.
- **Espera:** 30 s con «Tu oferta: …» (el monto es nuevo; el resto del texto es el de hoy) y todo lo demás bloqueado.
- Abierta desde la lista, el contador muestra lo que le queda a la solicitud, no los segundos del aviso.
- Solo en la maqueta: el contador vuelve a empezar para poder mirar la pantalla; en la app, al llegar a 0 se cierra. El mensaje punteado «Viaje asignado…» no va en la app.
- El botón «Ofertar otro monto» de `_DriverRequestsInbox` (`lib/connected_experience.dart`) no se dibujó porque esa pantalla no la abre nadie hoy.

## Pantalla 1: lo que tiene hoy la app (`capturas/hoy/`)

- **Arriba:** menú, cápsula «Ganancia de hoy» (abre el resumen) y estado: «Fuera de línea», «En línea», «En servicio» o «Pendiente». Debajo, «Tutoriales» y, en moto, «Modo Express» o «Modo Plus».
- **Mapa:** punto azul con la dirección hacia donde mira, zonas con más demanda («x1.5», «x3», «x4»), brújula y «Mi ubicación». Si llueve, el aviso va al lado de esos botones.
- **Panel:** fuera de línea, botón «Ponerme en línea»; en línea, «Solicitudes» con el número y el aviso de espera. También «Califica al pasajero», «Aprobación pendiente», el viaje programado aceptado y los anuncios del panel de administración.
- **Barra inferior:** Inicio, Historial, Ganancias, Billetera y Perfil. No se ve durante una oferta o un servicio.
- **No está en la maqueta:** el viaje programado aceptado y los anuncios, porque dependen de datos reales.

## Inicio: prediseños (2026-12-22)

Pedido: aprovechar todo el mapa y que se vea dónde hay más solicitudes para que los conductores vayan. En `proyecto/Inicio-modelos.dc.html`:

- **A, mapa completo:** todo flota sobre el mapa.
- **B, con escala de colores:** barra única arriba y, abajo, la escala «Menos viajes / Más viajes».
- **C, panel que sube:** resumen del día en un panel que se baja.

**Decisión del propietario (2026-12-22):** en el mapa no va ninguna cantidad, etiqueta ni tarjeta de zona. Es un mapa de calor: solo colores que brillan donde hay más viajes en ese momento, de verde a amarillo, naranja y rojo.

**Qué pasa hoy con el mapa de calor** (`my_driver_heatmap_context`): exige 3 solicitudes en 5 minutos en la misma cuadrícula de unos 440 m y, además, que tengan recargo por demanda (`demand_multiplier > 1.05`). De las 711 solicitudes de los últimos 30 días (Trinidad e Iquique, Producción y Prueba), ninguna tenía recargo, así que nunca se mostró nada. El naranja (x3) y el rojo (x4) tampoco pueden salir: el recargo máximo configurado es x1.5. Se actualiza cada 90 s.

**Propuesta, sin aplicar todavía:**

- El color sale de los viajes y solicitudes recientes de cada zona y se va apagando con el tiempo. No depende del recargo ni toca los precios.
- Como hay pocas solicitudes a la vez (en Trinidad Producción, solo 14 de 486 en 30 días coincidieron con otro pasajero cerca dentro de 30 minutos), con poco movimiento se ve un brillo suave según lo habitual a esa hora. Falta definir con el propietario cuánto tiempo cuenta como reciente.
- El servidor entrega zonas con su intensidad, nunca la dirección ni el punto exacto de un pasajero.
- Se conservan calificación pendiente, viaje programado, Modo Express/Plus, lluvia y aprobación pendiente; se dibujan en el modelo elegido.

## Ver la maqueta

https://claude.ai/artifact/GLw4nstMTvdeNeRK713n3t (privada del propietario)

## Archivos

- `generador/inicio.py`: la pantalla 1 (modelo A). `generador/solicitudes.py`: la pantalla 2. `generador/modelos.py`: los prediseños del Inicio; `generador/calor.py` pinta el mapa de calor de ejemplo. `generador/proto.py`: el marco. Usa piezas de `../flujo-pasajero/generador/`.
- `proyecto/Prototipo.dc.html`: se genera con `python3 -I docs/maquetas/flujo-conductor/generador/proto.py`; no se edita a mano.
- `capturas/`: una imagen por estado.
- Los datos (ganancias, viajes, calles) son de ejemplo.
