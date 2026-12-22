# Maqueta del conductor, pantalla por pantalla

Pedido del propietario (2026-12-22). Va aparte de la del pasajero (`../flujo-pasajero/`). Es solo diseño: no es código de la app ni se publica en la web.

**Cómo se trabaja:** primero se recrea cada pantalla tal como está hoy en la app, sin inventar nada; el propietario dice qué cambiar; se rediseña en la maqueta; y solo con su aprobación pasa a la app.

## Estado

| # | Pantalla | Código hoy | Estado |
|---|---|---|---|
| 1 | Inicio (mapa, en línea, ganancia de hoy, menú) | `lib/video_style_home.dart` (`DriverMapHome`, `_DriverBottomPanel`), `lib/connected_experience.dart` (`_DriverShell`) | Recreada como está; falta decidir cambios |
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

## Ver la maqueta

https://claude.ai/artifact/GLw4nstMTvdeNeRK713n3t (privada del propietario)

## Archivos

- `generador/inicio.py`: la pantalla 1. `generador/proto.py`: el marco. Usa piezas de `../flujo-pasajero/generador/`.
- `proyecto/Prototipo.dc.html`: se genera con `python3 -I docs/maquetas/flujo-conductor/generador/proto.py`; no se edita a mano.
- `capturas/`: una imagen por estado.
- Los datos (ganancias, viajes, calles) son de ejemplo.
