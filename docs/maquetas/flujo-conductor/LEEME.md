# Maqueta del conductor, pantalla por pantalla

Pedido del propietario (2026-12-22). Va aparte de la del pasajero (`../flujo-pasajero/`). Es solo diseño: no es código de la app ni se publica en la web.

**Cómo se trabaja:** primero se recrea cada pantalla tal como está hoy en la app, sin inventar nada; el propietario dice qué cambiar; se rediseña en la maqueta; y solo con su aprobación pasa a la app.

## Estado

| # | Pantalla | Código hoy | Estado |
|---|---|---|---|
| 1 | Inicio (mapa, en línea, ganancia de hoy, menú) | `lib/video_style_home.dart` (`DriverMapHome`, `_DriverBottomPanel`), `lib/connected_experience.dart` (`_DriverShell`) | **En la app** desde el 2026-12-22, con el menú (1f), los avisos (11) y la barra flotante |
| 2 | Solicitudes: la lista, cada solicitud que llega, la oferta y la espera | `_showDriverRequests`, `_DriverRequestPopup`, `_DriverOfferWaitingOverlay` (`lib/video_style_home.dart`) | **En la app** desde el 2026-12-22 (`lib/driver_request_card.dart`) |
| 3 | Servicio en curso: viaje, envío, restaurante y supermercado, con navegación | `_DriverActiveTripCard`, `_DriverOrderTripCard` (`lib/video_style_home.dart`), `lib/driver_navigation.dart` | **En la app** desde el 2026-12-22 (`lib/driver_service_card.dart`, `lib/driver_service_sheets.dart`) |
| 4 | Fuera de la app: burbuja, oferta sobre otra app, pantalla de bloqueo y aviso | `android_overlay/kotlin/com/express/usuario1/`, `lib/driver_floating_offers.dart` | Diseñada en la maqueta principal; aprobada; falta pasarla a la app |
| 5 | Historial | `lib/express_account_pages.dart` (`_DriverHistoryPage`) | **En la app** desde el 2026-12-22 (`lib/driver_money_part.dart`, `lib/driver_page_kit.dart`) |
| 6 | Ganancias | `DriverEarningsPage` | **En la app** desde el 2026-12-22 (`lib/driver_money_part.dart`) |
| 7 | Billetera, recargas y retiros | `ExpressWalletPage`, `lib/driver_withdrawal_card.dart` | **En la app** desde el 2026-12-22 (`lib/driver_wallet_part.dart`, `lib/driver_wallet_gateway_dialog.dart`) |
| 8 | Perfil: cuenta, dinero, soporte | `ExpressProfileHubPage` | **En la app** desde el 2026-12-22 (`lib/driver_profile_part.dart`, `lib/driver_edit_profile_sheet.dart`). Al cambiar la foto corre sola la verificación con el carnet (`lib/driver_photo_verification.dart`) sin sacarlo de línea; el nombre que coincide con el carnet se aprueba solo. Con un servicio en curso no se puede cambiar la foto. Con la aprobación automática apagada en la ciudad va a revisión. Sin probar en teléfono |
| 9 | Trabajo: vehículo y documentos, servicios, nivel, campeonato y suscripción (se abren desde Perfil) | `lib/driver_setup.dart`, `lib/driver_work_permissions_page.dart`, `lib/driver_level_page.dart`, `lib/driver_championship_page.dart`, `lib/driver_subscription_page.dart` | **En la app** desde el 2026-12-22 (también `lib/driver_documents_view.dart` y `lib/driver_priority_page.dart`). Renovar carnet o licencia usa la misma verificación automática (`lib/driver_setup.dart`). Con la aprobación automática apagada en la ciudad va a revisión. Sin probar en teléfono |
| 10 | Menú: retos, referidos, tutoriales, Centro Express, permisos y ventana flotante | `lib/driver_benefits_pages.dart` (retos y referidos), `lib/driver_tutorials_page.dart`, `lib/connected_center.dart`, `lib/avisos_page.dart`, `lib/driver_permissions_page.dart` | **En la app** desde el 2026-12-22 |
| 11 | Avisos al conectarse: documentos, suscripción, deuda, videos, Moto Plus, WhatsApp, GPS, zona, revisión y suspensión | `_toggleOnline`, `_chooseMotoMode`, `_checkIntegrityStatus`, `_showSubscriptionExpiredDialog` (`lib/video_style_home.dart`), `lib/driver_blocker_actions.dart`, `lib/whatsapp_verification_gate.dart` | **En la app** desde el 2026-12-22 (`lib/driver_notice_sheet.dart`) |
| 12 | Calor y adicionales en un solo mapa (claro y oscuro) | `lib/driver_zone_extras.dart`, `lib/driver_zone_extras_ui.dart` | **Aprobada** (2026-12-25). En `generador/adicionales.py` y `generador/barriose/` |

**«Tienes algo pendiente» (2026-12-28):** `w_foto` muestra una fila por documento (icono, partes y motivo); cada fila abre lo suyo. Pedido por el propietario, igual en Chile y Bolivia. En la app: `lib/driver_photo_reupload_banner.dart`.

**Correcciones en Bolivia y foto de perfil (2026-12-27):** grupo «14. Bolivia». Sin Socure: el conductor sube frente y reverso; los lee Gemini, y Didit solo si hay dudas o el carnet tiene un aspecto raro (si Didit no lo aprueba, se le pide otra foto del original). Si algo del carnet no se ve, está mal escrito o no coincide con el reverso, se le pide otra foto con ese motivo («El número del carnet no se ve completo…»). Si solo está mal el número, la fila dice «El número no coincide…» y lo escribe de nuevo sin otra foto (`pr_bnum`, `pr_bnump`); a una persona llega tras 3 intentos. El carnet y la foto de perfil se aprueban por separado: si solo se rechaza la foto, el carnet sigue «Aprobado» y la foto tiene su fila («Subir de nuevo»). La cámara es la misma en los dos países: consejos, motivo con intentos y espera de 10 minutos. En la app: `lib/driver_documents_view.dart`, `lib/driver_setup.dart` y `lib/driver_guided_capture.dart`.

**Verificación con Socure (solo Chile, 2026-12-27):** en el registro aparece «Verifica tu identidad» encima de «Carga tu documento» solo con la función activa; abre `lib/socure_verification_page.dart`. Pantallas 9 «Registro en Chile» a «Identidad verificada» (al final de la sección). También al tocar «Documento de identidad → Corregir». Las fotos a mano no se ven hasta que Socure falla, no responde, llega al límite o termina.

**Conductor lejos (2026-12-30):** `../flujo-pasajero/generador/lejos.py`; recogida a 3 km o más. Interruptor `far_driver_warning_enabled`. La tarjeta flotante sobre otra app no cambia.
- **En ofertas** (pasos «2x» y «2y»): elige el pasajero; al conductor solo se le avisa. Al aceptar o contraofertar sale «Estás lejos del pasajero» («Sí, voy a ir» o «Dejar pasar», que no envía nada) y, cuando el pasajero confirma, «{Nombre} aceptó esperarte». Ya está en la app (`lib/far_driver_dialogs.dart`).
- **En precio fijo** (pasos «Precio fijo lejos 1» a «4»; para saber si ya está en la app, ver `docs/ESTADO_ACTUAL.md`): el aviso es solo del conductor, «Este pasajero está muy lejos». Si acepta y después cancela, o el pasajero cancela por el tiempo de espera, queda 1 día inactivo (en ese caso el aviso dice «El pasajero canceló por la espera un viaje lejano que aceptaste»); a la tercera vez en 30 días, hasta que un administrador lo active (no se le avisa antes). Reutiliza la solicitud de precio fijo, la ventana «Cancelar viaje» (con una caja roja) y la hoja de aviso de cuenta suspendida.

## Pantalla 1: Inicio, modelo A

- **Arriba, flotando:** menú, ganancia de hoy (abre el resumen) y estado. Debajo, a la derecha, «Tutoriales» con el número de videos nuevos (el propietario pidió conservarlo) y, a la izquierda, solo en moto, «Modo Express» o «Modo Plus».
- **Mapa:** ocupa toda la pantalla, con el calor en colores y el punto azul. A la derecha, la brújula (siempre visible, su aguja gira con el mapa y al tocarla alterna «norte arriba» y «rumbo arriba», como hoy) y, debajo, «Mi ubicación».
- **Abajo, una sola barra según el estado:** «Ponerme en línea», «Buscando viajes», «Solicitudes» con su número o «Aprobación pendiente». Encima, si corresponde, el aviso de lluvia (la barra «Califica al pasajero» se quitó el 2026-12-23: se califica en la hoja al terminar o en Calificaciones). «Buscando viajes» está en movimiento (aprobado el 2026-12-22; en la app, `DriverSearchingCard`): el círculo es un radar que gira, los tres puntos aparecen uno a uno y una rayita recorre el borde de abajo; con «reducir movimiento» queda quieta.
- **Barra inferior flotante**, como la del pasajero. «Tutoriales» está también en el menú.
- Colores: la paleta única del pasajero.
- **Viaje programado aceptado** (con «Liberar viaje», que solo aparece cuando se permite) y **anuncio del panel**: dibujados en 1k y 1l. El contenido del anuncio lo pone el panel.
- **Menú (1f), rediseñado a pedido del propietario (2026-12-22):** Retos, Referidos, Tutoriales y Ganancias en cuatro cuadros; Centro Express, Permisos y servicios y Ventana flotante en una lista; «Cambiar de modo» como botón y las redes abajo. Son las mismas opciones de hoy. Se conserva que no se abre durante un servicio («Finaliza o cancela el servicio activo antes de abrir el menú.») y que «Tutoriales» solo aparece si hay videos para la zona.

## Pantalla 2: Solicitudes

- **Lista «Solicitudes activas»: todo lo ofertado, sea viaje o envío** (regla del propietario, corregida el 2026-12-22), porque el conductor puede volver a verlo y volver a ofertar. Nada de precio fijo entra en la lista ni suma en el número de «Solicitudes»: ni viajes, ni envíos, ni restaurante, ni supermercado; llegan únicamente como aviso. En la app lo decide `_isBiddingRequest`. Se abre al tocar «Buscando viajes» o «Solicitudes» en Inicio; tocar una abre su detalle y al cerrarlo se vuelve a la lista.
- **Llega una solicitud:** el mapa deja el calor y muestra la ruta: punteada hasta la recogida y llena de A a B. Se ocultan los botones del Inicio.
- **Tarjeta:** cuenta atrás, foto y verificado del pasajero (solo si la tiene), calificación, precio, servicio, avisos, recogida y destino, «A recoger / Viaje / Pago» y botones.
- **Ofertado (30 s):** «Pedir más por este viaje» suma 250, 500 o 750 pesos (en Bolivia, Bs 1, 2 o 3); el botón pasa de «Aceptar» a «Contraofertar». Sin cupón ni billetera.
- **Precio fijo (15 s, turno del servidor):** solo aceptar o rechazar. Precio en verde y contador en rojo. Variantes: cupón, viaje gratis y billetera. El pago mixto de hoy usa el mismo aviso, con su texto.
- **Programado:** aviso con la hora; si falta más de una hora, el contador dice «Abierta».
- **Envío:** puede ser ofertado (30 s, permite pedir más y queda en la lista) o a precio fijo (15 s, solo aceptar o rechazar).
- **Restaurante y supermercado:** siempre precio fijo, 15 s, solo aceptar o rechazar.
- **Lluvia y viaje en espera:** los mismos textos y reglas de hoy.
- **La ruta nunca queda debajo de la tarjeta** (pedido del propietario, 2026-12-22). El conductor, A, B y toda la ruta entran siempre en el espacio libre entre el título y la tarjeta:
  - Se mide el alto real de la tarjeta ya dibujada y el mapa ajusta acercamiento y centro a ese espacio, con margen para los marcadores.
  - Se vuelve a ajustar cuando cambia el alto (letra del teléfono, avisos, pasar a la espera), cuando llega la ruta por calles y al girar el mapa. Si el conductor mueve el mapa con la mano, se respeta su vista y se reencuadra después de la misma pausa que usa hoy `_mapUserPause`.
  - **La tarjeta mide lo que ocupa su información, sin scroll interno** (propietario, 2026-12-22). Crece y se achica entera, y el mapa se vuelve a encuadrar. El tope es la pantalla menos 200 px (`driverCardMaxHeight`); solo con letra enorme o pantalla muy baja se desliza el medio, para no perder los botones.
  - **Solo lo necesario:** se quitaron la etiqueta repetida (envío, pedido, programado, gratis) y los textos de ayuda bajo los botones.
  - Con letra grande crecen los textos y el precio baja a su propia línea; nada se corta.
  - En la app: `driverRouteFit` y `_fitDriverRequestRoute`. Al cerrar la solicitud el mapa vuelve a la ubicación y al acercamiento que tenía el conductor.
  - La misma regla vale para las próximas pantallas con mapa y tarjeta (viaje en curso y navegación, que hoy usan 330 fijo).
  - En la maqueta se prueba con «Letra del teléfono: Muy grande».
- **Espera:** 30 s con «Tu oferta: …» (el monto es nuevo; el resto del texto es el de hoy) y todo lo demás bloqueado.
- Abierta desde la lista, el contador muestra lo que le queda a la solicitud, no los segundos del aviso.
- Solo en la maqueta: el contador vuelve a empezar para poder mirar la pantalla; en la app, al llegar a 0 se cierra. Los botones punteados «Simular: …» no van en la app.
- El botón «Ofertar otro monto» de `_DriverRequestsInbox` (`lib/connected_experience.dart`) no se dibujó porque esa pantalla no la abre nadie hoy.

## Foto pedida otra vez (propietario, 2026-12-24; pantallas 9 y 11)

Si el panel rechaza o pide de nuevo una foto (perfil, documento o vehículo), el conductor queda desconectado hasta mandarla; con un servicio en curso lo termina primero. Sale la ventana «Tienes algo pendiente» («Necesitamos que vuelvas a subir: …», el motivo y «Mientras tanto no puedes recibir solicitudes.») con «Subir foto», que lleva directo a la pantalla de esa foto, y la misma tarjeta queda fija en Inicio, Perfil y Vehículo y documentos. Con varias pendientes las lista todas. Para la del vehículo solo se toma la foto: los datos están bloqueados. Al enviarla: «Foto enviada. Ya puedes conectarte.» (no se conecta sola). En la app: `lib/driver_photo_reupload_banner.dart`.

## Pantalla 3: el servicio, de principio a fin

**Envíos: datos, dinero y fotos (propietario, 2026-12-24).** En «Envío» hay además: los cuatro casos de dinero de un envío de empresa (avisos, «Confirmar recogida» y la ventana final), lo que se ve del envío (de quién recoge y su teléfono, qué es y tamaño, referencia, nota) y las dos fotos, al recoger y al entregar, en TODO envío (de empresa, pedido en la app o repartidor que pide un restaurante, «Envío de un local») y en los pedidos con menú de restaurante y súper; no en viajes ni fletes. En el del restaurante y en los pedidos con menú, la de entrega la ven el cliente y el local; las dos, solo el administrador. En los pedidos con menú la de recogida se toma al retirar (después de confirmar el pago con el local) y la de entrega antes del código del cliente; si el código falla no se vuelve a pedir. Solo cámara. Antes de enviarla, el conductor ve la foto («Revisa la foto de recogida» o «de entrega») y elige **Usar esta foto** o **Quitar y tomar otra** (vuelve a la cámara; si la cancela, queda la anterior); cerrar la hoja no envía nada ni avanza, y un reintento por mala señal no vuelve a pedirla. Pasos «Revisar la foto al recoger» y «al entregar», en envíos y en pedidos; capturas `03-envio-revisar-*` (2026-12-25). Si no puede, «No puedo tomar la foto» y elige un motivo. En la app: `lib/merchant_courier_cash.dart` y `lib/driver_shipment_proof.dart`.

**«Llegué» pregunta antes (propietario, 2026-12-25).** Los cuatro botones de llegada abren una hoja con **Cancelar** (o cerrar), que no hace nada:

| Botón | Pregunta | Texto | Confirmar | A quién avisa |
|---|---|---|---|---|
| Llegué | ¿Ya estás en la ubicación del pasajero? | Le avisaremos que llegaste. | Avisar | Al pasajero (empiezan los 5 minutos) |
| Llegué a recoger | ¿Ya estás en el punto de recogida? | Avisaremos que llegaste. | Avisar | A quien pidió el envío |
| Llegué al local | ¿Ya estás en el local? | Pasarás a retirar el pedido. No se avisa a nadie. | Sí, llegué | A nadie |
| Llegué con el cliente | ¿Ya estás en la ubicación del cliente? | Le avisaremos que llegaste. | Avisar | Al cliente del pedido (una sola vez) |

Se pregunta antes de enviar nada; si el servicio se canceló o cambió con la hoja abierta, no se envía. La regla de cercanía sigue igual y se comprueba al confirmar.

**Una sola tarjeta para los cuatro servicios** (pedido del propietario, 2026-12-22): cambian los datos y el botón. El mismo cuadro está en `proyecto/Flujos.dc.html`.

| Etapa | Viaje | Envío | Restaurante y supermercado |
|---|---|---|---|
| Ir a recoger | En camino al pasajero → **Llegué** | Voy a recoger el paquete → **Llegué a recoger** | Ve al local → **Llegué al local** |
| En el punto A | Esperando al pasajero → **Iniciar viaje** | Esperando al remitente → **Confirmar recogida** | En el local → **Retirar pedido** (nunca bloqueado) |
| Confirmar | PIN de abordaje, 4 dígitos | «Paquete recogido» | Si el local cobró: «¿El local ya te pagó?» con el monto → **Sí, ya me pagó** o **No, todavía no** → «Pide tu pago al local». En efectivo: «¿Ya le pagaste al local?» (por aprobar, 23 de diciembre) |
| Ir a entregar | Viaje en curso → **Completar viaje** | Paquete en camino → **Confirmar entrega** | Llevando el pedido → **Llegué con el cliente** |
| Terminar | Confirmar cobro (efectivo, QR, billetera o cupón) | Confirmar entrega y cobro | En el destino → **Entregar pedido · cobré X** → código de 6 dígitos → se entrega solo |
| Después | Califica al pasajero | Califica al cliente del envío | «Pedido entregado» y vuelve a Inicio |

- **Se conserva de hoy:** textos, pasos y reglas; Waze, Chat, Llamar y Cancelar o SOS; el tirador para ver más; lluvia, viaje programado, siguiente viaje, «Ya voy» y los 5 minutos de cortesía; los montos y sus notas.
- **Cada dato, una sola vez** (propietario, 2026-12-22): la tarjeta muestra el punto al que va; al deslizar aparece solo lo que falta («Después, destino» y el pedido). Sin nada más que mostrar, no lleva tirador. Un solo aviso de dinero: qué cobra y qué llega a su billetera. En pedidos se ven los primeros 4 productos y «Ver los N productos» abre el resto.
- **Cancelar:** viaje y envío, hasta recoger; pedidos, solo antes de llegar al local. **SOS:** solo con el viaje o el envío en marcha.
- **Llamar:** gratis por internet, normal o WhatsApp. En envíos pregunta antes a quién. En pedidos no hay WhatsApp. En viajes, hoy WhatsApp aparece solo mientras va a recoger; esa condición se mantiene al pasar a la app.
- **Navegar:** franja con el próximo giro, flecha del conductor, voz, ruta completa, brújula y mi ubicación. Se cierra al marcar la llegada. Conserva también «Recalculando ruta…» y «Llegaste», que no están dibujados.
- **Guía de navegación (3d):** 5 pasos, solo la primera vez que toca «Navegar». En la app, además, un aro marca el botón del que habla.
- **Cambia el diseño:** la dirección del punto al que va está siempre visible (hoy hay que desplegar); el tramo siguiente se ve en gris; todas las confirmaciones usan la misma hoja inferior.
- **La ruta nunca queda debajo de la tarjeta:** misma regla de la pantalla 2, dejando libres también los botones del mapa. Reemplaza el margen fijo de 330.
- **Envío de un local o empresa** (propietario, 2026-12-24): antes de aceptar dice cuánto adelanta o quién le paga (2q); en curso, el mismo aviso de dinero según el tramo, la hora en que está listo el paquete y la nota del local. En la app: `lib/merchant_courier_cash.dart`.
- Detalles sin dibujar que se conservan: teléfono del destinatario, envío de un local que solo se entrega («NO COBRAR AL CLIENTE»), pago en parte con billetera, cancelar con cobro y ampliar la foto.
- **Cupón parcial en efectivo, comprobado (2026-12-22):** en los viajes reales con cupón, `final_fare` ya es lo que debe el pasajero, así que la ventana de cobro muestra el monto correcto.
- **En la app:** sin navegar, el mapa muestra la ruta completa y se acerca al avanzar. «Mi ubicación» acerca el mapa al conductor 10 segundos y después vuelve a la ruta. La calificación empieza en 5 estrellas, como antes. Con SOS activo se sigue pudiendo navegar. Si el conductor cancela sin elegir motivo, queda «Cancelado por el conductor» (antes decía «por el pasajero»).

## Pantalla 4: ofertas fuera de la app (Android)

- **Burbuja:** solo con Express en segundo plano, conductor en línea y disponible, y con el permiso. Se arrastra, al tocarla abre Express y al soltarla en la ✕ se quita sin desconectarlo. Con una oferta, el anillo verde se vacía con el tiempo.
- **Logo del local:** en un pedido de Restaurante o Supermercado, y en un envío pedido por un local, su logo va en un círculo donde iría la foto, también en la oferta sobre otra aplicación y mientras el conductor va al local. Sin logo, sus iniciales (paso 2o2). `generador/logos.py`.
- **Oferta sobre otra aplicación:** la misma tarjeta de la pantalla 2, con el logo de Express y «Abrir Express». Mismo plazo que dentro de la app. Deslizarla la quita sin rechazar.
- **Pantalla de bloqueo:** enciende la pantalla, hora, «Nueva oferta de Express» y la misma tarjeta. Rechazar funciona sin desbloquear; aceptar, pedir más o abrir piden huella o PIN. **En Android desde la 207** (en la 206 salía sin tarjeta). Android 14 o posterior pide además el permiso «Ofertas con el teléfono bloqueado».
- **Sin el permiso:** la notificación normal de hoy.
- **En la app (PR #1106, desde Android 206):** la tarjeta blanca está pasada a `express_floating_offer.xml` y `FloatingOfferService.kt`. El primer toque en «+ Bs 1» elige el monto y el botón grande lo confirma. Las iniciales reemplazan la foto y la letra crece con el teléfono hasta 1,3 veces. Captura del diseño nativo dibujado sin teléfono: `capturas/04-android-dibujada.png`.
- **Restaurante y supermercado:** salen en la misma tarjeta (servicio `market`), con precio fijo, aceptar y rechazar. Con la app cerrada llegan por aviso de solo datos, únicamente a teléfonos con la 206 o posterior; los anteriores siguen con la notificación normal.
- **«Ventana flotante»:** la ventana de ajustes de hoy pasa a pantalla, con los mismos permisos.
- En la web y en iPhone no existe burbuja ni tarjeta flotante. Todo esto exige una versión nueva de Android; no llega por la web.

**Llamadas (4k a 4n).** Al empezar el viaje, una sola vez: cuadro de Android de notificaciones y hoja «Ver las llamadas con el teléfono bloqueado». La pantalla de llamada es la de la app (`lib/express_call_page.dart`). Con el teléfono bloqueado entra a pantalla completa con la hora arriba y se contesta sin desbloquear; la primera vez que contesta, Android pide el micrófono. Usando otra app sale el aviso con «Rechazar» y «Contestar»; en llamada con la app en segundo plano queda un aviso fijo con el cronómetro y «Colgar» (tocarlo vuelve a la llamada). Capturas `04-llamada-*`. En `../flujo-pasajero/generador/llamada.py`.

## Pantallas 5 a 10: Historial, Ganancias, Billetera, Perfil, Trabajo y Menú

La barra inferior ya navega entre las cinco pantallas y se oculta al bajar, como en el pasajero. «Ver detalle diario y semanal» del Inicio abre Ganancias en «Semana».

**Servicios (propietario, 2026-12-28).** «Mis servicios autorizados» es donde se encienden, se apagan y se solicitan; siempre queda uno encendido. «Datos del vehículo» solo muestra los aprobados, en verde y sin tocarlos. Moto Express y Moto Plus no son servicios: la sombrilla se pregunta al conectarse.

**Regla general (propietario, 2026-12-22): lo que no está activo en la ciudad no se nombra.** Con solo viajes activos no hay «Servicio» en el filtro, ni «Por servicio» en Ganancias, ni otros servicios en «Mis servicios autorizados»; nunca se escribe «No disponible» o «Próximamente». Se ve en 5k, 5l, 6f y 9i. Los demás pasos muestran una ciudad con todo activo. **Ya está en la app** (con el diseño de hoy).

**Verificación automática (propietario, 2026-12-22):** Gemini lee carnet y licencia, con Didit para los carnets dudosos (auténtico, vigente, datos propios) y Luxand compara la cara con la del carnet. Si todo coincide se aprueba solo; si no se lee, se pide otra foto; si algo no coincide o es dudoso, primero se le pide al conductor que lo corrija y Didit entra solo en emergencias; al administrador llega solo lo que no se puede resolver así.
- **En la app:** al registrarse y al renovar foto, carnet o licencia (`driver-auto-approval-run`; parecido mínimo 0,85). Un conductor aprobado, con la aprobación automática real en su ciudad y sin documentos vencidos, sigue en línea con lo vigente mientras se verifica lo nuevo (`driver_renewals`): el pasajero ve la foto anterior hasta que se aprueba la nueva. Si no se puede verificar se queda lo anterior y se le pide subirlo de nuevo; si es sospechoso, o pasan 15 minutos sin decisión, va a revisión manual y queda fuera de línea (nunca en medio de un servicio). Solo una renovación a la vez.
- **Nombre:** si coincide con la lectura vigente de su carnet (mismos mínimos que entre carnet y licencia y sin palabras de más) se aprueba solo; si no, va al administrador.
- **Como antes:** con un documento vencido, pendiente, rechazado, foto pedida por el administrador o la aprobación apagada, el cambio de documentos deja al conductor pendiente y fuera de línea. Un suspendido o rechazado no vuelve a aprobado por esta vía. A los conductores aprobados a mano se les ponen en cola las lecturas que falten. Máximo de hoy: 3 verificaciones de cara por conductor al día.

**5. Historial**
- Mismo patrón aprobado para el pasajero: un solo botón de filtro (servicio, estado y período), agrupado por fecha, 10 a la vez. En la app los siguientes cargan solos al bajar; «Ver 10 más» es para probarlo en la maqueta.
- **Diferencias en la app:** el botón del filtro dice «Ver servicios» y el número aparece cuando ya se cargó todo. «Comisión Express» y «Te queda» en Ganancias solo salen si hay comisión (hoy es 0 %). La ganancia de un viaje con cupón es la tarifa completa: lo que paga el pasajero más lo que Express acredita en la billetera. En Retirar no se nombra «Efectivo».
- **NUEVO:** entran restaurante y supermercado. Hoy `_DriverHistoryPage` los descarta (`marketplace_order_id != null`). Hoy carga hasta 250 de una vez.
- El detalle conserva todo lo de hoy; el dinero va antes que el código y los datos del recorrido. También: cupón, cancelado con motivo, vacío, error y cargando.

**6. Ganancias**
- Se conserva: Hoy, Semana, Mes y Todo; total, cantidad, promedio, viajes, envíos y detalle.
- **NUEVO:** barras por hora, día, semana o mes (al tocar una se ve su monto), restaurante y súper, y «Comisión Express / Te queda».
- **Por qué:** hoy «Ganancia registrada» es el total cobrado (`final_fare` / `proposed_fare`, igual que `driver_daily_income`), sin restar la comisión; y el Inicio promete un detalle diario y semanal que no existe.
- **Necesita servidor:** totales por período y servicio con la comisión real de cada uno. El 5 % de la maqueta es un ejemplo, no una regla.

**7. Billetera**
- «Recargar» y «Retirar» quedan juntos en la tarjeta del saldo. Si los retiros están apagados (`driver_withdrawals_enabled`), no se ven «Retirar», los montos retirables ni la lista de retiros.
- «Retirable / No retirable» pasa a «Puedes retirar / Solo para usar en la app». Se conservan avisos, reglas y pasos de recarga y retiro. En Bolivia el banco se elige de una lista.
- **Recarga en pesos chilenos: de $ 1.000 a $ 100.000** (propietario, 2026-12-28; en bolivianos, de 1 a 5.000). Si había una sin pagar, la nueva la reemplaza.

**8. Perfil**
- Las mismas opciones, agrupadas en Trabajo, Dinero, Cuenta y Soporte y seguridad. No se quita ninguna. «Métodos de pago» pasa a «Métodos de cobro», y las filas muestran su estado.
- «Mi QR de pago» solo existe en Bolivia (allí «Suscripción» se llama «Plan»); el campeonato, solo si está activo. Los criterios y textos del nivel llegan del servidor.
- El vehículo se aprueba solo; carné, foto de perfil y licencia (si está activa) se verifican automáticamente.
- Cambiar el número abre el código de WhatsApp. El límite de pedidos y los errores del código usan los textos de hoy.

- **Editar perfil:** un solo campo de teléfono con el país pegado (bandera, +56 o +591). Viene puesto según el número guardado o el país de la cuenta, y se puede cambiar. La app ya lo hace así (`lib/edit_profile_dialog.dart`).
- **Cambiar foto:** se compara con el carnet y mientras tanto sigue trabajando con la foto actual. Si coincide, se aplica; si no, puede reintentar (3 intentos) y después revisa una persona.

**9. Trabajo**
- Mismas pantallas y reglas de hoy: documento por vencer, vencido, verificándose, en revisión y rechazado; servicio rechazado; aceptar las reglas del campeonato; regalo de bienvenida, sin suscripción y confirmación al pagar con la billetera.

**10. Menú**
- «Beneficios Express» no se dibuja como pantalla general: Retos y Referidos se abren directo desde el menú, como hoy.
- **Retos:** en «Disponibles» se toca un reto y sube una ventana con descripción, meta, período, fechas, premio y «Inscribirme». Luego pasa a «Mis retos» con su barra, que empieza en 0: la app cuenta los viajes desde la inscripción (`enrolled_at`), dentro del período. Al llegar a la meta pasa a «Historial». Si ya está en un reto exclusivo, la ventana explica por qué no puede entrar a otro. Son las funciones de hoy; lo nuevo es la ventana.
- El premio, la meta y los textos de cada reto o programa de referidos vienen del panel; los de la maqueta son ejemplos.
- «Ventana flotante» abre la pantalla 4j.

**Decisiones del propietario al pasar el Inicio a la app (2026-12-22):**
- En la cabecera del menú va la foto del conductor en lugar del auto; sin foto, sus iniciales.
- Al enviar su solicitud entra directo al modo conductor con la franja «Aprobación pendiente», aunque todavía no pueda conectarse. Antes quedaba en pasajero y no sabía cómo pasar.
- La verificación de WhatsApp (11h) sigue en la pantalla completa que comparte con el pasajero.

**11. Avisos al conectarse** (encontrados en la última revisión del código, 2026-12-22)
- Todos usan la misma hoja inferior, con su motivo y un botón que lleva a resolverlo. Los textos son los de hoy.
- **Cambia respecto a hoy:** GPS, zona y documentos en revisión salen como mensaje breve abajo; aquí son una hoja que no desaparece sola. «Ver mi zona» es un acceso nuevo. Con videos obligatorios pendientes la app abre Tutoriales directamente; aquí primero lo explica.
- «Terminó el horario de Moto Plus» se ve 20 segundos y no lo desconecta.
- Orden de hoy: documentos, suscripción, videos, Moto Express o Plus, GPS, WhatsApp y las demás reglas del servidor.
- El aviso «Tu foto de perfil fue rechazada» no se dibuja: con la verificación automática no hace falta (8j).

Los montos cuadran entre pantallas: hoy $ 18.400 en Inicio, Historial y Ganancias.

## Pantalla 12: calor y adicionales en un solo mapa (aprobada 2026-12-25; claro y oscuro)

- **Un solo mapa.** Con los adicionales encendidos se quita el selector «Calor / Adicionales». El azul muestra dónde piden; si en un barrio faltan conductores, el adicional se enciende solo y se apaga cuando llegan. También puede haber horarios fijos. Apagado (hoy Producción), el Inicio y el mapa de calor quedan como siempre.
- **Mapa base:** el de siempre de la app (Mapbox claro y el mismo oscuro azul marino); no hay un mapa propio. Los barrios van encima, con o sin adicionales la base es la misma.
- **Capa de incentivos (claro y oscuro):** barrios con su forma real, relleno azul translúcido y calor suave (las calles y sus nombres se siguen leyendo), borde azul Express, panal suave de cerca, barrio tocado con borde grueso (azul marino en claro, blanco en oscuro) y monto solo donde hay adicional, en una píldora azul de Express con texto blanco («+$300»). Sin calor ni monto, solo la línea tenue. Globo «Estás en Mercado · +$300» sobre el conductor. Cabecera, tarjeta y ayuda siguen el tema.
- **Tarjeta:** «Estás en Mercado · + $300 por viaje» y «Ahora, de 17:00 a 19:00 · Precio fijo y ofertados» (o «Ahora · Piden mucho aquí · …» si viene por demanda). Sin adicional: «Barrio Brasil · sin adicional ahora» y «Más cerca: Mercado + $300». La barra de horas solo sale si hay horarios.
- **Cuenta en precio fijo y en ofertados; solo en precio fijo si el conductor elige cómo trabaja (pantalla 13).** Si coinciden horario y demanda, se paga el mayor. Se paga al terminar el viaje y tiene tope diario. Al conductor nunca se le muestran cantidades de pasajeros.
- **En la maqueta** el fondo son capturas de Mapbox GL v3.9.4 (streets-v12, y dark-v11 con `paintDark` de `web/index.html`) a tres acercamientos, en `generador/barrios/base/` con la caja que cubre cada una; llevan el logo y «© Mapbox © OpenStreetMap». Están los 11 barrios de Iquique en pesos: se acerca y se aleja (pellizco, rueda, «+» y «−»), se arrastra y se toca un barrio. El botón «Claro / Oscuro» (solo de la maqueta; en la app manda el tema) cambia el mapa y toda la pantalla, y abre en claro. «▶ Ver cómo funciona» es una explicación solo de la maqueta (muestra pasajeros y conductores de ejemplo); **la app no lo tiene**, ni los botones «+» y «−». Los pasos de solicitud, viaje, cobro y billetera (12g a 12k) siguen dibujados en bolivianos. Capturas `12*.png` (claro) y `12*-oscuro.png`.
- **En la app:** se refresca cada 45 segundos con el mapa a la vista y al volver a la app. Falta probarlo en teléfono.

## Pantalla 13: ofertado y precio fijo (2026-12-26)

En la app (`lib/driver_work_modes.dart`): encendido en Prueba y apagado en Producción; apagado, no se ve nada de esto. Grupo «13. Ofertado y precio fijo».

**Reglas del propietario (cambio del 2026-12-26: plan sin comisión o precio fijo con deuda; reemplaza al prepago):**

- **Con plan vigente:** elige con dos interruptores Ofertado, Precio fijo o los dos (sin haber elegido: los dos; al menos uno, «Elige al menos uno»). **No paga comisión**, tampoco en precio fijo, y no necesita saldo.
- **Sin plan (cambio del 2027-01-01):** recibe todos los viajes, con Ofertado y Precio fijo encendidos solos y sin poder apagarlos (al tocar cualquiera: «Sin plan recibes todos los viajes. Con un plan eliges y no pagas comisión.», con «Ver planes»; en pausa, abre la recarga). Paga el 10 % por viaje, en precio fijo y en ofertados (sobre el precio acordado), y **puede deber hasta Bs 5** (CLP 1.400). «Pedir sin destino» no tiene precio en la app y no paga. En la solicitud ofertada ve «Comisión Bs X · Te quedan Bs Y», que sigue al monto que ofrece.
- **En pausa** (sin plan, cuando ya no alcanza ni la comisión más chica de la ciudad): se pausan todos los viajes, los dos interruptores salen apagados y la fila de la deuda pasa a amarillo con «En pausa hasta que recargues» (una sola fila, sin otro aviso). Hay que recargar o comprar un plan. Desde Bs 3,50 de deuda, aviso en el Inicio. Un viaje en curso nunca se corta.
- Comprar un plan no borra la deuda: con plan y deuda se trabaja igual y queda la fila para recargar.
- La comisión se acuerda al aceptar. Cupones, adicionales y retos: solo en viajes de precio fijo. Envíos (siguen necesitando plan) y pedidos de restaurante: como hoy.
- El cupón es parte del precio (no se llama «adicional»); el adicional por barrio va en su propia línea. Ejemplo sin plan: viaje Bs 7 · el pasajero paga Bs 5 · Express pone Bs 2 · Adicional Centro + Bs 1 · Comisión − Bs 0,70 · te queda Bs 7,30. Con plan no hay comisión: solo «Te quedan Bs 8».

**Adicionales (pantalla 12):** con esta función encendida cuentan solo en precio fijo; apagada, en precio fijo y ofertados.

**La app se diferencia en:** los decimales van con punto (Bs 0.70), como en toda la app; la billetera (13j) conserva sus totales y su fila del plan; la tarjeta flotante de Android muestra cupón, adicional y comisión como líneas de texto; «Viaje terminado» (13i) sale después de calificar y solo si hubo comisión; en Prueba la recarga es simulada y sin cobro (no hay QR).

**En el Inicio:** debajo de «Modo Express / Plus», una etiqueta blanca con lo que recibe («Ofertado», «Precio fijo», «Ofertado y precio fijo» o «Viajes en pausa»). Se ve en línea y fuera de línea, no durante un servicio, y abre la pantalla.

Pasos: 13a fila en Perfil, 13b con plan, 13c sin plan («Ver planes» → elegir → queda con plan), 13d cerca del límite, 13e en pausa (Inicio y pantalla), 13f solicitud sin plan (con comisión), 13g precio fijo con plan (sin comisión), 13h solicitud ofertada sin plan, 13i viaje terminado, 13j billetera con deuda. Solo en claro. Importes, planes y saldos son de ejemplo. Generador: `generador/modos.py`. Capturas `13*.png`.

## Formas de pedir nuevas (Propuesta, sin aprobar, 2026-12-27)

Usa las tarjetas, diálogos y textos de hoy.

- **El conductor pone el precio** (2r a 2t): la tarjeta de solicitud sin monto, con «Pon tu precio». «Ofrecer mi precio» abre «Enviar oferta» con «Tu tarifa» (sin los minutos, que hoy se calculan solos). Después, la espera y el viaje de hoy.
- **Menos de lo sugerido** (2u): la tarjeta de hoy con un monto menor, sin avisos.
- **Sin destino** (2v y Servicio → Sin destino): «Sin destino» y «Precio: lo acuerdan ustedes». Tras «Llegué» el botón es «Finalizar viaje», sin PIN; desde ahí hay SOS. Termina en «Califica al pasajero». Nadie escribe destino ni precio y no suma ganancia.

## Pantalla 1: lo que tiene hoy la app (`capturas/hoy/`)

- **Arriba:** menú, cápsula «Ganancia de hoy» (abre el resumen) y estado: «Fuera de línea», «En línea», «En servicio» o «Pendiente». Debajo, «Tutoriales» y, en moto, «Modo Express» o «Modo Plus».
- **Mapa:** punto azul con la dirección hacia donde mira, zonas con más demanda («x1.5», «x3», «x4»), brújula y «Mi ubicación». Si llueve, el aviso va al lado de esos botones.
- **Panel:** fuera de línea, botón «Ponerme en línea»; en línea, «Solicitudes» con el número y el aviso de espera. También «Aprobación pendiente», el viaje programado aceptado y los anuncios del panel de administración.
- **Barra inferior:** Inicio, Historial, Ganancias, Billetera y Perfil. No se ve durante una oferta o un servicio.

## Inicio: prediseños (2026-12-22)

Pedido: aprovechar todo el mapa y que se vea dónde hay más solicitudes para que los conductores vayan. En `proyecto/Inicio-modelos.dc.html`:

- **A, mapa completo:** todo flota sobre el mapa.
- **B, con escala de colores:** barra única arriba y, abajo, la escala «Menos viajes / Más viajes».
- **C, panel que sube:** resumen del día en un panel que se baja.

**Decisión del propietario (2026-12-22):** en el mapa no va ninguna cantidad, etiqueta ni tarjeta de zona. Es un mapa de calor: solo colores que brillan donde hay más viajes en ese momento, de verde a amarillo, naranja y rojo.

**Qué pasa hoy con el mapa de calor** (`my_driver_heatmap_context`): exige 3 solicitudes en 5 minutos en la misma cuadrícula de unos 440 m y, además, que tengan recargo por demanda (`demand_multiplier > 1.05`). De las 711 solicitudes de los últimos 30 días (Trinidad e Iquique, Producción y Prueba), ninguna tenía recargo, así que nunca se mostró nada. El naranja (x3) y el rojo (x4) tampoco pueden salir: el recargo máximo configurado es x1.5. Se actualiza cada 90 s.

**Aplicado el 2026-12-22** (`my_driver_heat_glow_v1` y `lib/driver_heat_layer.dart`): lo reciente cuenta 30 minutos y se apaga con el tiempo; lo habitual a esa hora sale de los últimos 28 días. Los colores laten 4 veces al llegar datos nuevos y se quedan quietos, para no gastar batería. Detalle:

- El color sale de los viajes y solicitudes recientes de cada zona y se va apagando con el tiempo. No depende del recargo ni toca los precios.
- Como hay pocas solicitudes a la vez (en Trinidad Producción, solo 14 de 486 en 30 días coincidieron con otro pasajero cerca dentro de 30 minutos), con poco movimiento se ve un brillo suave según lo habitual a esa hora. Falta definir con el propietario cuánto tiempo cuenta como reciente.
- El servidor entrega zonas con su intensidad, nunca la dirección ni el punto exacto de un pasajero.
- Se conservan calificación pendiente, viaje programado, Modo Express/Plus, lluvia y aprobación pendiente; se dibujan en el modelo elegido.

## Ver la maqueta

https://claude.ai/artifact/TV7zWYKz48vUEp2UJtUSA8 (privada del propietario)

## Archivos

- `generador/inicio.py`: la pantalla 1 (modelo A). `generador/solicitudes.py`: la pantalla 2. `generador/servicio.py`: la 3. `generador/fuera.py`: la 4 (las llamadas, en `../flujo-pasajero/generador/llamada.py`). `generador/paginas.py`: de la 5 a la 10. `generador/flujos.py`: el cuadro de los cuatro servicios (`proyecto/Flujos.dc.html`). `generador/modelos.py`: los prediseños del Inicio; `generador/calor.py` pinta el mapa de calor de ejemplo. `generador/proto.py`: el marco. Usa piezas de `../flujo-pasajero/generador/`.
- `proyecto/Prototipo.dc.html`: se genera con `python3 -I docs/maquetas/flujo-conductor/generador/proto.py`; no se edita a mano.
- `capturas/`: una imagen por estado.
- Los datos (ganancias, viajes, calles) son de ejemplo.
