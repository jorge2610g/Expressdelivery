# Cambios pendientes del pasajero (dictados por el propietario)

Lista de lo que falta cambiar después de publicar el rediseño (PR #1061). Cada punto se cambia primero en la maqueta, que es la referencia, y después en la app o en el servidor.

Estados: ✅ hecho · ⬜ pendiente · ❓ falta una decisión del propietario.

| N.º | Fecha | Qué cambia | Maqueta | App | Servidor |
|---|---|---|---|---|---|
| 1 | 2026-12-22 | Botones flotantes del mapa (tiempo de llegada y demanda) más grandes | ✅ | ⬜ | No aplica |
| 2 | 2026-12-22 | Los cupones son solo para precio fijo; el precio ofertado nunca lleva cupón | ✅ | ⬜ | ⬜ |
| 3 | 2026-12-22 | Activar precio fijo en Iquique, solo en Pruebas | ✅ | No aplica | ⬜ |
| 4 | 2026-12-22 | Puntos fijos de recogida en las calles (esquinas y mitad de cuadra) | ✅ (paso 5) | ⬜ | ⬜ |
| 5 | 2026-12-22 | Precio fijo en Trinidad (Producción) junto con el ofertado; cupones solo en el fijo | ✅ (4 y 4d) | ⬜ | ⬜ |
| 6 | 2026-12-22 | El cupón de primer viaje se pone solo, en el precio fijo | ✅ (4d) | ⬜ | ⬜ |
| 7 | 2026-12-22 | La billetera respeta el cupón: si no queda nada por pagar, no se ofrece | ✅ (4d y 4e) | ⬜ | Revisado |
| 8 | 2026-12-22 | Fondo de «Tu próximo viaje es gratis» que se cambia desde el panel; ahora, navideño | ✅ (paso 1) | ⬜ | ⬜ y panel |

## 1. Botones flotantes del mapa más grandes

- **Hoy:** en `lib/passenger_route_card.dart`, `_RouteStatsPill` y `_DemandMeter` se ven muy pequeños.
- **Queda:** los dos de 52 px de alto. El de la ruta va en dos líneas: «9 min · 3.4 km» (16 px) y «Llegada 6:07 pm» (13 px). Medidas en `ESPECIFICACION.md` 4.4. Capturas `04-ruta-abierta` y `04b-ruta-cerrada`.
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
  4. El servidor comprueba que el origen sea un punto válido, sin romper las versiones instaladas de la app.
- **Sin calles cerca** (D11), decidido por el propietario el 2026-12-22: si Mapbox no tiene calles en ese lugar, la persona pone el punto a mano, como hoy. El servidor también lo acepta en ese caso.

## 5. Trinidad: precio fijo y ofertado a la vez

- **Orden del propietario (2026-12-22):** activar el precio fijo en Trinidad y dejar activo el ofertado, con la misma regla: el cupón solo va al precio fijo.
- **Hoy:** `motorcycle` y `motorcycle_comfort` están en `offer` en Producción y en Pruebas. Quedan en `both`.
- **Orden de salida:** junto con el punto 2 ya publicado, para que nadie use un cupón en el ofertado mientras tanto. Afecta a pasajeros y conductores reales: probar antes en Pruebas y revisar la tarifa fija que calcula el sistema en Trinidad.
- Al llegar un pedido de precio fijo, al conductor se le asigna por turnos; no puede contraofertar.

## 6. Cupón de primer viaje puesto solo

- Al abrir «Tu ruta y pedir», si la persona tiene el cupón de primer viaje, queda elegido «Precio fijo» con el cupón ya puesto (captura `04l-primer-viaje`). Puede quitarlo o pasar a «Tú eliges tu precio», y entonces va sin cupón.
- **Hoy:** la app ya lo busca con `auto_first_trip_coupon_v1` (`_tryAutoFirstTripCoupon`), pero también lo pone en el ofertado (`_couponInOfferAllowed` está siempre en `true`). Eso se quita.
- ❓ El propietario dijo «se pone automático en ofertado», pero en el mismo mensaje pidió que el ofertado no lleve cupones. Se anotó en el **precio fijo**; falta que lo confirme.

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
