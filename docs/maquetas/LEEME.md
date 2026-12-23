# Maquetas

Las maquetas de Express son dos: la del pasajero y la del conductor. Son diseño: no forman parte de la app ni se publican en la web.

## Cuál usar

| Carpeta | Qué es | ¿Vigente? |
|---|---|---|
| [`flujo-pasajero/`](flujo-pasajero/LEEME.md) | Toda la app del pasajero: viajes, envíos, restaurante, súper, billetera, perfil y registro. La acompaña `ESPECIFICACION.md` | **Sí, es la referencia** |
| [`flujo-conductor/`](flujo-conductor/LEEME.md) | Toda la app del conductor. Las reglas de cada pantalla están en su `LEEME.md` | **Sí, es la referencia** |
| `icono-navidad/` | Ícono navideño: opciones y archivos finales | Sí |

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
