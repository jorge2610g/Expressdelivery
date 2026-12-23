# Maquetas

Aquí están todas las maquetas de Express. Son diseño: no forman parte de la app ni se publican en la web.

## Cuál usar

| Carpeta | Qué es | ¿Vigente? |
|---|---|---|
| [`flujo-pasajero/`](flujo-pasajero/LEEME.md) | Toda la app del pasajero: viajes, envíos, restaurante, súper, billetera, perfil y registro. La acompaña `ESPECIFICACION.md` | **Sí, es la referencia** |
| [`flujo-conductor/`](flujo-conductor/LEEME.md) | Toda la app del conductor. Las reglas de cada pantalla están en su `LEEME.md` | **Sí, es la referencia** |
| `icono-navidad/` | Ícono navideño: opciones y archivos finales | Sí |
| [`anteriores/`](anteriores/LEEME.md) | 12 maquetas de los primeros días, ya reemplazadas | No: solo historia |
| `2026-12-21_pedir_viaje_modelo_E.html` | Primer prototipo de pedir un viaje | No: solo historia |

Si algo no coincide, mandan `flujo-pasajero/` y `flujo-conductor/`.

## Para otra IA u otra sesión

**Con Claude (se ve y se toca igual que la original):**

1. Leer el `LEEME.md` de la carpeta y, en la del pasajero, `ESPECIFICACION.md` y `CAMBIOS_PENDIENTES.md`.
2. Crear un artifact nuevo de tipo «Design» (lienzo de diseño).
3. Subir los archivos de `proyecto/` al artifact, en `project/` y con el mismo nombre: los `.dc.html` y `canvas.json`. Las imágenes ya van dentro de cada archivo.
4. Para cambiar algo, editar `generador/`, volver a generar y subir el resultado. No se edita `Prototipo.dc.html` a mano.

**Con otra IA, sin ese lienzo:** los `.dc.html` sueltos no se dibujan bien en el navegador. Usar las imágenes de `capturas/` (una por pantalla y estado) junto con la especificación, y leer el `.dc.html` para medidas, colores y textos exactos.

**Generar** (desde la raíz del repositorio, solo pide Python 3):

```
python3 -I docs/maquetas/flujo-pasajero/generador/proto.py
python3 -I docs/maquetas/flujo-conductor/generador/proto.py
python3 -I docs/maquetas/flujo-conductor/generador/flujos.py
```

No hace falta correr `flujo-pasajero/generador/gen.py` ni `flujo-conductor/generador/modelos.py`: rehacen tableros viejos que se guardan como quedaron. Los dibujos y el ícono (`generador/ilustraciones/`) ya están exportados en `generador/img/` e `icono-navidad/`.

**Reglas del propietario:** no inventar funciones, no quitar controles que la app ya tiene, y guardar aquí cada cambio de la maqueta.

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
