# Maquetas

Las maquetas de Express son cuatro: pasajero, conductor, restaurante y administrador. Las tres primeras están aquí; la del administrador está en el repositorio del panel, `jorge2610g/Adminexpress`. Son diseño: no forman parte de la app ni se publican en la web.

## Cuál usar

| Carpeta | Qué es | ¿Vigente? |
|---|---|---|
| [`flujo-pasajero/`](flujo-pasajero/LEEME.md) | Toda la app del pasajero: viajes, envíos, restaurante, súper, billetera, perfil y registro. La acompaña `ESPECIFICACION.md` | **Sí, es la referencia** |
| [`flujo-conductor/`](flujo-conductor/LEEME.md) | Toda la app del conductor. Las reglas de cada pantalla están en su `LEEME.md` | **Sí, es la referencia** |
| [`flujo-restaurante/`](flujo-restaurante/LEEME.md) | Todo el panel de comercios, en web y teléfono, como está hoy en el código. Se abre directo en el navegador | **Sí**; los cambios pedidos se listan en su LEEME |
| [`flujo-panel/` en Adminexpress](https://github.com/jorge2610g/Adminexpress/tree/main/docs/maquetas/flujo-panel) | Todo el panel de administración, en computadora y teléfono: como está hoy, lo ya aprobado (P y Q) y el rediseño completo por aprobar (R). Se abre directo en el navegador | **Sí, es la referencia** del panel |
| `icono-navidad/` | Ícono navideño: opciones y archivos finales | Sí |
| `logos-apps/` | Logos elegidos el 23 de diciembre: Restaurantes (R3, bolsa verde) y Admin (A2, tablero), con el archivo editable `logo.svg` | Sí |

Si algo no coincide, mandan `flujo-pasajero/`, `flujo-conductor/`, `flujo-restaurante/` y, para el panel, `flujo-panel/` de Adminexpress.

## Artefactos (del propietario)

| Maqueta | Enlace |
|---|---|
| Pasajero | https://claude.ai/artifact/LSo89XUuLrchi3nLBeosJ3 |
| Conductor | https://claude.ai/artifact/GLw4nstMTvdeNeRK713n3t |
| Restaurante | https://claude.ai/artifact/4nGGAVPU1AoJzubeeUbB8B |
| Administrador | https://claude.ai/artifact/XhNqgh7qTV9cwmsMnqjq19 |

Enlaces comprobados el 2026-12-24. La del pasajero es pública; las otras tres solo las abre el propietario. Los enlaces anteriores ya no abren. Quien no tenga acceso usa los archivos del repositorio, que son los mismos.

**Regla (2026-12-24):** cada cambio de pantalla o de flujo va a la vez en la maqueta y en el código. Orden: editar `generador/`, volver a generar, actualizar el mismo artefacto (no crear otro) y cambiar el código en el mismo pedido.

## Para otra IA u otra sesión

**Con Claude (se ve y se toca igual que la original):**

1. Leer el `LEEME.md` de la carpeta y, en la del pasajero, `ESPECIFICACION.md` y `CAMBIOS_PENDIENTES.md`.
2. Crear un artifact nuevo de tipo «Design» (lienzo de diseño).
3. Subir los archivos de `proyecto/` al artifact, en `project/` y con el mismo nombre: los `.dc.html` y `canvas.json`. Las imágenes ya van dentro de cada archivo.
4. Para cambiar algo, editar `generador/`, volver a generar y subir el resultado. No se edita `Prototipo.dc.html` a mano.

**Con otra IA, sin ese lienzo:** los `.dc.html` sueltos no se dibujan bien en el navegador. Usar las imágenes de `capturas/` (una por pantalla y estado) junto con la especificación, y leer el `.dc.html` para medidas, colores y textos exactos.

**La del restaurante y la del administrador** son páginas normales: basta abrir su `proyecto/index.html`, o subir ese archivo como artifact.

**Generar** (desde la raíz del repositorio, solo pide Python 3):

```
python3 -I docs/maquetas/flujo-pasajero/generador/proto.py
python3 -I docs/maquetas/flujo-conductor/generador/proto.py
python3 -I docs/maquetas/flujo-conductor/generador/flujos.py
python3 -I docs/maquetas/flujo-restaurante/generador/armar.py
```

La del administrador, desde la raíz de Adminexpress: `cd docs/maquetas/flujo-panel/generador && python3 -I armar.py`.

No hace falta correr `flujo-pasajero/generador/gen.py` ni `flujo-conductor/generador/modelos.py`: rehacen tableros viejos que se guardan como quedaron. Los dibujos y el ícono (`generador/ilustraciones/`) ya están exportados en `generador/img/` e `icono-navidad/`.

**Reglas del propietario:** no inventar funciones, no quitar controles que la app ya tiene, y guardar aquí cada cambio de la maqueta.
