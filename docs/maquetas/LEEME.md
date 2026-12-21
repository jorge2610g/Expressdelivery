# Maquetas

Prototipos interactivos para revisar diseños antes de programarlos. No forman parte de la app: se abren con doble clic en el navegador y funcionan sin internet.

## 2026-12-21 · Pedir un viaje, pantalla por pantalla (modelo E)

Archivo: `2026-12-21_pedir_viaje_modelo_E.html`. A la izquierda tiene la lista de pantallas y a la derecha un teléfono donde todo se puede tocar: inicio, fijar destino en el mapa, escribir la dirección, punto de partida (hasta 200 m), ruta y precio (oferta o precio fijo, cupones, pago, programar), buscar conductor, ofertas, conductor en camino, PIN, en viaje y calificar.

### Revisión (2026-12-21) — pendientes antes de programarla

Editar origen y destino:

1. La barra de arriba de «Tu ruta» siempre abre el campo del origen y lo deja vacío. Lo normal es cambiar el destino: mostrar las dos direcciones escritas y abrir la que se toca.
2. Después de cambiar una dirección no se vuelve a «Tu ruta»: si se elige de la lista, va a «Confirma el punto de partida»; si se fija el origen en el mapa, va directo a la ruta. Debe ser siempre igual.
3. El punto de partida no sigue al origen nuevo: con origen «Mall Zofri» sigue diciendo «Tu ubicación actual» y el círculo de 200 m queda en la ubicación del teléfono.

Otros detalles:

- El ícono de pago no cambia al elegir Billetera o QR (siempre el de efectivo).
- El cupón «VIAJE GRATIS» queda guardado como «BIENVENIDA −$1.000» y no pasa a precio fijo.
- La pantalla final dice «[PRECIO]» y siempre muestra «Viaje gratis» con total $0.
- «Buscando conductor» dice «Ofreciendo tu tarifa» aunque se haya elegido precio fijo; el contador «2:53» no avanza.
- Horas mezcladas («6:07 pm» y «18:30») y dos letras (Inter y Roboto) en la misma pantalla.

Para la app real: al editar hay que recalcular distancia, tiempo y precio, y volver a revisar el mínimo y el cupón. Cambiar el destino con el viaje en curso cambia lo que se cobra: es una función grande y hay que preguntar al propietario si lleva interruptor.
