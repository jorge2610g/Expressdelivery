# Cambios pendientes del pasajero (dictados por el propietario)

Lista de lo que falta cambiar después de publicar el rediseño (PR #1061). Cada punto se cambia primero en la maqueta, que es la referencia, y después en la app o en el servidor.

Estados: ✅ hecho · ⬜ pendiente · ❓ falta una decisión del propietario.

| N.º | Fecha | Qué cambia | Maqueta | App | Servidor |
|---|---|---|---|---|---|
| 1 | 2026-12-22 | Llegada y demanda sobre el mapa: sin fondo y en una sola línea | ✅ | ✅ | No aplica |
| 2 | 2026-12-22 | Los cupones son solo para precio fijo; el precio ofertado nunca lleva cupón | ✅ | ✅ | ✅ `20261222220000` |
| 3 | 2026-12-22 | Activar precio fijo en Iquique, solo en Pruebas | ✅ | No aplica | ✅ misma migración |
| 4 | 2026-12-22 | Puntos fijos de recogida en las calles (esquinas y mitad de cuadra) | ✅ (paso 5) | ✅ | ✅ `20261226040000` (distancia al teléfono) aplicada |
| 5 | 2026-12-22 | Precio fijo en Trinidad (Producción) junto con el ofertado; cupones solo en el fijo | ✅ (4 y 4d) | ✅ | ✅ misma migración |
| 6 | 2026-12-22 | El cupón de primer viaje se pone solo, en el precio fijo | ✅ (4d) | ✅ | ✅ misma migración |
| 7 | 2026-12-22 | La billetera respeta el cupón: si no queda nada por pagar, no se ofrece | ✅ (4d y 4e) | ✅ | Probado: no hizo falta cambiarlo |
| 8 | 2026-12-22 | Fondo de «Tu próximo viaje es gratis» que se cambia desde el panel; ahora, navideño | ✅ (paso 1) | ✅ | ✅ `20261222230000` y panel |
| 9 | 2026-12-22 | Selfie en el primer viaje: queda como foto de perfil, sin carnet; cada día se compara con ella | ✅ (27g a 27s) | ✅ | ✅ `20261223000000` y `20261223010000` |
| 10 | 2026-12-22 | Rediseño de «Cupones y beneficios» | ✅ | ✅ | ✅ `20261222233000` |
| 11 | 2026-12-22 | La barra inferior se oculta al deslizar hacia abajo y vuelve al subir | ✅ | ✅ | No aplica |
| 12 | 2026-12-22 | «Fija tu destino»: textos blancos al entrar | Ya estaba bien | ✅ | No aplica |
| 13 | 2026-12-22 | La billetera se ve como un cupón y solo vale con precio fijo | ✅ (4 y 4d) | ✅ | ✅ `20261223020000` |
| 14 | 2026-12-22 | Esqueletos de carga en vez del círculo que gira | ✅ (4.29) | ✅ | No aplica |
| 15 | 2026-12-22 | Restaurante y Súper: la dirección de entrega bajo el título | ✅ (16) | ✅ | No aplica |
| 16 | 2026-12-22 | Portadas nuevas de Restaurante y Súper | ✅ (16 y 16a) | ✅ | ✅ `20261223030000` y panel |
| 17 | 2026-12-22 | Restaurante y Súper «Muy pronto» en el inicio; Envíos solo con los vehículos activos | ✅ (1k) | ✅ | ✅ `20261224010000` |
| 18 | 2026-12-23 | Selector Restaurante / Súper donde no hay Viajes ni Envíos | ✅ (1m) | ✅ | No aplica |
| 19 | 2026-12-23 | Mercado Pago en Restaurante y Súper: pantalla «Paga con Mercado Pago» y «¡Pago recibido!» con Mercado Pago (`lib/market_mp_payment_page.dart`) | ✅ (paso 2d) | ✅ | ✅ `20261224080000` |
| 20 | 2026-12-31 | Cancelar viaje: con cobro antes de 5 minutos, gratis después (corrige la del 2026-12-24, que estaba al revés) | ✅ | ✅ | ✅ `20270228000000` |
| 21 | 2026-12-24 | Compra mínima: impide continuar y pedir | ✅ | ✅ | ✅ `20261226020000` aplicada |
| 22 | 2026-12-24 | El cliente cancela su pedido antes de que el local lo acepte | ✅ | ✅ | ✅ `20261226030000` aplicada |
| 23 | 2026-12-30 | Conductor lejos: aviso al aceptar y al cancelar, y cuenta suspendida | ✅ (Lejos 1 a 4) | ✅ | Migración `20270214000000` sin aplicar |
| 23 | 2026-12-24 | Confirmar antes de cerrar sesión (pasajero y conductor) | ✅ | ✅ | No aplica |
| 24 | 2026-12-24 | Cambiar y borrar contactos de confianza | ✅ | ✅ | No aplica |
| 25 | 2026-12-24 | Inicio con los 4 servicios: secciones debajo del mapa, editables en «General» del panel (`ESPECIFICACION.md` 4.1.0a) | ✅ visto bueno 2026-12-24 | ✅ #1179 | ✅ `20261226060000` |
| 26 | 2026-12-25 | Viajes: solo «Tú eliges tu precio»; con cupón (u otro motivo) la tarjeta pasa a precio fijo. Envíos: solo precio fijo, sin cupones | ✅ (4, 4c, 4d, Envío 2) | ✅ (PR pendiente) | ✅ envíos `20261231130000` aplicada; viajes sin cambios |

## 1. Llegada y demanda sobre el mapa

- **Hoy:** en `lib/passenger_route_card.dart`, `_RouteStatsPill` y `_DemandMeter` se ven muy pequeños.
- **Queda:** **sin fondo**, directo sobre el mapa, y todo en **una sola línea**: «9 min · 3.4 km · Llegada 6:07 pm» (13 px) y el medidor de demanda. Primero se publicaron con fondo blanco de 52 px y en dos líneas, y el propietario los vio enormes. Medidas en `ESPECIFICACION.md` 4.4. Capturas `04-ruta-abierta` y `04b-ruta-cerrada`.
- Revisar en 320 px de ancho y con letra grande.

## 2. Cupones solo con precio fijo

**Regla del propietario:** el precio ofertado se mueve con la demanda y nunca lleva cupón. El precio fijo lo pone el sistema y lo manda a los conductores; ahí sí se aplica.

- **App:**
  - Servicio solo con precio ofertado: no se muestra la barra de cupones ni se manda un cupón (captura `04j-solo-ofertado`).
  - Con los dos precios y la oferta elegida: la barra dice «Cupones solo con precio fijo». Al poner un cupón se elige solo «Precio fijo».
  - Si el pasajero vuelve a «Tú eliges tu precio», el pedido sale sin cupón y el cupón no se gasta.
  - Hoy, sin precio fijo aparte, `passenger_route_card.dart` convierte la oferta en precio fijo al poner un cupón. Eso se quita.
- **Servidor (revisado el 2026-12-22, sin cambiar nada):**
  - Hoy el disparador `apply_benefit_coupon_fixed_price` acepta un cupón en un servicio que solo tiene precio ofertado y convierte ese pedido en precio fijo.
  - Falta que lo rechace si el servicio no tiene precio fijo activo o si el pasajero eligió ofertar. Revisar también `validate_benefit_coupon`, `available_coupons_v1` y `auto_first_trip_coupon_v1`, para no ofrecer un cupón que no se puede usar.
  - Va en una migración nueva, sin afectar pedidos ya creados ni las versiones instaladas de la app.
- **Trinidad en Producción:** decidido por el propietario el 2026-12-22, ver el punto 5.

## 3. Precio fijo en Iquique, solo en Pruebas

- **Hoy:** en Iquique · Pruebas, `motorcycle` y `motorcycle_comfort` están solo en precio ofertado (`price_mode = 'offer'`). Por eso no aparece la fila «Precio fijo».
- **Queda:** los dos precios a la vez (`price_mode = 'both'`), solo en `preview`. Producción no se toca.
- Se hace antes o junto con el punto 2, para que los cupones de prueba se puedan usar.

## 4. Puntos fijos de recogida en las calles

- **Lo que se ve hoy** (captura del propietario, Mall Plaza Iquique): solo el círculo de 200 m. No sale ningún punto y el marcador queda donde sea.
- **Causa:** la app sí tiene código para pintar y pegar el punto a las esquinas (`lib/street_corners.dart` y `_snapPickupToCorner` en `lib/location_picker.dart`), pero saca las calles de Overpass (OpenStreetMap), que está apagado por orden del propietario (`ExpressMapProvider.osmEnabled = false`). Por eso siempre recibe una lista vacía.
- **Queda como la maqueta** (`ESPECIFICACION.md` 4.5, capturas `05`, `05b` y `05c`):
  - 8 puntos por cuadra: 4 esquinas y la mitad de cada lado, hasta 200 m;
  - al soltar el mapa, salta al punto más cercano; también se puede tocar un punto;
  - etiqueta «Inicio de viaje · Esquina» o «Inicio de viaje · Mitad de cuadra»;
  - dirección corta: «{calle} con {calle}» o «{calle}, entre {calle} y {calle}», en lugar de la larga con región, código postal y país.
- **Trabajo:**
  1. Sacar las calles de Mapbox, con sus nombres, en lugar de Overpass. No encender OpenStreetMap.
  2. Confirmar en los términos de Mapbox si se calculan en el momento o si se pueden guardar.
  3. Calcular la mitad de cada tramo; hoy solo se calculan cruces.
  4. El servidor rechaza un punto a más de 250 m del teléfono (viaje inmediato, esquina, mitad de cuadra o a mano), sin romper las versiones instaladas: `20261226040000`, aplicada.
- **Sin calles cerca** (D11), decidido por el propietario el 2026-12-22: si Mapbox no tiene calles en ese lugar, la persona pone el punto a mano, como hoy. El servidor también lo acepta en ese caso.

## 5. Trinidad: precio fijo y ofertado a la vez

- **Orden del propietario (2026-12-22):** activar el precio fijo en Trinidad y dejar activo el ofertado, con la misma regla: el cupón solo va al precio fijo.
- **Hoy:** `motorcycle` y `motorcycle_comfort` están en `offer` en Producción y en Pruebas. Quedan en `both`.
- **Orden de salida:** junto con el punto 2 ya publicado, para que nadie use un cupón en el ofertado mientras tanto. Afecta a pasajeros y conductores reales: probar antes en Pruebas y revisar la tarifa fija que calcula el sistema en Trinidad.
- Al llegar un pedido de precio fijo, al conductor se le asigna por turnos; no puede contraofertar.

## 6. Cupón de primer viaje puesto solo

- Al abrir «Tu ruta y pedir», si la persona tiene el cupón de primer viaje, queda elegido «Precio fijo» con el cupón ya puesto (captura `04l-primer-viaje`). Puede quitarlo o pasar a «Tú eliges tu precio», y entonces va sin cupón.
- **Hoy:** la app ya lo busca con `auto_first_trip_coupon_v1` (`_tryAutoFirstTripCoupon`), pero también lo pone en el ofertado (`_couponInOfferAllowed` está siempre en `true`). Eso se quita.
- El propietario dijo «se pone automático en ofertado», pero en el mismo mensaje pidió que el ofertado no lleve cupones. Se anotó en el **precio fijo**; aceptado con el «dale» del 2026-12-22.

## 7. La billetera respeta el cupón

- **Lo que pasa hoy:** con un cupón puesto, «Usar mi billetera» se puede prender y muestra que descuenta el precio completo, aunque el cupón ya deje el viaje en $ 0.
- **Causa (app):** `_MixedWalletToggle` y `_WalletPaymentSummary` reciben el precio sin el descuento del cupón (`fare: p.fare`, en `lib/passenger_route_card.dart`).
- **Servidor (revisado el 2026-12-22, sin cambiar nada):** `mixed_wallet_guard` no descuenta billetera si el cupón cubre todo el viaje y usa el precio ya rebajado si cubre una parte. No hay ningún viaje registrado con cupón y billetera juntos. Falta una prueba de punta a punta que lo confirme.
- **Queda:**
  - se descuenta sobre lo que falta por pagar después del cupón;
  - si el total es $ 0, «Usar mi billetera» no aparece y se apaga si estaba prendida (captura `04m-viaje-gratis`);
  - sin saldo, tampoco aparece;
  - colores de la paleta única (hoy es morado) y espacio antes del botón de confirmar.

## 8. Fondo de «Tu próximo viaje es gratis» desde el panel

- **Hoy:** el fondo azul `#0B3E91` está fijo en el código (`PassengerFreeTripBanner`, en `lib/passenger_home_view.dart`). Para cambiarlo hay que publicar la app.
- **Queda:** el fondo lo elige el administrador en la parte del panel donde se edita la pantalla inicial. Se propone sumarlo a la página que ya existe para los anuncios del inicio (`AdminLandingBannersPage`, en Adminexpress), que ya sube imágenes, tiene fechas, y separa por zona y por entorno.
  - **Diseños listos:** «Azul» (el de hoy) y «Navidad» (captura `01g-viaje-gratis-navidad`).
  - **Imagen propia:** el administrador sube la suya, con la medida recomendada a la vista. El texto va siempre encima y tiene que leerse bien.
  - **Fechas de inicio y fin:** al terminar vuelve solo al azul.
  - Si la imagen no carga o no hay nada elegido, se ve el azul de hoy.
- El texto y el botón no cambian.
- **Navidad:** luces, nieve, pinos y la persona con gorro que ya está en la app (`assets/categorias/cat_rperson_navidad.webp`). El dibujo está en `generador/arranque.py` (`FONDO_NAV`).
- Los teléfonos con la app instalada lo verán después del próximo APK; desde ahí, los cambios de fondo ya no necesitan publicar la app.

## 9. Selfie en el primer viaje y selfie del día

**Pedido del propietario:** usar el reconocimiento facial que ya existe (Luxand) para saber si es una persona real. En el primer viaje no se pide el carnet: basta una selfie, que queda como foto de perfil. Las siguientes selfies se comparan con esa foto y no la reemplazan. Para cambiarla, la persona va a su Perfil.

- **Hoy:** la primera vez se pide carnet (frente y reverso) y selfie, y cada día una selfie que se compara con la primera (`lib/passenger_identity.dart`, función `passenger-identity-run`, tabla `passenger_identity`).
- **Dónde está activa hoy:** solo en Producción de Iquique. En Trinidad y en Pruebas está apagada; el propietario decide cuándo encenderla.
- **Queda:**
  1. **Sin foto de perfil** (`27o-primer-viaje-selfie`): al confirmar el punto de recogida se pide la selfie, solo con la cámara. Se comprueba que hay una cara y que es una persona real. Si pasa, se guarda como foto de perfil y como referencia, y se busca conductor sin más pasos.
  2. **Con foto, una vez al día** (`27p-selfie-del-dia`): la selfie se compara con la foto de perfil. La foto no cambia y la selfie se borra, como hoy.
  3. **No es la misma persona** (`27q-selfie-no-coincide`): «Tomar otra foto» o «Cerrar». Al tercer intento sigue (ver «Decidido», abajo).
  4. **Cambiar la foto:** desde el Perfil (`ESPECIFICACION.md` 4.21, punto 10). La foto nueva pasa a ser la referencia.
- **Si Luxand no responde (propuesta):** no se corta el viaje. En el primero se ofrece «Pedir mi viaje sin foto» y se vuelve a pedir en el siguiente (`27r-primer-viaje-sin-servicio`); la selfie del día se deja pasar, como hoy. Nunca se guarda una foto sin comprobar.
- **Servidor (migración nueva):**
  - Tipo de comprobación nuevo, «primera foto»: cara y persona real, sin carnet ni comparación. Al aprobar, guarda `reference_path` y la foto de perfil.
  - `guard_ride_passenger_identity` y `passenger_identity_state_v1` hoy exigen el carnet aprobado: deben aceptar la primera foto.
  - **Corregir:** en `passenger_identity_apply_v1`, si Luxand no encuentra una cara (`no_face_detected`, sin puntaje), la selfie del día no se rechaza y la persona sigue aprobada. Debe pedir otra foto.
  - Quien ya se verificó con carnet conserva su referencia. Las versiones instaladas de la app siguen usando el recorrido con carnet hasta actualizarse.
  - Cerrar el atajo de `passenger_set_profile_photo` (4.21, punto 10).
- **Costo:** primera foto, 1 llamada a Luxand; selfie del día, 2. En los últimos 30 días hubo 180 «pasajero por día» con viaje, entre los dos entornos: unas 360 llamadas al mes si se activara para todos. El tope es 900, compartido con conductores.
- **Probar antes de activar:** dibujos, foto de una pantalla, foto impresa y otra persona. Todavía no hay ningún rechazo registrado que demuestre que funciona.
- **Decidido (propietario, 2026-12-22):** las fotos del pasajero **nunca quedan pendientes ni las revisa una persona**; eso es solo para los conductores. Al cambiar la foto desde el Perfil se compara con la anterior; si no coincide (`27s-foto-no-coincide`), se le dice y toma otra. Al **tercer intento** no se bloquea a nadie: si es una persona real, esa foto pasa a ser la de perfil («Esta es ahora tu foto de perfil.») y la referencia de las siguientes; si es un dibujo o no se ve una cara, nunca se guarda, pero el viaje se puede pedir igual («Sigue con tu viaje. Te pedimos la foto la próxima vez.»). Vale para el Perfil, el primer viaje y la selfie del día. Cada caso queda anotado en `passenger_identity_checks.decision` (`replaced` y `passed`).
- **Cómo quedó hecho:**
  - App: `lib/passenger_photo.dart` (recorrido completo y retrato del Perfil). Se quitó el recorrido con carnet de la app; en el servidor sigue para las versiones instaladas.
  - Servidor: función `passenger-photo-check` y migraciones `20261223000000_foto_pasajero_primer_viaje` y `20261223010000_foto_pasajero_sin_revision` (quita la revisión y el límite diario, y agrega la regla de los 3 intentos). Cada intento gasta 2 llamadas del tope mensual de Luxand, que se comparte con los conductores.
  - Para saber si hay una cara se usa la comparación de Luxand (con la referencia o, la primera vez, con la misma foto) en vez del detector propio. Por eso la primera foto cuesta 2 llamadas y no 1.
  - «Pedir mi viaje sin foto» vale 30 minutos y nunca después de un rechazo.
  - El botón de cámara del Perfil solo sale donde la verificación está encendida (hoy, Producción de Iquique).
- ⬜ **Falta probar con un teléfono:** persona real, dibujo, foto de una pantalla, foto impresa y otra persona.

## 10. Rediseño de «Cupones y beneficios»

- **Hoy** (`lib/benefits_page.dart`): cuatro pestañas («Vista general», «Cupones», «Reglas», «Fidelidad») que repiten lo mismo, con textos largos. Los cupones de comida están en otra pantalla (`lib/delivery_customer_coupons_page.dart`).
- **Queda:** una sola pantalla. Detalle en `ESPECIFICACION.md` 4.28; capturas `33` a `33d`. En Perfil vuelve la fila «Cupones y beneficios», que faltaba en la maqueta.
- La pantalla del conductor (retos y referidos) usa el mismo archivo y no cambia.

## 11. La barra inferior se oculta al deslizar

- **Pedido del propietario** (con un video de ejemplo): al deslizar para ver más abajo, la barra de Inicio, Billetera, Historial y Perfil se oculta; al volver hacia arriba, aparece de nuevo.
- Vale en Inicio, Billetera, Historial, Perfil, Restaurante y Súper. Detalle en `ESPECIFICACION.md` 4.1.

## 12. «Fija tu destino»: textos blancos al entrar

- «Arrastra el mapa para mover el marcador» y «¿A dónde vas?» usaban el gris de fondo como color de letra. Ahora usan el gris de letra `#4B5563`.

## 13. La billetera se ve como un cupón y solo vale con precio fijo

- **Pedido del propietario:** quitar el texto «Pagas $ N con tu billetera y $ N al conductor» y mostrarlo como un cupón: precio tachado al lado y «Pagarás $ N».
- **Regla:** el precio ofertado nunca lleva descuento, ni de billetera ni de cupón. Motivo: si el pasajero tiene 6 y ofrece 10, el conductor acepta 10 y no queda claro quién paga el resto.
- **Al pasarlo a la app:** hoy la app sí deja usar la billetera con precio ofertado (`_MixedWalletToggle`, `mixed_wallet_guard`). Hay que cambiar la app **y** el servidor. Detalle en `ESPECIFICACION.md` 4.4.

## 14. Esqueletos de carga

- **Pedido del propietario:** donde la app carga información, mostrar esqueletos (formas grises con brillo) en vez del círculo que gira, en todas las secciones del pasajero, en la app y en la maqueta.

## 15. La dirección de entrega bajo el título en Restaurante y Súper

- **Pedido del propietario:** hoy solo se ve la palabra «Restaurante» y no se nota que al tocarla se cambia la ubicación. Debe verse debajo la ubicación actual del cliente o la que escogió. Igual en Súper.
- **Diseño:** en `ESPECIFICACION.md` 4.16, punto 1.

## 16. Portadas nuevas de Restaurante y Súper

- **Pedido del propietario:** la portada de hoy se ve sencilla y sus partes no cuadran. Quiere categorías arriba, anuncios de los locales, los mejores restaurantes, promociones y descuentos, los más vendidos y la lista de locales hacia abajo. Súper con la misma secuencia, adaptada.
- **Diseño:** `ESPECIFICACION.md` 4.16.

**Hecho (2026-12-22, aprobado por el propietario):** app en `lib/market_cover.dart`, servidor en `marketplace_service_cover_v1` y panel (editor de banners: «Local del anuncio», «Desde» y «Hasta»). Detalles para quien siga:

- «Los más pedidos» y «Los más vendidos» cuentan pedidos **entregados** del mismo entorno en 7 días. Si hay menos de 3 productos distintos se miran 90 días y el texto pasa a «Lo que más se pide en tu ciudad».
- «Los mejores restaurantes» aparece desde 2 locales.
- El anuncio sin foto usa la del local. Sin local es un aviso de Express, sin la palabra «Anuncio» y sin botón.
- Las 13 fotos de categoría van en `assets/market/` (Unsplash); la que se suba en el panel tiene prioridad. Las fotos de locales, platos y anuncios de la maqueta son de relleno: se cargaron solo en Prueba (Iquique) con locales DEMO (`20261223040000`); en Producción van las reales.
- La dirección de arriba es la misma del pago. Sin elegir nada, manda la ubicación actual si está dentro de la zona; si no, la dirección guardada.

## 17. Mapa de «Entrega» en el pago

- **Pedido del propietario (2026-12-22):** la ruta se veía lejos, sin centrar y en línea recta, y los íconos grandes tapaban el mapa.
- **Hecho:** ruta por calles, completa y centrada, e íconos de 26 px (antes 38). En el seguimiento del pedido, los íconos bajan de 42 a 32 y el del repartidor de 46 a 36.

## 18. «En curso» en el inicio

- **Pedido del propietario (2026-12-22):** con viajes, envíos o pedidos en marcha, verlos en el inicio en un carrusel, sin tener que ir a Historial.
- **Aprobado («Así está bien») y pasado a la app el 2026-12-22.** Diseño y datos en `ESPECIFICACION.md` 4.1.0.
- **Falta:** probarlo en teléfono con viajes, envíos y pedidos reales a la vez.
| 27 | 2026-12-26 | Viajes: si el precio fijo es más barato que la oferta, se ven las dos filas y se elige; si no, una sola. Tocar la oferta quita cupón, billetera y Moto Plus. Envíos sin cambio | ✅ (4; capturas sin rehacer) | ✅ (sin unir) | ⬜ tarifas por zona aparte; la app no cambia el servidor |
| 28 | 2026-12-26 | Efectos de movimiento: la foto del local crece, el producto vuela al carrito y la ruta del pedido se dibuja (`ESPECIFICACION.md`, «Efectos de movimiento») | ✅ (aprobación del propietario pendiente) | ⬜ | ⬜ no aplica |
| 29 | 2026-12-29 | Envíos: el remitente sale ya escrito con el nombre y teléfono de la cuenta, se puede cambiar; abre en Destinatario | ✅ (3; capturas sin rehacer) | ✅ (#1339) | No aplica |
| 30 | 2026-12-30 | Envíos: al entrar sale una ventana con las condiciones (10 kilos como máximo, qué se puede y qué no) y una casilla para aceptarlas | ✅ (capturas sin rehacer) | ✅ (#1340) | No aplica |
