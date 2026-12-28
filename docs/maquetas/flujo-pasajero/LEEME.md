# Maqueta del flujo del pasajero

Copia en el repositorio de la maqueta interactiva «Express · Editar origen y destino» (artifact de Claude, lienzo de diseño). Se guarda aquí para que no se pierda cuando termina una sesión.

- Artifact: https://claude.ai/artifact/PATx5rGfZU7jFY8GEcZ2Wa
- Es solo diseño: no es código de la app ni se publica en la web.
- **Para pasar la maqueta a la app, leer primero [`ESPECIFICACION.md`](ESPECIFICACION.md)**: reglas, pantalla por pantalla, dónde está cada cosa en el código, decisiones pendientes y lista de verificación.

## Qué hay

| Ruta | Qué es |
|---|---|
| `ESPECIFICACION.md` | Qué y cómo pasar de la maqueta al código, sin inventar nada. |
| `CAMBIOS_PENDIENTES.md` | Lo que el propietario fue dictando después de publicar: qué falta en la maqueta, en la app y en el servidor. |
| `capturas/` | Una imagen por pantalla y estado de la maqueta (mismo número que en la especificación). |
| `proyecto/Prototipo.dc.html` | Prototipo interactivo (modelo E): inicio, buscar destino, «Fija tu destino», tu ruta y pedir (con carrusel de servicios, precio ofertado y precio fijo, cupón, demanda), buscando conductor, ofertas, conductor en camino, llegó, en viaje, QR de pago, viaje programado y calificación. Arriba tiene los pasos para saltar a cada pantalla. |
| `proyecto/Main.dc.html`, `proyecto/Inicio-A…E.dc.html` | Primeras pantallas y los cinco modelos de inicio que se compararon. |
| `proyecto/canvas.json` | Posición de cada tablero en el lienzo. Lo guarda la propia página: no editar a mano. |
| `generador/proto.py` | Genera `proyecto/Prototipo.dc.html`. Es la fuente: los cambios del prototipo se hacen aquí. |
| `generador/pedidos.py` | Pedidos de Restaurante y Súper (menú, carrito, pago y seguimiento). Lo usa `proto.py`; aquí las llaves van normales. |
| `generador/efectos.py` | Efectos de movimiento: la foto del local crece, el producto vuela al carrito y la ruta del pedido se dibuja. |
| `generador/llamada.py` | Llamada con el teléfono bloqueado y en segundo plano (también la usa la maqueta del conductor). |
| `generador/soporte.py` | Avisos, Ayuda y soporte, chat, Calificaciones, Contactos de confianza y Privacidad. |
| `generador/lugares.py` | Lugares guardados. |
| `generador/pagos.py` | Métodos de pago (preferido para viajes). |
| `generador/cuenta.py`, `generador/img/` | Conducir con Express, cerrar sesión, entrar y crear cuenta. |
| `generador/arranque.py`, `generador/ilustraciones/` | Dibujos de categorías, animaciones de arranque e ícono navideño (`docs/maquetas/icono-navidad/`). |
| `generador/registro.py` | Registro de conductor rediseñado. |
| `generador/vehdoc.py` | Vehículo y documentos: corregir lo rechazado. |
| `generador/cerca.py` | «Cerca de ti» y «Fija tu destino»: mapa vivo con conductores. También el inicio sin cobertura o sin servicios activos (pasos «1q» y «1r», y el botón «Simular» del inicio). |
| `generador/inicio4.py` | Inicio con Restaurante o Súper activo: secciones debajo del mapa. |
| `generador/perfil.py` | Editar perfil, foto y verificación por WhatsApp. |
| `generador/precio.py` | Propuesta (sin aprobar): «Tarifa propuesta por el conductor» y aviso bajo lo sugerido. |
| `generador/sin_destino.py` | Propuesta (sin aprobar): «Pedir sin destino»: Express solo conecta, de la recogida a calificar. |
| `generador/gen.py` | Generador antiguo de `Main` e `Inicio-A…E`. Solo historia: si se corre, reescribe esos tableros y `canvas.json`. |

Los archivos `.dc.html` necesitan el lienzo de diseño de Claude para verse; abiertos sueltos en el navegador no se ven bien.

## Cómo se actualiza

1. Cambiar `generador/proto.py` (es un f-string de Python: las llaves de JS y de las plantillas van dobladas).
2. Generar: `python3 -I docs/maquetas/flujo-pasajero/generador/proto.py` desde la raíz del repo.
3. Subir `proyecto/Prototipo.dc.html` al artifact.
4. Rehacer las capturas que cambiaron y actualizar `ESPECIFICACION.md`.
5. Guardar aquí, en un PR, el `proto.py` y la maqueta tal como quedó en el artifact (si la página guardó cambios propios, se copian del artifact).

**Foto de la entrega (propietario, 2026-12-24):** al terminar un envío y en su detalle del Historial se muestra la foto con la que se entregó (no la de recogida); sin foto no deja hueco. Lo mismo en un pedido de restaurante o súper entregado (Pedido 8) y al abrirlo desde el Historial, con «Así se entregó tu pedido» al verla grande. En la app: `lib/delivery_photo_card.dart`.

Regla del propietario (2026-12-21): cada cambio de la maqueta se guarda también en este repositorio.
