# Cambios pendientes del pasajero (dictados por el propietario)

Lista de lo que falta cambiar después de publicar el rediseño (PR #1061). Cada punto se cambia primero en la maqueta, que es la referencia, y después en la app o en el servidor.

Estados: ✅ hecho · ⬜ pendiente · ❓ falta una decisión del propietario.

| N.º | Fecha | Qué cambia | Maqueta | App | Servidor |
|---|---|---|---|---|---|
| 1 | 2026-12-22 | Botones flotantes del mapa (tiempo de llegada y demanda) más grandes | ✅ | ⬜ | No aplica |
| 2 | 2026-12-22 | Los cupones son solo para precio fijo; el precio ofertado nunca lleva cupón | ✅ | ⬜ | ⬜ |
| 3 | 2026-12-22 | Activar precio fijo en Iquique, solo en Pruebas | ✅ | No aplica | ⬜ |
| 4 | 2026-12-22 | Puntos fijos de recogida en las calles (esquinas y mitad de cuadra) | ✅ (paso 5) | ⬜ | ⬜ |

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
- ❓ **Trinidad en Producción:** Mototaxi solo tiene precio ofertado y el cupón `MIPRIMERVIAJE` (30 %) está activo. Con esta regla, ese cupón deja de poder usarse ahí hasta activar el precio fijo.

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
- ❓ **Sin puntos cerca** (D11): propuesta, dejar el punto libre como hoy, para que nadie se quede sin pedir.
