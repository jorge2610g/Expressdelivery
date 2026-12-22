# Maqueta del conductor, pantalla por pantalla

Pedido del propietario (2026-12-22). Va aparte de la del pasajero (`../flujo-pasajero/`). Es solo diseño: no es código de la app ni se publica en la web.

**Cómo se trabaja:** primero se recrea cada pantalla tal como está hoy en la app, sin inventar nada; el propietario dice qué cambiar; se rediseña en la maqueta; y solo con su aprobación pasa a la app.

## Estado

| # | Pantalla | Código hoy | Estado |
|---|---|---|---|
| 1 | Inicio (mapa, en línea, ganancia de hoy, menú) | `lib/video_style_home.dart` (`DriverMapHome`, `_DriverBottomPanel`), `lib/connected_experience.dart` (`_DriverShell`) | Recreada como está. Prediseños A, B y C listos; falta que el propietario elija |
| 2 | Llega una solicitud y oferta | `_DriverRequestPopup`, `_DriverOfferWaitingOverlay`, `lib/driver_offer_amount_dialog.dart` | Pendiente |
| 3 | Lista de solicitudes | `lib/connected_experience.dart` (`_DriverRequestsInbox`) | Pendiente |
| 4 | Viaje en curso y navegación | `_DriverActiveTripCard`, `lib/driver_navigation.dart` | Pendiente |
| 5 | Pedido de restaurante y envío | `_DriverOrderTripCard` | Pendiente |
| 6 | Historial | `lib/express_account_pages.dart` (`_DriverHistoryPage`) | Pendiente |
| 7 | Ganancias | `_DriverEarnings` | Pendiente |
| 8 | Billetera, recargas y retiros | `ExpressWalletPage`, `lib/driver_withdrawal_card.dart` | Pendiente |
| 9 | Perfil, vehículo y documentos | `ExpressProfileHubPage`, `lib/driver_setup.dart` | Pendiente |
| 10 | Menú: retos, referidos, tutoriales, permisos y ventana flotante | `lib/benefits_page.dart`, `lib/driver_tutorials_page.dart`, `lib/driver_permissions_page.dart`, `lib/driver_floating_offers.dart` | Pendiente |

## Pantalla 1: todo lo que tiene hoy

- **Arriba:** menú, cápsula «Ganancia de hoy» (abre el resumen) y estado: «Fuera de línea», «En línea», «En servicio» o «Pendiente». Debajo, «Tutoriales» y, en moto, «Modo Express» o «Modo Plus».
- **Mapa:** punto azul con la dirección hacia donde mira, zonas con más demanda («x1.5», «x3», «x4»), brújula y «Mi ubicación». Si llueve, el aviso va al lado de esos botones.
- **Panel:** fuera de línea, botón «Ponerme en línea»; en línea, «Solicitudes» con el número y el aviso de espera. También «Califica al pasajero», «Aprobación pendiente», el viaje programado aceptado y los anuncios del panel de administración.
- **Barra inferior:** Inicio, Historial, Ganancias, Billetera y Perfil. No se ve durante una oferta o un servicio.
- **No está en la maqueta:** el viaje programado aceptado y los anuncios, porque dependen de datos reales.

## Inicio: prediseños (2026-12-22)

Pedido: aprovechar todo el mapa y que se vea dónde hay más solicitudes para que los conductores vayan. En `proyecto/Inicio-modelos.dc.html`:

- **A, mapa completo:** todo flota; al tocar una zona salen las solicitudes, la distancia y «Ir».
- **B, mapa y zonas:** una tarjeta por zona para deslizar.
- **C, panel que sube:** resumen del día y lista de zonas.

**Qué pasa hoy con el mapa de calor** (`my_driver_heatmap_context`): exige 3 solicitudes en 5 minutos en la misma cuadrícula de unos 440 m y, además, que tengan recargo por demanda (`demand_multiplier > 1.05`). De las 711 solicitudes de los últimos 30 días (Trinidad e Iquique, Producción y Prueba), ninguna tenía recargo, así que nunca se mostró nada. El naranja (x3) y el rojo (x4) tampoco pueden salir: el recargo máximo configurado es x1.5. Se actualiza cada 90 s.

**Propuesta, sin aplicar todavía:**

- La zona se enciende por número de solicitudes en espera, sin depender del recargo ni tocar los precios: 2 amarillo, 3 o 4 naranja, 5 o más rojo.
- Si no hay, en azul, «Suelen pedir»: zonas con más solicitudes a esa hora, según el historial. En Trinidad Producción, solo 14 de 486 solicitudes en 30 días coincidieron con otro pasajero cerca dentro de 30 minutos.
- Se muestra la zona y su número, nunca la dirección exacta del pasajero.
- Pasan al menú: Tutoriales. La brújula sale solo con el mapa girado. Se conservan calificación pendiente, viaje programado, Modo Express/Plus, lluvia y aprobación pendiente; se dibujan en el modelo elegido.

## Ver la maqueta

https://claude.ai/artifact/GLw4nstMTvdeNeRK713n3t (privada del propietario)

## Archivos

- `generador/inicio.py`: la pantalla 1. `generador/modelos.py`: los prediseños del Inicio. `generador/proto.py`: el marco. Usa piezas de `../flujo-pasajero/generador/`.
- `proyecto/Prototipo.dc.html`: se genera con `python3 -I docs/maquetas/flujo-conductor/generador/proto.py`; no se edita a mano.
- `capturas/`: una imagen por estado.
- Los datos (ganancias, viajes, calles) son de ejemplo.
