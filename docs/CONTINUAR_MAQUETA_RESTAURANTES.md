# Panel de restaurantes igual a su maqueta (2026-12-24): terminado

> Terminado por la misma sesión que escribió estas instrucciones, a pedido del propietario. El resultado está en «Informe», al final.

Instrucciones para la sesión que termina este trabajo. Después, la sesión que las escribió comprueba punto por punto si se cumplió.
La parte del panel de administración, la más larga, está en `Adminexpress/docs/CONTINUAR_MAQUETA_PANEL.md`. **Leer las dos.**

## Qué pidió el propietario

Que el panel de restaurantes (web `https://expressviajes.online/restaurantes/` y app Android) quede igual a su maqueta, `docs/maquetas/flujo-restaurante/`. Manda la maqueta: se cambia el código. Al terminar, publicar la web y avisar.

## Desde dónde seguir

- Rama `claude/upbeat-brahmagupta-bjo6oh`. **`main` y la web publicada NO tienen nada de esto.** Si trabajas en otra rama, créala desde ella: `git fetch origin claude/upbeat-brahmagupta-bjo6oh && git checkout -B <tu-rama> FETCH_HEAD`.
- Leer antes `CLAUDE.md` y `AGENTS.md`. Hablar siempre en español. Modelos de los agentes: los de `CLAUDE.md`.

- PR en borrador: #1173 (y Adminexpress #386). Seguir en ellos o, con otra rama, abrir uno nuevo y cerrar el borrador al unir.
- Artefactos: los enlaces de `docs/maquetas/LEEME.md` son de otra cuenta; en la sesión que escribió esto las maquetas están en `2aEM3r7DbyAVcMZM4skCLd` (restaurante) y `XrTeaaN21vdmWVZLYQYVcg` (administrador). Actualizar el que abra tu cuenta. Los archivos del repositorio son los que mandan.

## Cómo comparar

```bash
docs/maquetas/flujo-restaurante/comparar/comparar.sh /ruta/de/salida   # ~1 min
git checkout test/design/goldens/repartidor_* analysis_options.yaml    # los cambia solo, no son de este trabajo
```

Mirar **todas** las imágenes de `/ruta/de/salida/pares`: `w_*` computadora, `t_*` teléfono. Izquierda, maqueta; derecha, código. No cuentan los nombres, montos, moneda, fechas ni el dibujo del mapa; tampoco la barra superior y el menú, que algunas capturas no incluyen.

## Qué está hecho

Tema propio del portal (sin tocar el de pasajeros y conductores), botones, campos, interruptores, ventanas, tarjetas y cifras; Inicio, Pedidos, alarma de pedido nuevo, sonidos, chat, cancelar, Productos, Editar producto, Categorías, Horarios, Balance, Pagos, Reportes, Reseñas, Perfil, Soporte, Solicitar repartidor, Mis solicitudes e Ingreso. En las 36 comparaciones (18 de computadora y 18 de teléfono) ya se ve casi igual.

Pruebas del 2026-12-24 con este código: 200 de restaurantes, comercios y marketplace en verde; `flutter analyze` sin errores en lo tocado. **La suite completa del repositorio no se pasó.**

## Qué falta

- [x] Sombra inferior de las tarjetas y del bloque azul (Inicio, Balance, Productos y Reportes en teléfono): se ve como una franja dura; en la maqueta es suave.
- [x] Productos, teléfono: el nombre largo se corta («Combo familiar con papas y bebida gran…»); en la maqueta cabe entero en dos líneas.
- [x] Solicitar repartidor, teléfono: «Con cuánto paga el cliente (…, opcional)» se corta; en la maqueta cabe.
- [x] Horarios, teléfono: las horas de arriba no quedan sobre sus marcas (6h y 10h muy juntas) y el tramo 18:00 – 23:59 lleva texto dentro; en la maqueta ese tramo corto no lo lleva. Separación «11:00 – 15:00 · 18:00» con espacios simples.
- [x] Editar producto: hueco entre la opción y su precio («Mediana +CLP 3.000») y alturas de los campos un poco mayores que en la maqueta.
- [x] Barra lateral en computadora: «Cambiar contraseña» y «Cerrar sesión» fijos abajo, como en la maqueta (comprobar con una ventana baja).
- [x] Capturas con asignación manual, botón «Pedir repartidor» y Mercado Pago conectado, para comparar esos estados.
- [x] **Nunca comparadas** (hechas, salvo el menú del cliente; ver Informe): ventanas pequeñas (categoría nueva, tramo de horario, cuenta bancaria, mensaje rápido, clave de Mercado Pago, subir comprobante, grupo de opciones, cambiar contraseña), estados vacíos y de error, y el menú que ve el cliente (`/local/<nombre>`). Códigos en `docs/maquetas/flujo-restaurante/generador/` (`pantallas_*.js`, `ventanas.js`); se añaden a `comparar.sh` y `pares.py`.
- [x] Revisar el diff completo contra `main`: que ninguna función, texto de negocio ni permiso se haya perdido, y que las pruebas `*_shot_test.dart` cambien solo en fuentes, tema y datos, sin quitar comprobaciones.
- [ ] La app Android: su `main` propio está en `jorge2610g/Express_Restaurante`; comprobar que hereda el tema del portal.

## No hacer

- **No** programar la devolución automática de Mercado Pago (C21, C23 a C25, H13, H14 y grupo I de la maqueta): el propietario la tiene en pausa. El aviso amarillo «tienes que devolvérselo» se queda.
- No cambiar los valores de `ExpressTheme.light()`: los usan pasajeros y conductores.
- No cambiar consultas, dinero ni textos de negocio. No crear interruptores.
- No tocar los PR #1003, #909, #880 y #879. No generar APK sin «genera APK» literal.

## Terminar

1. Repetir la comparación hasta que coincida y mirar cada imagen.
2. `flutter analyze` y **la suite completa** en verde, sin saltar ninguna.
3. Línea en `docs/CHANGELOG.md` y estado en `docs/ESTADO_ACTUAL.md`. Marcar aquí lo hecho y escribir abajo el informe.
4. PR listo, comprobaciones en verde, unir y comprobar `https://expressviajes.online/version.json`.
5. En `Express_Restaurante`: `tool/sincronizar_portal.py`, PR y unir, **sin APK**.
6. Avisar al propietario con lo que quedó igual, lo que no y por qué.

## Informe de la sesión que termina

- **Igual a la maqueta**, comparado lado a lado en computadora y teléfono: todas las pantallas del panel, 19 ventanas y 8 estados vacíos.
- **Diferencias a propósito:** la devolución automática de Mercado Pago sigue en pausa, así que se conserva el aviso «tienes que devolvérselo»; el progreso del pedido usa un solo tamaño de letra; Reseñas sin reseñas conserva su título.
- **No es igual:** el menú que ve el cliente en `/local/<nombre>` (H2 a H5). Usa la pantalla de tienda de la app de pasajeros; cambiarlo requiere decisión del propietario.
- **Sin comparar:** ventanas de QR de Bolivia, selectores de fecha y hora (son los del sistema), mapa en vivo, boleta impresa, confirmación al cambiar la forma de pago y los errores de ingreso (A2, A4 y A5).
- **Pruebas:** la suite completa, 1.789 en verde. Nada de esto se probó en un teléfono real.
