# Maqueta del restaurante (web y teléfono en una sola)

Todo el panel de comercios tal como está en el código al 24 de diciembre de 2026 (PR #1166 incluido). Es el punto de partida para decidir qué cambia: no trae ideas nuevas.

**Una sola maqueta, dos vistas.** Cada pantalla se escribe una vez y se dibuja a 1280 px (Web) y a 360 px (Teléfono) con los mismos datos. Lo que se cambia en una cambia en la otra, igual que en el portal real.

## Cómo verla

- Abrir `proyecto/index.html` en un navegador. No necesita internet ni lienzo de diseño.
- Arriba: **Web / Teléfono / Las dos**, «Simular pedido nuevo» y «Simular el otro lado» (hace lo que harían el cliente o el repartidor en el pedido abierto).
- Al costado: las 123 pantallas y ventanas con su código (A1, C4, E5…). Se puede entrar directo con `index.html#c4`.
- Abajo del índice, **Casos**: vacía, cargando, con error; solo menú, solo repartidor o ambos; dueño o personal; restaurante o supermercado; Pagos, Mercado Pago y efectivo encendidos o no; mapa en vivo del repartidor encendido o apagado; varios locales.
- `capturas/`: una imagen por código, con las dos vistas.

## De dónde sale cada parte

| Código | Sección | Archivo de `lib/` |
|---|---|---|
| A | Ingreso, contraseña, cuenta sin comercio | `restaurant_portal_web.dart`, `restaurant_password.dart` |
| B | Inicio, menú lateral, barra, aviso de administrador, impresión | `restaurant_shell.dart`, `restaurant_printer.dart` |
| C | Pedidos, detalle, transferencia en 3 pasos, asignación, boleta | `marketplace_merchant_page.dart`, `merchant_order_courier.dart`, `shipping_tracking.dart`, `marketplace_settlement_cards.dart`, `restaurant_receipt.dart` |
| D | Solicitar repartidor, mis solicitudes, mapa en vivo | `restaurant_courier_page.dart`, `restaurant_courier_live_map.dart` |
| E | Productos, editor, categorías, horarios | `marketplace_merchant_catalogue.dart`, `restaurant_product_editor.dart`, `restaurant_portal_pages.dart` |
| F | Balance, pagos, reportes, reseñas | `marketplace_merchant_settlements.dart`, `restaurant_payments_page.dart`, `restaurant_portal_pages.dart` |
| G | Perfil, perfil solo repartidor, soporte | `restaurant_portal_pages.dart`, `restaurant_courier_profile.dart` |
| J | Empresa de envíos | `shipping_*.dart`, `restaurant_shell.dart` |

## Para cambiar algo

1. Editar `generador/`: `estilos.css`, `piezas.js` (botones, tarjetas, campos), `datos.js` (ejemplos y estados), `pantallas_a.js` y `pantallas_b.js` (secciones), `ventanas.js` (diálogos), `marco.js` (índice y acciones; no es parte de la app).
2. `python3 -I docs/maquetas/flujo-restaurante/generador/armar.py`. No se edita `proyecto/index.html` a mano.
3. Solo si se usa un icono nuevo: `python3 generador/iconos.py /ruta/flutter` (pide `fonttools` y `brotli`).

## Cambios de diseño por aprobar (23 de diciembre)

- **El local ya no libera el pedido ni confirma pagos.** Se quitan la tarjeta «Liberar pedido al repartidor», «Ya le pagué» y «Recibí el pago». El repartidor confirma en su teléfono antes de retirar (maqueta de conductor, 3c a 3g) y el local solo ve el resultado (C16). «Cambiar a efectivo / transferencia» se conserva en la tarjeta del pago (C17).
- **Asignación automática o manual** (B1 y B11; el pedido en C18 y C19). Un solo interruptor por local y un solo lugar: Inicio, encima de los accesos directos. No va en Pedidos ni en Perfil.
  - *Automática:* lo ya pagado pasa solo a Preparando, incluidos los pagados que esperaban al encenderla. Efectivo y transferencia los acepta o revisa el local; al hacerlo pasan a Preparando. A los 15 minutos de entrar en Preparando se busca repartidor. «Pedido listo» lo adelanta.
  - *Manual (así empieza):* todo pedido espera a que lo acepten y el repartidor se busca al tocar «Pedido listo». **Hoy los 15 minutos corren para todos los locales; con esto solo corren en automática.**
- **Alarma de pedido nuevo** (B4, B7 a B10). Ventana sobre cualquier pantalla y sonido fuerte en bucle hasta «Aceptar pedido». «Ver pedido» silencia 1 minuto y queda una franja. En automática también suena, pero el pedido ya está en Preparando: aceptar solo confirma que lo vieron. No suena por un pago en línea que todavía no se confirma.
  - Seis sonidos propios (`generador/sonidos.py`), guardados por equipo; el altavoz de la barra abre el selector. Con el navegador sin permiso de sonido sale la franja B10.
  - Hoy la web hace dos pitidos suaves una sola vez. La boleta se pregunta después de aceptar.
- **Cancelar pedido con motivo** (C20, C21): hasta que el repartidor lo retira. El cliente ve el motivo; si había repartidor, se le avisa y queda libre. El dinero se devuelve según «Reembolso», abajo. Hoy solo existe «No puedo atender · cancelar» en el paso 1 de transferencia y no pide motivo.
- **Reembolso por Mercado Pago al cancelar** (C20, C21, C23 a C26, H13, H14, I1 a I5). Sale de la cuenta de Mercado Pago del local.
  - *Local, sin repartidor asignado:* devuelve todo, automático. *Local, con repartidor asignado:* se le pregunta «¿Reembolsar al cliente?» con el monto. *Ya retirado:* el local no puede cancelar.
  - *Admin:* puede cancelar en cualquier momento antes de la entrega, también si ya se retiró, y siempre elige si reembolsa el total. Escribe el motivo.
  - *Sin reembolso:* queda quién lo decidió y cuándo; el cliente tiene «Chat con el local» y «Soporte de Express»; el local y el admin conservan «Reembolsar ahora»; **el admin recibe un aviso cada vez que lo decide un local** (I1).
  - *Si Mercado Pago falla* (por ejemplo, sin saldo): se reintenta solo y lo ven el local y el admin con el motivo. Nunca se devuelve dos veces. Un pago que entra justo después de cancelar también se devuelve.
  - Efectivo: nada que devolver. Transferencia: la devuelve el local a mano (C26).
  - El grupo I resume solo lo que cambia en el panel (`jorge2610g/Adminexpress`); no es la maqueta completa del panel.
- **Datos del cliente en el pedido** (C3 a C22): nombre, teléfono y correo, con Llamar, WhatsApp, Chat y Correo. **El chat (C22) no existe hoy entre local y cliente en estas pantallas:** hay que hacerlo en el portal y en la app del pasajero.

## Cambios de diseño ya pasados al código

- **E3 · «Nuevo producto» abre la misma pantalla que «Editar»** (pedido del propietario, 27 de diciembre): foto, precio y descuento, opciones, disponibilidad y recomendados, y se crea todo de una vez con «Crear producto». Con Pagos apagado sigue el diálogo corto. Sin categorías, el portal pide crear una primero (la maqueta no dibuja ese aviso). Falta rehacer la captura de E3.
- **Devolución automática al cancelar el local** (C20, C21, C23; publicada el 27 de diciembre). La app pregunta como C23. Diferencias con la maqueta: sin repartidor dice «Se le devolverá el total por Mercado Pago, desde tu cuenta.»; al cancelar no dice «Devolvimos» hasta que Mercado Pago lo confirme; en el pedido cancelado el local lee «La devolución está en proceso», «Devuelto», «No se pudo devolver: motivo. Express lo revisa», «Se eligió no reembolsar» o «Express decide la devolución»; el local no tiene «Reembolsar ahora» ni «Intentar ahora» (se decide una sola vez y reintenta el administrador).
- **Cancelar sin saber si la devolución es automática** (27 de diciembre): si falla la consulta, la app dice «No pudimos comprobar la devolución. Cancela y abre el pedido antes de devolver dinero.»; la maqueta no dibuja este caso.
- **A1, A7 y B3 · política de privacidad y «Eliminar mi cuenta»** (pedido del propietario, 25 de diciembre): están en el ingreso y al pie del menú lateral. A7 explica qué se elimina y abre la página donde se pide; en la app no se borra nada. Faltan rehacer las capturas de A1 y B3 y sacar la de A7.
- **B1 · accesos rápidos arriba, en Web y Teléfono** (pedido del propietario, 23 de diciembre): los cinco accesos pasan de tarjetas al final de la página a una fila de iconos con su nombre debajo, justo bajo el saludo. Llevan a lo mismo y respetan qué secciones tiene el local. En Web la fila va dentro de una tarjeta blanca.

- **F5b · Transferencia sin cuenta bancaria** (pedido del propietario, 25 de diciembre): si el local no tiene una cuenta activa, el cliente no ve «Transferencia» (solo Producción y fuera de Bolivia) y «Pagos» avisa bajo «Transferencia bancaria». El aviso de «ningún método disponible» también cuenta Mercado Pago.
- **A1 y A4 · acceso** (pedido del propietario, 23 de diciembre): se entra con correo o con Google. Una cuenta sin comercio se rechaza, se cierra su sesión y el ingreso dice «Este correo no está registrado como restaurante. Entra con otra cuenta o pide a Express que registre tu local.». En la app, Google vuelve siempre a Express Aliados (pasa por `/aliados/entrar/`), nunca a la web de pasajeros.
- **D8 a D11 · Compartir seguimiento** (pedido del propietario, 23 de diciembre): en «Mis solicitudes», con el repartidor ya asignado, el local manda a su cliente un enlace por WhatsApp. D9 a D11 es la página que abre el cliente (`lib/public_trip_share_page.dart`), con la invitación a descargar Express al final.
- **D6 y D11 · Foto de la entrega del repartidor propio** (pedido del propietario, 24 de diciembre): el repartidor también toma las fotos en lo que pide un restaurante. Los detalles de una solicitud completada (D6) y la página del cliente (D11) muestran solo la de entrega; si no pudo tomarla, D6 dice «Sin foto: motivo», y sin registro no queda hueco. La de recogida la ve solo el administrador.
- **Foto de la entrega en el detalle del pedido** (pedido del propietario, 24 de diciembre): en un pedido del menú ya entregado, «Gestionar pedido» muestra la foto de entrega con su hora, debajo de «Entrega»; si no pudo tomarla, «Sin foto: motivo», y sin registro no queda hueco.

- **Repartidor y seguimiento en el pedido** (pedido del propietario, 24 de diciembre; C11 a C13, C16, C27 y C28): cuando el pedido tiene repartidor, «Gestionar pedido» muestra debajo del estado la tarjeta «Repartidor» (nombre, estrellas, vehículo, placa, Llamar y WhatsApp; sin chat) y «Seguimiento» con el mapa en vivo y la etapa («Va camino al local», «En el local», «Va camino al cliente») con minutos aproximados; el mapa se abre en grande. Entregado: el repartidor sin teléfono y las horas del recorrido, sin mapa. Con el mapa en vivo apagado para la zona solo queda la tarjeta del repartidor. «En el local» se deduce de la posición (a menos de 80 m); no hay un aviso de llegada guardado. Usa las piezas de la sección J. «Simular el otro lado» hace que el repartidor llegue, retire y entregue.
- **J · Empresa de envíos (J1 a J20)** (pedido del propietario, 24 de diciembre). Aprobada y pasada al código: los comercios `companies` usan este módulo (`lib/shipping_*.dart`).
  - El panel pasa a ser un módulo de envíos: Inicio con tablero de envíos, Nuevo envío, Mis envíos con la forma de Pedidos (buscador, filtros y el seguimiento de cada envío con mapa en vivo, repartidor, recorrido con horas, fotos al recoger y al entregar y «Repetir envío»), compartir el recorrido, Direcciones de recogida, Reportes, Perfil, Soporte y la página del destinatario. Sin menú, horarios, impresora, sonido ni «Abierto/Cerrado».
  - Fotos (J10 y J11): en camino se ve «Al recoger»; entregado, «Al recoger» y «Al entregar» juntas, con su hora, y se abren en grande. Si el repartidor no pudo tomarla se ve el motivo (EN-1037); sin foto, por ejemplo con una app anterior, no queda hueco (EN-1035). La página del destinatario (J13) muestra solo la de entrega.
  - Datos de ejemplo de Trinidad, en Bs. El envío cuesta Bs 10 + Bs 1 por km, redondeado; lo paga la empresa (al recoger) o el destinatario (al recibir), y se puede cobrar además el valor del paquete.
  - Se elige en «Casos» → «Empresa de envíos». El código está en `generador/envios.js`.

## Balance por país (F1 a F3)

Pedido por el propietario el 23 de diciembre. El país del local decide cómo se liquida. **El día del corte lo elige Express** (en su panel, por ciudad; lunes si no lo cambió) y también puede cerrar un corte a mano; los ejemplos usan el lunes:

- **Chile (F1, F2 y F3):** el local le paga a Express. Ve la cuenta que el administrador escribe en Liquidaciones, copia los datos, transfiere y sube su comprobante. Sin comprobante o sin número de operación no se envía.
- **Bolivia (F2b y F2c):** Express recibe los pagos por QR y le paga al local. El local sube su QR. El corte se cierra el día que elige Express: lo cobrado por QR, menos la comisión de los pedidos en efectivo. Si queda en contra, se descuenta del corte siguiente. Cuando Express paga, el local ve «Pagado» y el comprobante.

## Menú propio del local (grupo H y «Compartir mi menú» en Perfil, G1)

Pedido y aclarado por el propietario el 23 de diciembre. Es la **misma app mostrando un solo local** en `expressviajes.online/local/<nombre>` (`lib/local_store_page.dart`):

- El menú se ve sin sesión. Para pedir se entra con Google o correo (cuenta de Express de siempre); el carrito no se pierde.
- Carrito, dirección, pago y seguimiento son las pantallas de la app (`lib/express_delivery_v2_page.dart`), con los métodos de pago de ese local. H6 a H9 las resumen: para el detalle manda la maqueta de pasajero.
- El pedido llega al panel del local y el repartidor se asigna automáticamente, como en la app.
- Nunca se muestran otros locales, tampoco en «Mis pedidos».
- **Sesión aparte:** todos los menús `/local/` comparten una sesión propia, distinta de la de expressviajes.online y de la de `/restaurantes/` (`lib/local_store_session.dart`, `web/index.html`). Entrar o salir en uno no afecta a los otros, ni su caché de cuenta, ni los avisos del navegador.
- **No se sale a la web normal:** Google y el correo vuelven al menú (`?local=<nombre>`), recargar se queda en él, y desde Mercado Pago el botón dice «Volver al menú» y lleva a `/local/<nombre>`.
- El enlace no cambia aunque cambie el nombre del local. Si el local no está publicado, dice «Este local no está disponible por ahora».

## Qué no es igual al código


- Los datos, el local y las direcciones son de ejemplo. El mapa está dibujado: en la app es Mapbox.
- El selector de fecha y el de hora son un dibujo simple: en la app son los del sistema.
- «Imprimir boleta» enseña el papel; en la app lo manda a imprimir.
- La vista Teléfono lleva la impresión directa (Bluetooth, red, USB), que es de la app Android `Express_Restaurante`. Esa app usa estas mismas pantallas desde la 2.0.3.
- El registro del comercio (`restaurant_application_page.dart`) no se dibuja: está cerrado por el propietario, también en el servidor. Las cuentas se crean en el panel de administración.

## Detalles del código actual que se copiaron tal cual

- Un pedido por transferencia recién llegado muestra «awaiting merchant», en inglés (C4).
- Un pedido de Mercado Pago sin pagar dice «Esperando pago QR» (C8).
- Un pedido con repartidor asignado está en «Listos» en Inicio y en «En camino» en Pedidos (B1 y C1).
- En el teléfono, los nombres de la barra de avance salen de distinto tamaño (C3).
