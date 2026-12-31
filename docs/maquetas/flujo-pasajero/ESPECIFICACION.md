# Especificación del rediseño del pasajero (de la maqueta al código)

Este documento dice **qué** hay que pasar de la maqueta a la app y **cómo**, pantalla por pantalla. Es para el propietario y para cualquier IA o programador que haga el rediseño.

- Maqueta interactiva: https://claude.ai/artifact/PATx5rGfZU7jFY8GEcZ2Wa. Copia en el repo: `proyecto/Prototipo.dc.html`. Fuente: `generador/proto.py`.
- Capturas de cada pantalla: `capturas/` (nombre = número de pantalla).
- Última revisión: 2026-12-21.

## 0. Reglas para implementar (obligatorias)

1. **La maqueta manda al 100 %.** Textos, orden, colores, tamaños, íconos y comportamiento se copian tal cual. No se agrega, quita ni «mejora» nada que no esté aquí.
2. **No se rediseña a medias.** Una pantalla se da por terminada solo cuando cumple todos sus puntos. Al final se recorre la lista de verificación (sección 6) y se compara cada pantalla con su captura.
3. **Si algo no está en la maqueta ni en este documento, no se inventa: se pregunta al propietario.** Lo que la maqueta no muestra (por ejemplo, casos de error) se mantiene como está hoy en la app.
4. **Lo que es solo de la maqueta no se pasa a la app** (sección 1).
5. **Los datos son de ejemplo.** Nombres de conductores, direcciones, precios, PIN, horas y tiempos salen de la base y de la lógica real que ya existe. Por ejemplo: precios del servicio, mínimo de la zona, cupones reales, PIN real del viaje, ofertas reales y horario de Moto Plus.
6. **No se cambia la lógica de negocio sin orden.** El rediseño es visual y de flujo. Tarifas, asignación, cupones, pagos y verificaciones siguen usando las mismas funciones y RPC de hoy.
7. **Interruptores.** Según `CLAUDE.md`, un cambio de diseño se publica sin interruptor y nunca se crea uno por iniciativa propia. Si el propietario pide publicar el rediseño detrás de un interruptor, se usa el que él diga.
8. **Antes de tocar una pantalla se hace su inventario:** todo lo que hoy tiene en el código. Se le muestra al propietario para que decida qué se queda (regla del 2026-12-21).
9. **Medidas.** La maqueta mide en píxeles CSS de un teléfono de 390 × 844. En Flutter se usan los mismos números como píxeles lógicos.
10. **Mapa.** En la maqueta el mapa es un dibujo; en la app es el mapa real. En «Fija tu destino» el mapa **siempre** se tiene que poder arrastrar: se comprueba en cada cambio.
11. **Mapa en ruta y búsqueda (propietario, 2026-12-25).** Un solo movimiento de cámara por paso, suave; la ruta no se borra mientras el origen y el destino sigan siendo los mismos; la tarjeta entra completa desde abajo, nunca recortada. Nunca se ve fondo vacío alrededor del mapa. En la app: `lib/map_camera_glide.dart` y `lib/map_camera_lag.dart`.

## 1. Qué NO se pasa a la app (solo existe en la maqueta)

- El panel de la izquierda: «Prototipo · modelo E», la lista «Pantallas del flujo» y el recuadro «Pantallas que salen del proceso».
- Todos los botones con **borde punteado gris** que empiezan con «Simular…»:
  - «Simular siguiente paso ›»;
  - «Simular: un conductor acepta ›» y «Simular: llega la hora ›»;
  - «Simular otro nivel de demanda ›»;
  - «Simular: ofreció sombrilla ✓» / «Simular: sin sombrilla»;
  - «Simular: de noche…» / «Simular: de día…»;
  - «Simular: normal ›» / «vacío» / «error» / «falla al bajar» (en Historial);
  - «Simular: normal ›» / «vacía» / «con deudas» / «error» (en Billetera) y «Simular: Trinidad ›» / «Iquique» (en Métodos de pago);
  - «Simular: todos los servicios ›» / «solo Viajes activo» / «Viajes y Restaurante» / «sin Restaurante» (en el inicio);
  - «Simular: datos completos ›» (en los datos del paquete);
  - «Simular: Trinidad ›» / «Iquique», «Simular: cupón válido ›», «Simular: pago recibido ›», «Simular: el QR venció ›», «Simular: el local cancela ›» y «Simular: comprobante rechazado ›» (en los pedidos).

  Son controles para probar la maqueta. En la app, esos cambios los produce la realidad: el conductor avanza el viaje, la hora, la demanda real o la respuesta del conductor.
- Las fotos: cada local, producto y portada usa un ícono de relleno; en la app van las fotos reales.
- El dibujo del mapa, la ruta dibujada y las motos dibujadas. En la app van el mapa, la ruta y los conductores reales.
- El código QR dibujado. En la app va la imagen real que subió el conductor.
- El temporizador fijo «2:53», «Tienes 4:23 para abordar» y «Aceptar · 24 s». En la app son cuentas regresivas reales.

## 2. Estilo general: paleta única (2026-12-21)

Toda la app usa **la misma paleta de la pantalla principal**, de principio a fin: nada de negro en unas pantallas y azul en otras. Los únicos colores fuera de esta paleta son los que tienen que **resaltar** (tabla de abajo). Si aparece un color que no está en estas dos tablas, es un error.

**Paleta principal**

| Uso | Color |
|---|---|
| Azul de marca: botones principales, marcadores y pines del mapa, ruta, íconos activos, enlaces, precios destacados | `#0B57D0` (`expressBlue` de `lib/video_style_home.dart`) |
| Azul oscuro: banner del inicio, etiquetas y avisos sobre el mapa | `#0B3E91` |
| Azul claro: elegido, píldoras, insignias, fondos de cajas azules | `#E6EEFC` |
| Borde azul suave: caja o fila elegida | `#A9C2F0` |
| Texto principal | `#111827` |
| Texto secundario | `#4B5563` |
| Gris de recuadros y botones secundarios | `#F1F3F6` |
| Bordes, divisiones y handles | `#E5E7EB` (bordes de tarjetas y divisiones), `#D1D5DB` (campos, botones con borde y handles) |
| Fondo | `#FFFFFF` |
| Desactivado | Texto `#6B7280` o `#9CA3AF` sobre `#E5E7EB` o `#F1F3F6` |

**Colores que resaltan (se quedan)**

| Uso | Color |
|---|---|
| Rojo: cancelar, SOS, error, «No tenía» | `#D92D20` sobre `#FEF2F2`; borde suave `#E8A0A0` |
| Verde: cupón aplicado, «Tu tarifa», viaje terminado, conductor aceptó, efectivo | `#16A34A` sobre `#ECFDF3` (franja `#DCFCE7`, borde `#B5E1C8`) |
| Niveles de demanda | Los 6 colores de la tabla de 4.4.6 |
| Tiempo por acabar en una oferta | Naranja `#F79009` |
| Estrellas | `#F59E0B` |
| Mapa | Colores propios del mapa real |

**Lo que cambió con la paleta única** (respecto de la versión anterior de la maqueta y de la app):

- Botones negros de «Fija tu destino» y «Punto de partida» → azul de marca.
- Marcadores, pines y la caja de origen/destino de «Planifica tu viaje»: de negro a azul.
- Etiqueta «Inicio de viaje en…» y aviso de 200 m: de negro a azul oscuro.
- Tarjeta del viaje: avatar, «Ya voy», PIN y Waze en azul de marca; los grises `#111827`, `#4B5563`, `#E5E7EB`, `#F7F9FC` y el azul `#01339E` pasan a la paleta.
- QR de pago: azul `#2E6BFF` → azul de marca.
- Íconos de pago: efectivo en verde; QR del conductor y Billetera en azul de marca (antes naranja, verde, turquesa y morado).
- Franja «Moto sin sombrilla»: de amarillo a gris.
- Viaje programado: caja azul `#E6EEFC` con borde `#A9C2F0`; la caja de «aceptado», en el verde de la paleta.
- Rojos (`#B42318`, `#B91C1C`) y verdes (`#047857`, `#027A48`, `#0B6B5F`, `#16A34A`) unificados en uno solo de cada uno.

**Otros estilos**

| Elemento | Valor |
|---|---|
| Letra | Inicio, mapa, escribir dirección y punto de partida: Inter. Ruta, ofertas, viaje, QR, programado y hojas: Roboto. La app hoy usa la letra del sistema (`ExpressType.family` = null; en Android es Roboto). Ver la decisión pendiente D1. |
| Íconos | Material Icons (relleno) y Material Icons Outlined en las acciones del viaje. Los nombres van en cada pantalla. |
| Hojas inferiores | Fondo blanco, esquinas superiores de 28 px (24 px en la tarjeta de viaje, la de programado y la de demanda) y sombra hacia arriba. |
| Botón «volver» flotante | Círculo blanco de 52 px, arriba a la izquierda (14, 20), con flecha `#111827` y sombra `0 4px 12px rgba(17,24,39,.16)`. |
| Botón «Mi ubicación» | Círculo blanco de 48 px, a la derecha, sobre la hoja. |

## 3. Flujo completo (orden de pantallas)

```
1 Inicio ──(¿A dónde vas? / Viajes / Cerca de ti / Tu próximo viaje es gratis)──▶ 2 Fija tu destino
1 Inicio ──(lugar guardado Casa/Trabajo/Mall Zofri)──▶ 4 Tu ruta y pedir
1 Inicio ──(reloj «Ahora»)──▶ hoja «¿Cuándo lo necesitas?» ──(hora ≠ Ahora)──▶ 2 Fija tu destino
2 Fija tu destino ──(campo de dirección o «Buscar destino»)──▶ 3 Escribir la dirección
2 Fija tu destino ──(arrastrar el mapa + «Confirmar destino»)──▶ 4 Tu ruta y pedir
3 Escribir la dirección ──(elegir resultado)──▶ 4 Tu ruta y pedir
4 Tu ruta y pedir ──(«Confirmar…»)──▶ 5 Punto de partida
5 Punto de partida ──(«Confirma el inicio de viaje», cuándo = Ahora)──▶ 6 Buscando conductor ──▶ 7 Ofertas
5 Punto de partida ──(«Confirma el inicio de viaje», cuándo = hora programada)──▶ 12 Viaje programado
7 Ofertas ──(Aceptar)──▶ 8 Conductor en camino ──▶ 9 Tu conductor llegó ──▶ 10 En viaje ──▶ 11 Llegaste
12 Viaje programado ──(un conductor acepta)──▶ tarjeta verde ──(llega la hora)──▶ 8 Conductor en camino
```

Pantallas que **salen** del flujo actual:

- el mapa de fondo del inicio: el inicio es blanco y el mapa aparece al tocar «¿A dónde vas?»;
- escribir primero: la hoja para escribir solo sube si se toca el campo de dirección, «Buscar destino» o la ruta;
- «Confirma tu viaje»: del destino se pasa directo al precio.

**Orden (propietario, 2026-12-21): primero el precio, después el punto de partida.** Al elegir el destino se ve 4 «Tu ruta y pedir»; el punto de partida se confirma al final, justo antes de buscar conductor. El pedido se envía al tocar «Confirma el inicio de viaje», no antes.

## 4. Pantalla por pantalla

En cada pantalla, **«En la app hoy»** dice dónde está el código actual que se cambia. Lo comprobé en `origin/main` el 2026-12-21; puede moverse, así que se busca por el nombre.

### 4.1 Inicio (capturas `01-inicio`, `01a-inicio-un-servicio`)

En la app hoy: `PassengerMapHome` y `_PassengerInitialPanel` (`lib/video_style_home.dart`); barra de servicios en `lib/passenger_service_bar.dart`.

- Fondo blanco, sin mapa. De arriba hacia abajo, con 18 px a los lados:
  1. **«Express»**, 26 px, peso 800; a la derecha, campana de avisos de 44 px con contador rojo (4.19).
  2. **Buscador**: píldora `#F1F3F6` de 58 px de alto y radio 29. Dice «¿A dónde vas?»; si la ciudad tiene Envíos y no Viajes, «¿A dónde enviamos?», porque abre un envío.
     - A la izquierda: lupa y **«¿A dónde vas?»** (18 px, peso 700). Al tocar, abre 2 «Fija tu destino».
     - A la derecha: botón blanco de 44 px de alto y radio 22, con reloj y el texto de cuándo («Ahora» o la hora elegida), 13 px, peso 700. Al tocar, abre la hoja «¿Cuándo lo necesitas?» (4.1.1).
  3. **Lugares guardados**, filas de 56 px con línea inferior `#F0F1F3`:
     - círculo gris de 38 px con ícono (casa / maletín / reloj para el reciente); si falta Casa o Trabajo, la dirección dice «Agregar» (4.20);
     - nombre (15 px, peso 600) y dirección (13 px, `#4B5563`, una línea con «…»);
     - flecha › a la derecha.
     - Ejemplo: Casa · Bolívar 471, Iquique / Trabajo · Av. Arturo Prat 1050 / Mall Zofri. Al tocar, va directo a 4 «Tu ruta y pedir» con ese destino.
  4. **«Servicios»** (18 px, peso 800): cuadrícula de 2 columnas (separación 10); **con 3 servicios, los tres en una fila**, con el dibujo y su base achicados en proporción. Cada una: dibujo 3D de 84 px de alto que sobresale de una base `#F1F3F6` de 62 px (radio 26) y nombre de 15 px centrado abajo. Dibujos navideños y versión para el resto del año (`01-inicio`, `01c-inicio-sin-navidad`; ver 4.24).
     - Viajes: abre 2 «Fija tu destino».
     - Envíos: abre 2 en modo envío (4.17).
     - Restaurante y Súper: cada uno abre su propia portada (4.16). **No se fusionan** (decisión del propietario, 2026-12-21).
     - **Orden (propietario, 2026-12-21): Viajes · Envíos · Restaurante · Súper.** Hoy el orden normal de la app es Viajes, Restaurante, Envíos, Supermercado (`passengerServiceBarOrder`): al implementar, cambia el orden normal. El orden que se guarde en el panel sigue mandando.
     - **Regla general (propietario, 2026-12-22): lo que no está activo no se nombra en ninguna pantalla** (filtros, historial, cupones, calificaciones, textos), sin «No disponible» ni «Muy pronto». **Única excepción (propietario, 2026-12-22): Restaurante y Súper cuando el panel los pone en «Muy pronto»**: salen en «Servicios» después de los activos, con el dibujo al 45 %, la etiqueta azul «Muy pronto» y sin poder abrirse (captura `01k-inicio-muy-pronto`). En «Oculto» no se nombran.
     - Solo se muestran los servicios **activos** de la zona (los que no están en «Muy pronto» ni apagados en el panel), en el orden del panel, como ya hace `passenger_service_bar.dart`. Los recuadros mantienen su tamaño (cuadrícula de 4 columnas) y se alinean a la izquierda.
     - **Con un solo servicio activo (por ejemplo, solo Viajes), la sección «Servicios» entera desaparece**: título y recuadros. El inicio pasa del buscador y los lugares guardados directo a «Cerca de ti» (captura `01a-inicio-un-servicio`).
     - **Ciudad sin Viajes ni Envíos, con Restaurante y Súper (propietario, 2026-12-23):** no hay inicio donde elegir; la app abre la portada de Restaurante, sin flecha, y bajo el título lleva el selector **Restaurante | Súper** (52 px de alto, base `#F1F3F6`, el elegido en blanco con texto azul). Tocar el otro cambia de portada. Capturas `01m-solo-restaurante-super` y `01n-solo-super`.
     - Cuando se vuelve a activar otro servicio en el panel, la sección reaparece sola, con los servicios activos.
  5. **«Cerca de ti»** (18 px, peso 800): mapa **real y en vivo** de 178 px de alto y radio 16, con los conductores en línea alrededor y tu punto azul. Abajo a la izquierda, una píldora blanca: «6 motos cerca · la más cercana a 3 min», calculada con sus posiciones. Al tocar, abre 2. Ver 4.27.
  6. **Banner «Tu próximo viaje es gratis»**: radio 18, 112 px de alto. **El fondo lo elige el administrador en el panel** (propietario, 2026-12-22): «Navidad» (captura `01g-viaje-gratis-navidad`), «Azul» `#0B3E91` con el ícono de regalo (captura `01h-viaje-gratis-azul`) o una imagen propia. Sin nada elegido, se ve el azul. El título va en 16 px, en una sola línea. Detalle en `CAMBIOS_PENDIENTES.md`, punto 8.
     - Subtítulo: «Se aplica solo al pedir tu viaje».
     - Botón blanco: «Pedir viaje».
     - A la derecha, un regalo dentro de un círculo translúcido.
     - Al tocar, abre 2. Solo se muestra si el pasajero tiene el beneficio (misma lógica de hoy).
- **Barra inferior flotante** de 4 pestañas: Inicio / Billetera / Historial / Perfil. **Igual a la barra flotante que ya tiene la app** (`PassengerServiceBar`, `lib/passenger_service_bar.dart`):
  - separada 12 px de los lados y 16 px de abajo (flota sobre el contenido, que pasa por detrás);
  - 72 px de alto, fondo blanco, esquinas de 36 px y sombra `0 6px 18px rgba(0,0,0,.15)`; 6 px de relleno;
  - cada pestaña ocupa lo mismo; ícono de 22 px y texto de 11 px;
  - la activa va en azul de marca, peso 900, sobre una píldora `#E6EEFC` de 60 px de alto y radio 30; las demás en `#4B5563`, peso 700.
  - Solo aparece en Inicio, Billetera, Historial, Perfil y Market. El contenido de esas pantallas deja 104 px libres abajo para que nada quede tapado al final.
  - **Se oculta al deslizar** (propietario, 2026-12-22, según su video): al deslizar para ver más abajo, la barra baja y sale de la pantalla (0,24 s); al deslizar hacia arriba vuelve (captura `13b-barra-oculta`). Al cambiar de pestaña o de pantalla siempre se ve. Si el contenido no se desliza, no se oculta. No se oculta con lector de pantalla. En la app: `PassengerBarAutoHide` (`lib/passenger_service_bar.dart`).
  - Ver la decisión pendiente D2 sobre la convivencia con la barra de servicios.

#### 4.1.0a Inicio con Restaurante o Súper activo: sigue hacia abajo (captura `01p-inicio-4-servicios-abajo`)

**Pedido del propietario (2026-12-24, con video). Visto bueno dado el mismo día; en la app desde #1179.**

- **Con Restaurante o Súper activo, aunque falten los demás** (propietario, 2026-12-28; antes pedía los 4). Sale solo lo del que está activo, también sus banners: con Envíos y Súper, únicamente Súper. Sin ninguno de los dos, o en «Muy pronto», el inicio queda como en 4.1.
- El buscador «¿A dónde vas?» queda fijo arriba al bajar.
- Después del banner de viaje gratis, en este orden de fábrica: banners principales; «¿Qué se te antoja?» (categorías de Restaurante); «Restaurantes destacados»; «Descuentos en restaurantes»; banner publicitario; «Ofertas del súper»; «Pasillos del súper»; «Supermercados cerca de ti».
- Tarjetas de `lib/market_cover.dart`, sin diseño nuevo. Los productos van sin «+»: se tocan y se agregan desde su ficha.
- «Ver todo» abre la portada de ese servicio con el filtro puesto; una categoría la abre con esa categoría.
- Una sección sin datos no se muestra.
- Orden, títulos y qué se ve: panel, «Restaurantes y Súper › Portada y categorías › General» (maqueta del panel, R16), por ciudad y por Prueba/Producción.

#### 4.1.0b Inicio sin cobertura (captura `01q-inicio-sin-cobertura`; pasos «1q» y «1r» de la maqueta)

Es **el mismo inicio** de 4.1, no otra pantalla (propietario, 2026-12-26). Sale fuera de cobertura o en una zona sin ningún servicio activo.

- Igual que siempre: cabecera «Express» con campana, buscador «¿A dónde vas?», Casa, Trabajo y el reciente, «En curso» si hay algo y la barra inferior (Billetera, Historial y Perfil funcionan).
- No se ven: el botón «Ahora», «Servicios», «Cerca de ti» con conductores, viaje gratis o cupón ni publicidad. Nunca «No disponible» ni «Próximamente». No se piden tarifas, anuncios ni conductores.
- En el sitio de «Cerca de ti»: el mismo mapa de 178 px solo con tu punto y, debajo, una tarjeta (borde, radio 16): título «Aún no llegamos a esta zona» (18 px, 800), «Express todavía no tiene servicio donde estás.» (14 px, gris), botón principal «Elegir otra ubicación» y secundario «Actualizar», con indicador mientras busca. Sin servicios activos el título es «Aún no hay servicios aquí».
- Tocar el buscador o un lugar guardado abre una hoja (radio 28) con el mismo título y texto, «Elegir otra ubicación» y «Entendido». Lo mismo con «Ir a este lugar» y con «Usar» en un cupón de viaje. «Agregar» (Casa o Trabajo sin guardar) sigue abriendo Lugares guardados.
- «Actualizar» no borra la pantalla. Al llegar a la cobertura pasa solo al inicio normal (al volver a la app, cuando el panel enciende un servicio o en la revisión de cada 30 segundos).
- En el código: `lib/passenger_outside_coverage.dart`, que usa `PassengerHomeView`.

#### 4.1.0 «En curso» en el inicio (capturas `01i-en-curso-uno`, `01j-en-curso-mezcla`, `01k-en-curso-varios`, `01l-en-curso-todos`)

Pedido del propietario (2026-12-22): al volver al inicio con algo en marcha, verlo ahí, sin ir a Historial. **Aprobado y pasado a la app el 2026-12-22.** Fuente: `generador/en_curso.py`; en la app, `lib/passenger_in_progress.dart`.

Reemplaza a `ActiveRequestsCard` y `ActiveRequestsPage`, que ya no existen: eran una barra «N solicitudes activas», solo para mototaxis.

- **Lugar:** entre «Express» y el buscador. Si no hay nada en curso, la sección no existe y no deja espacio.
- **Ciudad sin Viajes ni Envíos (propietario, 2026-12-23):** la portada de Restaurante o Súper hace de inicio, así que la misma sección va ahí, sobre el buscador, y se desplaza con la portada (captura `01o-solo-restaurante-super-en-curso`). Muestra solo pedidos, de los dos servicios. Si la dirección no tiene locales, sigue a la vista. En una ciudad con Viajes o Envíos no se repite en las portadas: ya está en el inicio.
- **Título** (15 px, peso 800) con punto verde: «1 viaje en curso», «5 viajes y 2 pedidos en curso», «1 viaje, 1 envío y 1 pedido en curso». Restaurante y Súper cuentan como «pedidos». A la derecha, «Ver todos», solo si hay 2 o más.
- **Carrusel:** una tarjeta por servicio, de 302 px, y asoma la siguiente. Con uno solo, ocupa todo el ancho.
  - Ícono del servicio (los mismos de Historial), estado (15 px, peso 900) y debajo «Mototaxi · A Mall Zofri», «Envío · A …» o el nombre del local.
  - A la derecha, los minutos si se conocen. Nunca un número inventado.
  - Abajo, 4 tramos de avance.
- **Lo que necesita a la persona va primero y con borde de color:** «Tu conductor llegó» en verde con «Te espera»; «Tienes N ofertas» en azul con «Elige»; «Falta pagar tu pedido» en azul con «Pagar». Después, por minutos; al final, lo que está buscando.
- **Al tocar** se abre la pantalla de ese servicio, en el estado en que va. Al volver, el inicio sigue mostrando todos.
- **«Ver todos»:** hoja desde abajo con la lista completa, separada en Viajes, Envíos y Pedidos.
- Buscando, Ofertas, En camino, Llegó y En viaje llevan una flecha arriba a la izquierda para ir al inicio sin cancelar.
- Lo completado o cancelado sale solo. Los programados siguen en Historial hasta que se les busca conductor.
- **Datos:** `passenger_active_services_v1` (migración `20261223070000`), solo los de la cuenta y su entorno. Se consulta al mostrar el inicio, cada 10 s con algo activo y cada 60 s sin nada; sin señal queda lo último. Los minutos son en línea recta a 22 km/h y solo con una posición del conductor de menos de 5 minutos.
- **Sin candado:** ya no se bloquea la pantalla durante el viaje; la flecha y el botón «atrás» del teléfono llevan al inicio sin cancelar. Donde «Varios mototaxis» está apagado, pedir otro viaje o envío con uno activo avisa «Ya tienes un servicio en curso. Termínalo antes de pedir otro.», y tampoco se puede cambiar a modo conductor durante el viaje. Restaurante y Súper sí se pueden pedir.

#### 4.1.1 Hoja «¿Cuándo lo necesitas?» (captura `01b-cuando`)

En la app hoy: `_chooseSchedule` (≈ línea 8862).

- Fondo oscuro `rgba(17,24,39,.35)`. Al tocar el fondo, la hoja se cierra.
- Hoja blanca de radio 28 con handle. Tocar el handle o deslizarlo hacia abajo la cierra.
- Título **«¿Cuándo lo necesitas?»** (20 px, peso 800).
- Opciones de 52 px de alto y radio 14, con borde de 2 px: la elegida en azul sobre fondo `#E6EEFC`; las demás con borde `#E5E7EB`. Ejemplo: «Ahora», «Hoy 18:00», «Hoy 18:30», «Hoy 19:00».
- Al elegir «Ahora», se cierra. Al elegir una hora, se cierra y abre 2 «Fija tu destino» con esa hora guardada.
- Las horas reales salen del selector de fecha y hora actual (hasta 90 días y mínimo 15 minutos de anticipación). Ver la decisión pendiente D3.

### 4.2 Fija tu destino en el mapa (capturas `02-fija-destino`, `02b-fija-destino-movido`)

En la app hoy: `LocationPickerPage` (`lib/location_picker.dart`, título «Fija tu destino» / «Fija el punto de encuentro»).

- Mapa a pantalla completa, **arrastrable**.
- Marcador fijo al centro: círculo azul de marca de 30 px con un cuadrado blanco y un palito azul de 22 px.
- Mientras no se mueve el mapa, se ve el punto azul de «mi ubicación» debajo del marcador.
- Botón «volver» flotante: vuelve al Inicio, o a la pantalla del viaje si se vino desde ahí.
- Botón «Mi ubicación» de 48 px a la derecha, encima de la hoja. Al tocarlo, centra el mapa y el campo vuelve a estar vacío.
- Hoja inferior de radio 28 con handle:
  - Título **«Fija tu destino»**; si se está fijando el origen, **«Fija el punto de encuentro»**. 20 px, peso 700.
  - Subtítulo: «Arrastra el mapa para mover el marcador» (14 px, `#4B5563`).
  - Campo de 52 px, borde `#D1D5DB`, radio 8:
    - a la izquierda, un cuadradito azul de marca de 14 px;
    - en el centro, el texto: antes de mover, «¿A dónde vas?» o «¿Dónde te recogemos?» en gris; después de mover, la dirección real del centro del mapa en `#111827`;
    - a la derecha, una lupa.
    - Al tocar el campo, abre 3.
  - Botón azul de marca, 56 px de alto, radio 28, 18 px, peso 600:
    - antes de mover el mapa: **«Buscar destino»** o «Buscar dirección», y abre 3;
    - después de mover: **«Confirmar destino»** o «Confirmar punto de encuentro», y pasa a 4. Si se vino desde 5 para cambiar el origen, vuelve a 5.

### 4.3 Escribir la dirección (hoja que sube) (captura `03-escribir-direccion`)

En la app hoy: el buscador de `location_picker.dart` y `_HomeDestinationSearch`.

- Hoja blanca a pantalla completa que **sube desde abajo** con una animación de 0,35 s.
- Fila superior: flecha «Cerrar» (44 px) y el título **«Planifica tu viaje»** (en envíos, «Planifica tu envío»), 19 px, peso 700.
- Caja de origen y destino con borde azul de marca de 2 px y radio 14:
  - a la izquierda, un círculo, una línea y un cuadrado, todos azul de marca;
  - dos campos: «¿Dónde te recogemos?» y «¿A dónde vas?» (en envíos, «¿A dónde enviamos?»), separados por una línea;
  - el campo activo va con fondo `#E6EEFC` y peso 600.
  - A la derecha de la caja, el botón redondo de 44 px **«Intercambiar origen y destino»**.
- Texto azul (12 px, peso 700): «Cambiando el destino» / «Cambiando el origen». En envíos: «Cambiando dónde entregamos» / «Cambiando dónde retiramos».
- Lista de resultados: ícono de pin, nombre (15 px, peso 600) y dirección (13 px), filtrados por lo que se escribe.
  - Sin resultados: «Sin resultados. Prueba con otra dirección o fíjala en el mapa.»
  - Al final: **«Fijar en el mapa»**, en azul con ícono de mira, que vuelve a 2.
- Al elegir un resultado:
  - si ya hay origen y destino, va a 4;
  - si falta uno, pasa el foco al campo que falta;
  - si se vino desde un viaje en curso, vuelve a ese viaje;
  - si se vino desde 5 y se cambia el origen, vuelve a 5; si se cambia el destino, va a 4, porque cambia el precio.

### 4.4 Tu ruta y pedir (capturas `04-…` a `04m-…`)

En la app hoy: `_RideServiceChooserPanel` (≈ línea 18908) y `_PassengerBottomPanel`. Precio y oferta: alrededor de las líneas 20094 a 20510. Cupón: `_couponBanner` y `_CouponSheet`. Pago: `_choosePayment`. Demanda: `_DemandMeter`, `_DemandBar` y `_DemandLevelInfo`.

**Sobre el mapa:**

- La ruta en azul de 5 px, el origen como círculo blanco con borde azul y el destino como cuadrado azul.
- Botón «volver», que vuelve al Inicio y borra el destino.
- **Caja de ruta** a la derecha del botón «volver», blanca, de radio 16 y 52 px de alto:
  - origen (12 px, gris) y destino (15 px, peso 700), cada uno en una línea con «…»;
  - lupa a la derecha;
  - al tocar, abre 3 con el foco en el origen.
- Sobre la tarjeta, la llegada a la izquierda y la demanda a la derecha, **sin fondo**, directo sobre el mapa, de 32 px de alto (propietario, 2026-12-22). Letra e íconos llevan un contorno claro (`text-shadow` blanco; del color de la superficie en modo oscuro) para leerse sobre las calles:
  1. Ruta: ícono `route` azul de 18 px y **una sola línea**, «9 min · 3.4 km · Llegada 6:07 pm» (13 px, peso 800); datos reales. Nunca en dos líneas: si no entra, se achica. **La hora de llegada solo va aquí**, en ningún otro lugar.
  2. **Medidor de demanda**, sin fondo:
     - a la izquierda, a 19 px, el ícono del vehículo del servicio elegido (`two_wheeler`, `directions_car` o `local_taxi`);
     - en el centro, una barra gris `#4B5563` de 50 × 6 px, borde blanco, con relleno y un botón redondo de 22 px con «$⚡», del color del nivel;
     - a la derecha, el ícono `emoji_people` de 19 px.
     - Al tocar, abre la hoja de demanda (4.4.6).
     - Solo se muestra con `dynamic_pricing_enabled`, igual que hoy.

**Tarjeta** (fondo blanco, radio 28 arriba, padding 7/12/12):

1. **Handle** de 36 × 4 px `#D1D5DB` con el texto **«Desliza hacia abajo para ver menos»** (ícono `expand_more`) o **«Desliza hacia arriba para ver más»** (ícono `expand_less`), 11 px, peso 600, `#4B5563`. Al tocarlo o deslizarlo, la tarjeta se abre o se cierra.
2. **Carrusel de servicios** (captura `04i-varios-servicios`). **Solo aparece si hay 2 o más servicios activos en la zona y la tarjeta está abierta.** Con uno solo, no se muestra.
   - Fila horizontal deslizable, con 8 px entre recuadros.
   - Cada recuadro toma **el ancho de su nombre en una sola línea** (mínimo 64 px; 10 px a cada lado), con al menos 52 px de alto y radio 14. Es bajo a propósito, para no tapar el mapa.
   - Dentro, **la ilustración del vehículo arriba (44 px de ancho, el mismo tamaño que en las filas de precio) y el nombre abajo** (11 px, peso 800, centrado, sin cortar).
   - **Ilustraciones de vehículos** (nuevas, propias de Express): dibujos en vista lateral con volumen, en el azul de la marca. Son 3: moto (Mototaxi), hatchback (Económico) y SUV azul oscuro (Confort). El código SVG está en `generador/vehiculos.py`; en la app se pasan como imágenes SVG (`flutter_svg`) o PNG en `assets/`, sin redibujarlas. El servicio elegido va a color y los demás en gris (escala de grises al 55 % de opacidad).
   - Elegido: fondo `#E6EEFC`, borde azul de 1,5 px y texto azul. Los demás: fondo `#F1F3F6` y texto `#4B5563`.
   - Al cambiar de servicio cambian el ícono y el nombre en las filas, los precios, el mínimo y el ícono del medidor de demanda.
   - Ejemplo de la maqueta: Mototaxi (moto), Económico (hatchback) y Confort (SUV). Un servicio nuevo sin ilustración propia no se inventa: se pide su dibujo antes de activarlo. Los servicios reales salen de los servicios activos de la zona. Ver la decisión pendiente D4.
3. **Filas de precio** (propietario, 2026-12-27; reemplaza las dos filas del 2026-12-26). **«Precio fijo» no sale solo**, aunque sea más barato.
   - Sin motivo para precio fijo se ve «Tú eliges tu precio» y, con `ride_request_modes_enabled`, debajo «Tarifa propuesta por el conductor» (§4.31). Los envíos tienen siempre una sola fila, a precio fijo.
   - **Motivos para precio fijo en un viaje:** un cupón puesto (a mano, de regalo, desde «Cupones y beneficios» o el automático de primer viaje) o validándose, pagar con billetera o tener encendida la billetera mixta, un viaje programado en una zona que los cobra a precio fijo, o Moto Plus. Con un motivo se ve **solo la fila «Precio fijo»**, sin las otras; al quitarlo vuelve la oferta (`lib/ride_price_mode.dart`). Los servicios que solo tienen precio fijo no cambian.
   - La fila elegida va resaltada: borde de 2 px `#A9C2F0` y un anillo exterior de 3 px `#E6EEFC`.
   - Elegir una fila sin precio fijo evita que el cupón automático de primer viaje saque al pasajero de ella. Poner después un cupón a mano vuelve a precio fijo.
   - La fila elegida se mantiene al recotizar y se olvida al empezar otro pedido.
   - Si al confirmar el precio cambió entre oferta, fijo y el del conductor, no se envía: se muestra «El precio del viaje cambió. Revísalo y confirma otra vez.».
4. **Fila «Tú eliges tu precio»** (elegida):
   - Recuadro de la ilustración del vehículo (la misma del carrusel, 44 px de ancho) de 54 × 44 px, radio 12, `#E6EEFC`.
   - Nombre del servicio (15,5 px, peso 800) con «👤 1» al lado (ícono `person` y la cantidad de pasajeros).
   - Debajo: «Tú eliges tu precio» (12,5 px, `#4B5563`).
   - A la derecha: **«− $ 2.500 +»**.
     - Botones redondos de 28 px con fondo `#E6EEFC` e ícono azul.
     - El «−» queda gris y desactivado al llegar al mínimo (con `ride_request_modes_enabled`, al llegar a un paso de la moneda; ver §4.31).
     - El monto va en 18 px, peso 900, azul.
     - Cada toque sube o baja 100 (el paso real de la moneda de la zona).
   - **Fila «Precio fijo»**: el mismo diseño. Debajo del nombre dice «Precio fijo» y a la derecha va el precio fijo (20 px, peso 900, azul), sin «+» ni «−».
     - **El cupón solo va con precio fijo.** Con cupón, se muestran:
       - el precio con descuento;
       - debajo, la píldora verde «−$ 1.000» (`#16A34A` sobre `#ECFDF3`);
       - el precio original tachado (11 px).
5. **Con la tarjeta abierta**, debajo de las filas:
   - **Barra de cupones**, de 37 px de alto y radio 12, con el ícono `local_offer`:
     - **el precio ofertado nunca lleva cupón.** Si el servicio solo tiene precio ofertado, la barra no se muestra (captura `04j-solo-ofertado`);
     - sin cupón (haya oferta o precio fijo): «Disfruta los cupones disponibles», en azul sobre `#E6EEFC`;
     - con cupón: el nombre del cupón («Cupón de primer viaje · −$ 1.000» o «Cupón BIENVENIDA · −$ 1.000») en verde sobre `#ECFDF3` y, al lado, **«Cambiar»** en azul. «Cambiar» abre la hoja, donde **«Quitar»** lo saca y vuelve la oferta; el cupón automático ya no se pone solo otra vez.
     - Al tocar, abre la hoja de cupones (4.4.3).
   - Solo con la oferta: el texto «{Servicio} · mínimo $ 2.000» (11,5 px, peso 700, gris).
   - Una línea divisoria.
   - **Fila de pago y cuándo**:
     - a la izquierda, el ícono `payments` verde `#16A34A`, el método («Efectivo») en 15 px peso 800 y una flecha ›; abre la hoja de pago (4.4.4);
     - a la derecha, el reloj y «Ahora» o «21/12/2026 · 19:30»; abre la hoja de cuándo (4.4.5).
   - **«Usar mi billetera · $ N»** (`_MixedWalletToggle`), solo con efectivo o QR del conductor: caja `#E6EEFC` de radio 14, ícono `account_balance_wallet` azul, título de 14 px peso 800 e interruptor azul (capturas `04-ruta-abierta`, `04k-billetera-prendida` y `04n-billetera-y-cupon`). Con «Billetera Express» elegida, la fila de pago dice debajo cuánto sale del saldo y cuánto queda en efectivo (captura `04o-billetera-elegida`); el cupón se nombra («Cupón de primer viaje · −$ N»).
     - N es lo menor entre el saldo y **lo que falta por pagar después del cupón**.
     - **CAMBIA (propietario, 2026-12-22): la billetera se ve como un cupón y solo vale con precio fijo.** Al prenderla no sale ningún texto debajo; el descuento se ve en la fila «Precio fijo»: «Pagarás **$ 1.300**», y debajo la etiqueta verde «−$ 1.200» y el precio de antes tachado «$ 2.500». El botón dice «Confirmar · pagas $ 1.300». Con cupón y billetera juntos, la etiqueta suma los dos descuentos.
     - Con la oferta, la caja dice «El viaje pasa a precio fijo» y el interruptor está apagado; al prenderla el viaje pasa a precio fijo, y al apagarla vuelve la oferta (si no queda otro motivo). **El precio ofertado nunca lleva billetera ni cupón**: el conductor acepta un monto y no puede haber dudas sobre quién paga qué.
     - En la hoja de pago, «Billetera Express» dice «El viaje pasa a precio fijo» cuando está la oferta. Al volver a otro pago, vuelve la oferta si no queda otro motivo.
     - Si el servicio solo tiene precio ofertado, la caja de billetera no se muestra.
     - Sin saldo o con total $ 0, no se muestra (captura `04m-viaje-gratis`).
   - **Cupón de primer viaje:** se pone solo y la tarjeta pasa a precio fijo (captura `04l-primer-viaje`).
6. **Con la tarjeta cerrada**: solo se ve la fila de precio elegida (oferta o precio fijo) y el botón. No se ven el carrusel, los cupones ni la fila de pago.
7. **Botón principal**: azul, 52 px de alto, radio 26, 16 px, peso 900.
   - Oferta: **«Confirmar · ofreces $ 2.500»**.
   - Precio fijo: **«Confirmar · precio fijo $ 2.500»**.
   - Precio fijo con cupón: **«Confirmar · pagas $ 1.500»**.
   - Al tocarlo pasa a 5 «Punto de partida». Todavía no se envía el pedido.
   - Con «Ahora», va a 6. Con una hora programada, va a 12.
8. Al poner un cupón desde la hoja, la tarjeta pasa a precio fijo; al quitarlo vuelve la oferta.

#### 4.4.3 Hoja «Tus cupones» (capturas `04d-cupones`, `04e-cupon-aplicado`)

- Fondo oscuro; al tocarlo, se cierra. Hoja con handle.
- Título «Tus cupones» (20 px, peso 900).
- Campo «Escribe un código», con la ayuda «Con un cupón, el viaje va a precio fijo.», y botón azul «Agregar».
- Sección «Tus cupones», o «Puesto en este viaje» si ya hay uno puesto.
- Cada cupón va en una caja con borde: ícono `local_offer` azul, título (por ejemplo «BIENVENIDA · −$ 1.000») y subtítulo (por ejemplo «Vence el 31 de diciembre»).
  - El botón con borde azul dice «Poner» o «Quitar».
  - Un cupón que exige efectivo muestra «Efectivo» y al ponerlo cambia el pago a efectivo.
- Nota al pie: «Solo se usa un cupón por viaje. Los de regalo se cargan en una sola cuenta.»
- Los cupones y sus reglas son los reales de `_CouponSheet` y `coupon_payment_policy.dart`.

#### 4.4.4 Hoja «Métodos de pago» (captura `04f-metodos-pago`)

- Título «Métodos de pago» (20 px, peso 900) y subtítulo «Elige cómo prefieres pagar tu viaje.»
- Opciones de 60 px de alto y radio 16, con ícono de color, nombre (15 px, peso 800) y una línea de detalle:
  - Efectivo (`payments`, `#16A34A`): «Pagas al conductor al llegar»;
  - QR del conductor (`qr_code_2`, `#0B57D0`): «Escaneas el QR del conductor»;
  - Billetera Express (`account_balance_wallet`, `#0B57D0`): «Saldo $ …».
- La elegida lleva borde azul de 2 px y `check_circle` azul.
- Al elegir, se cierra. Los métodos disponibles son los reales de `_choosePayment`.

#### 4.4.5 Hoja de cuándo (captura `04g-cuando`)

- Opciones de 56 px: «Ahora» (ícono `flash_on`) y «Programar viaje» (ícono `event`).
- Al tocar «Programar viaje»:
  - aparece la nota «Programa el viaje con al menos 15 minutos de anticipación.»;
  - debajo, una cuadrícula de 2 columnas con horarios (46 px, radio 12, borde `#D1D5DB`).
- Al elegir un horario, se cierra y el botón muestra la fecha «dd/mm/aaaa · HH:MM». Ver la decisión pendiente D3.

#### 4.4.6 Hoja de demanda (captura `04h-demanda`)

En la app hoy: `_showDemandExplanation` y `_DemandLevelInfo`. Los textos son exactamente los de la app.

- Fondo oscuro; al tocarlo, se cierra.
- Insignia redonda de 30 px con «$⚡» del color del nivel, y el título (20 px, peso 900).
- Detalle (14 px).
- Escala con degradado `#16A34A → #84A60E → #D99A00 → #EA6A0A → #DC2626` y un círculo con borde del color del nivel.
- Etiquetas: «Más conductores» / «Más pedidos».
- Nota: «Se actualiza solo. Si prefieres no pagar más, puedes esperar un momento o programar el viaje para más tarde.»
- Botón **«Entendido»** del color del nivel (50 px, radio 14).

| Nivel | Posición | Color | Título | Detalle |
|---|---|---|---|---|
| low | 0,06 | `#16A34A` | Hay conductores de sobra | Hay más conductores que pedidos en tu zona, por eso el precio baja un poco. |
| normal | 0,14 | `#16A34A` | Precio normal | Hay conductores suficientes para los pedidos de tu zona, por eso el precio es el habitual. |
| elevated | 0,34 | `#84A60E` | Algo más de pedidos | Hay un poco más de pedidos que conductores en tu zona. El precio sube ligeramente y es temporal. |
| medium | 0,56 | `#D99A00` | Precio un poco mayor | Ahora hay más pedidos que conductores disponibles en tu zona. Subimos el precio para que más conductores vengan hacia ti. Es temporal. |
| high | 0,78 | `#EA6A0A` | Alta demanda | Hay muchos más pedidos que conductores en tu zona. El precio aumentó para atraer conductores. Este aumento es temporal. |
| critical | 0,95 | `#DC2626` | Demanda muy alta | Casi no hay conductores libres para tantos pedidos. El precio está en su punto más alto para traer conductores a tu zona. Es temporal. |

### 4.5 Punto de partida: puntos fijos de recogida, hasta 200 m (capturas `05` a `05c`)

En la app hoy: `PickupConfirmationPage` (`lib/location_picker.dart`).

**Regla (propietario, 2026-12-21): el punto de partida nunca puede quedar dentro de un edificio.** Solo se puede elegir uno de los puntos fijos sobre la calle.

- Cada cuadra tiene **8 puntos**: sus 4 esquinas y la mitad de cada uno de sus 4 lados. Dos cuadras vecinas comparten los puntos de la calle que las separa.
- Se muestran como círculos blancos con borde azul, solo los que están a 200 m o menos de tu ubicación (círculo punteado).
- El marcador queda fijo en el centro y **se arrastra el mapa**. Al soltar, el mapa salta solo al punto más cercano. También se puede tocar un punto. No hay forma de confirmar un lugar que no sea un punto.
- Al entrar ya viene elegido el punto más cercano a tu ubicación.
- Si sueltas fuera de los 200 m, salta al punto permitido más cercano y aparece arriba el aviso azul oscuro `#0B3E91`: «Puedes mover el punto hasta 200 m de tu ubicación.»
- Una línea azul punteada une tu ubicación con el punto.
- Marcador azul de marca con una etiqueta azul oscuro `#0B3E91`: **«Inicio de viaje · Esquina»** o **«Inicio de viaje · Mitad de cuadra»**. Se oculta mientras arrastras.
- Botón «volver», que vuelve a 4, y botón «Mi ubicación», que elige otra vez el punto más cercano a ti.
- Hoja inferior:
  - Título centrado **«Confirma el punto de partida»** (17 px, peso 700) con una lupa a la derecha, que abre 3 para cambiar el origen. Debajo, «El conductor te espera en la calle» (13 px, gris).
  - Caja con borde `#E5E7EB` y radio 10:
    - arriba, el lugar (15 px): «{calle} con {calle}» en una esquina o «{calle}, entre {calle} y {calle}» a mitad de cuadra;
    - abajo, «Esquina · a N m de ti» o «Mitad de cuadra · a N m de ti» (12 px).
  - Botón azul de marca de 56 px: **«Confirma el inicio de viaje»**. Envía el pedido: lleva a 6, o a 12 si el viaje es programado.

**Para pasarlo a la app:**

- **Ya está en la app** (2026-12-22): `lib/street_corners.dart` (`StreetCorners.around`) lee las calles del mapa vectorial de Mapbox (`mapbox-streets-v8`, zoom 16) y calcula en el momento los cruces y la mitad de cada cuadra. `PickupConfirmationPage` salta al más cercano al entrar y al soltar.
- **Las calles salen de Mapbox**, el único proveedor de mapas de la app. No usar OpenStreetMap, Overpass, Nominatim ni OSRM: están apagados por orden del propietario.
- Los puntos son los cruces y la mitad de cada tramo entre cruces.
- Quedan fuera los pasajes peatonales y las autopistas. En cuadras muy cortas, de menos de unos 60 m, no hace falta el punto del medio.
- Si no hay calles cerca, la persona pone el punto a mano (propietario, 2026-12-22).
- Los puntos se calculan en el teléfono y no se guardan en nuestra base de datos: los términos de Mapbox no lo autorizan con claridad. Por eso **el servidor todavía no comprueba** que el origen sea uno de esos puntos.

### 4.6 Buscando conductor (captura `06-buscando`)

En la app hoy: `_PassengerSearchStatusCard` (≈ línea 22633) y `_MapSearchRadar`. Se queda **como está hoy en la app**; la maqueta solo lo copia.

- En el mapa, dos círculos azules translúcidos (de 260 y 150 px) alrededor del marcador azul cuadrado con una persona.
- Botón «volver», que cancela la búsqueda y vuelve a 4.
- Hoja con fondo `#F1F3F6`:
  1. Caja blanca:
     - círculo `#E6EEFC` con un ícono de radar;
     - **«Ofreciendo tu tarifa»** (18 px, peso 700); a precio fijo, «Buscando conductor cerca de ti» y debajo **«Precio fijo · $ …»**, para que no parezca una oferta (propietario, 2026-12-28);
     - «10 conductores están cerca» y el tiempo restante a la derecha;
     - barra de progreso azul de 4 px;
     - «10 vehículos disponibles cerca» (13 px, azul).
  2. Interruptor **«Aceptar automáticamente al más cercano»** con el texto «Se elegirá la oferta con menor tiempo de llegada.»
  3. Botón **«✕ Cancelar búsqueda»**: 48 px, borde `#E8A0A0`, texto `#D92D20`.

### 4.7 Ofertas de conductores (captura `07-ofertas`)

En la app hoy: `_OffersHeaderV2` y `_PassengerDriverOfferCardV2` (≈ líneas 23690 y 23766). Se queda **como está hoy**, con un solo cambio nuevo: el punto 4.

- Encabezado blanco de radio 22:
  - **«Tienes 2 ofertas»** («Tienes 1 oferta» si es una), 20 px, peso 900;
  - «🛡 Elige a tu conductor · todos verificados» (ícono `verified_user` azul);
  - a la derecha, la píldora **«Cancelar»** roja (`#D92D20` sobre `#FEF2F2`).
- Cada oferta va en una tarjeta blanca de radio 24:
  1. Arriba, una barra de tiempo de 4 px: azul, o naranja `#F79009` cuando quedan 8 segundos o menos.
  2. Foto de 62 px, nombre (16 px, peso 900), «★ 4.9 · 312 viajes» y vehículo · patente.
  3. Precio a la derecha (26 px, peso 900, azul). Si es igual a lo ofrecido, debajo va la píldora verde «Tu tarifa».
  4. **Franja de sombrilla**: «Moto con sombrilla» (ícono `beach_access`, azul sobre `#E6EEFC`) o «Moto sin sombrilla» (ícono `two_wheeler`, gris, sobre `#F1F3F6`).
     - **Nuevo (2026-12-21): solo se muestra dentro del horario de Moto Plus**: de 6:00 a 18:00, con la hora de la zona.
     - Fuera de ese horario **no se muestra ninguna de las dos**.
     - La regla ya está en la base: `moto_comfort_hours_ok_for_v1(zona)` / `moto_comfort_window_open_for_v1(zona)` (migración `20261203140000`).
     - Hoy la app la muestra siempre que la oferta trae `moto_umbrella` (`showMotoTag`, ≈ línea 23807); hay que agregarle la condición de horario.
     - Las cuentas de Prueba siempre tienen la ventana abierta, igual que en la base.
     - Fuera de horario tampoco aplica lo de sombrilla en el resto del viaje: ni la línea «Moto Plus · con sombrilla» ni la pregunta de la sombrilla al final (porque fuera de horario no hay viajes Moto Plus).
  5. Dos píldoras grises: «🕒 Llega en 3 min» y «➤ a 0.8 km».
  6. Botones: **«Rechazar»** (borde `#D1D5DB`, flex 2) y **«Aceptar · 24 s»** (azul, flex 3, 16 px, peso 900).
- Al rechazar todas, se vuelve a 6.

### 4.8–4.10 Tarjeta del viaje: en camino, llegó y en viaje (capturas `08…`, `09…`, `10…`)

En la app hoy: `_PassengerActiveTripCard` (≈ línea 25383), `ExpressTripCard` (`lib/widgets/express_trip_card.dart`), `_PassengerPickupWaitNotice`, `_TripQuickAction`, `_TripWazeTile`, `_PassengerTripQrFloat` y `TripPaymentQrButton` (`lib/trip_payment_qr.dart`).

**Cambio principal: la tarjeta flota sobre el mapa, sin panel blanco detrás.**

- El contenedor es transparente, con 12 px a los lados y 14 px abajo.
- La tarjeta es blanca, con borde `#E5E7EB`, radio 24, padding 14 y sombra `0 8px 24px rgba(0,0,0,.18)`.

Partes de la tarjeta:

- **Botón flotante «QR de pago»**, encima de la tarjeta, a la derecha:
  - círculo blanco de 60 px con sombra y el ícono `qr_code_2` de 36 px;
  - debajo, una píldora blanca «QR de pago» (11,5 px, peso 800).
  - Se ve en los 3 estados, **solo si el conductor subió su QR** (como hoy).
- **Handle** de 38 × 4 px `#E5E7EB` con el texto **«Desliza hacia arriba para ver más»** (`keyboard_arrow_up`) o **«Desliza hacia abajo para ocultar»** (`keyboard_arrow_down`). Al tocarlo o deslizarlo, la tarjeta se abre o se cierra. Empieza cerrada.
- **Fila del conductor**:
  - avatar de 50 px `#E6EEFC` con el ícono `person` azul de marca (o la foto real) y una insignia de ampliar abajo a la derecha;
  - título (16 px, peso 900):
    - en camino: **«Conductor en camino · 3 min»**;
    - llegó: **«Tu conductor llegó»**;
    - en viaje: **«Viaje en curso»**;
  - debajo, la línea del vehículo: «Roja Honda CB 125 · ABCD12» (12,5 px, peso 600, gris);
  - a la derecha:
    - en camino y llegó: el **PIN**, con «PIN» (9 px) sobre los 4 dígitos (18 px, peso 900, espaciado 2), en azul sobre `#E6EEFC`;
    - en viaje: el **precio** en una píldora azul.
- **4 acciones** en una cuadrícula, cada una de 46 px de alto y radio 14, con ícono Outlined de 19 px y texto de 10,5 px:
  - Chat (`chat_bubble_outline`), Llamar (`phone`) y Compartir (`share`), sobre `#F1F3F6`;
  - **SOS** (`warning_amber`) en rojo `#D92D20` sobre `#FEF2F2`.
- **Solo en «llegó»**: el aviso azul claro (radio 16):
  - ícono `timer`;
  - **«Tienes 4:23 para abordar»** (con cuenta regresiva real) y «Confirma para avisarle que estás bajando.»;
  - botón **«Ya voy»** azul de marca de 56 px, radio 12, 17 px, peso 700.
  - Al tocarlo, el botón pasa a «Avisado» en gris y el texto cambia a «El conductor ya sabe que vas.».
- **Con la tarjeta abierta**:
  - Texto de apoyo (12 px, gris): en llegó, «Dirígete al punto de encuentro»; en viaje, «Vas camino a tu destino». En camino no lleva.
  - En camino y llegó: la caja **«Tarifa del viaje»** con el ícono `payments` y el precio en azul.
  - Caja del conductor (`#F1F3F6`, radio 18):
    - nombre (16 px, peso 900) y «★ 4.9 · 312 viajes»;
    - solo si es Moto Plus: «⛱ Moto Plus · con sombrilla» en azul;
    - a la derecha, el botón **Waze** (`navigation`, azul de marca sobre `#E6EEFC`).
  - En camino y llegó: el botón **«Cancelar viaje»** con borde rojo `#D92D20`, 48 px, en forma de píldora. En viaje no se muestra.
    - Al tocarlo se confirma (propietario, 2026-12-31). El pasajero espera 5 minutos desde que el conductor acepta (si ya llegó, desde la llegada). Antes: «Cancelar con cobro», con «El conductor ya aceptó el viaje. Se registrará una deuda de {monto}. Si esperas {m:ss} más, puedes cancelar gratis. ¿Quieres continuar?», «Seguir esperando» y «Cancelar y aceptar el cobro». Después cancela gratis, sin aviso de cobro; el monto y el tiempo los calcula el servidor (`cancellation_fee_quote_v1`).
- **En el mapa**:
  - la moto del conductor;
  - la ruta;
  - durante el viaje **no** aparece la barra para cambiar de ubicación.
- Se mantienen los casos especiales de hoy: lluvia, desglose de cupón y billetera, emergencia y el modo QR que reemplaza la tarjeta (`_PassengerQrPaymentCard`). Ver la decisión pendiente D5.

#### Pantalla «QR de pago» (capturas `10c-qr-pago`, `10d-qr-ampliado`)

En la app hoy: `TripPaymentQrScreen` (`lib/trip_payment_qr.dart`).

- Pantalla blanca completa:
  - arriba, una ✕ de 48 px y el título **«QR de pago»** (20 px, peso 900);
  - «Pagar a» (13 px), el nombre (18 px, peso 900) y la línea del vehículo;
  - el QR en una caja blanca de 220 px, con borde `#D1D5DB` de 1,5 px y radio 18;
  - la píldora «Tarifa del viaje · $ 2.500» (azul de marca sobre `#E6EEFC`);
  - el texto: «Puedes pagar antes de subir o al llegar. Escanea este código con la app de tu banco.»
- Botones de 50 px, radio 16:
  - **«Ampliar QR»** (`zoom_out_map`, con borde) y **«Descargar»** (`download`, azul de marca).
  - Con el QR ampliado, el QR ocupa todo el ancho, el nombre va debajo y el botón dice «Reducir».
- «Descargar» **guarda la imagen en la galería** (ya hecho en #1023).

### 4.11 Llegaste: total y calificar (captura `11-llegaste`)

En la app hoy: `_ratePending` y `_ExpressRatingDialog`; la pregunta de sombrilla es `passenger_pending_umbrella_trip_v1` / `passenger_report_umbrella_v1`.

- Pantalla blanca:
  - check verde en un círculo `#ECFDF3`;
  - **«Llegaste a {destino}»** (24 px, peso 800) y «Gracias por viajar con Express».
- Resumen con borde:
  - «Tarifa [precio]»;
  - si se aplicó, la línea de descuento en verde (por ejemplo «Viaje gratis − [precio]»);
  - una línea divisoria;
  - **«Total del viaje»** (16 px, peso 800).
- **«¿Cómo estuvo tu viaje?»** con 5 estrellas de 34 px (`#F59E0B`).
- **Solo si el viaje fue Moto Plus**, una caja con la pregunta **«¿El conductor tenía sombrilla?»**:
  - texto: «El conductor se ofreció con sombrilla. Tu respuesta ayuda a que el servicio sea confiable.»;
  - botones **«No tenía»** (rojo al elegirlo) y **«Sí, tenía»** (azul al elegirlo).
- No hay propina.
- Botón **«Listo»**, gris y desactivado hasta calificar y, si aplica, responder lo de la sombrilla. Encima va la ayuda:
  - «Califica el viaje para continuar.»;
  - «Responde si el conductor tenía sombrilla para continuar.»;
  - con las dos cosas pendientes: «Califica el viaje y responde lo de la sombrilla para continuar.».
- Al tocar «Listo», se vuelve al Inicio.

### 4.12 Viaje programado (capturas `12-programado`, `12b-programado-aceptado`)

En la app hoy: `_ScheduledRideCard` y `_ReservedScheduledRideCard` (≈ líneas 22206 y 22010) y `_driverScheduleBanner`.

- Mapa con la ruta y una hoja blanca de radio 24 con handle.
- **Antes de que un conductor acepte**, caja azul `#E6EEFC` con borde `#A9C2F0` y radio 22:
  - círculo azul con `event_available` y el título **«Viaje programado»** (19 px, peso 900);
  - la fecha «21/12/2026 · 19:30» (18 px, peso 900, azul);
  - «origen → destino»;
  - «Los conductores recibirán tu viaje 10 minutos antes de la hora programada.»
- **Cuando un conductor acepta**, caja verde `#ECFDF3` con borde `#B5E1C8`:
  - círculo verde `#16A34A` con `verified` y **«{Nombre} aceptó tu viaje programado»**;
  - «vehículo · ★ 4.9»;
  - franja verde con reloj: **«Tu viaje comenzará a las 19:30»** y «Tu conductor saldrá hacia ti unos minutos antes.»;
  - «origen → destino».
- Botón **«✕ Cancelar viaje programado»**: 48 px, borde `#D1D5DB`, texto azul.
- A la hora programada, el viaje pasa a 8 «Conductor en camino».

### 4.13 Perfil (captura `13-perfil`): contenido igual que la app, con la paleta única

En la app hoy: `ExpressProfileHubPage` (`lib/express_account_pages.dart`, ≈ línea 2945). Se mantiene **el contenido y el orden de hoy** (inventario abajo), salvo «Mis pedidos de comida y súper», que se quitó; además cambian los colores, que pasan a la paleta única (2026-12-21): texto `#111827`, gris `#4B5563`, bordes `#E5E7EB`, fondo blanco, «Cerrar sesión» en rojo `#D92D20` y el chip de WhatsApp verificado en verde `#16A34A` sobre `#ECFDF3` (sin verificar: se mantiene el ámbar de hoy, porque es un aviso). Qué opciones se quitan o mueven sigue pendiente (D8).

Inventario (pasajero), de arriba hacia abajo:

1. Título «Perfil» centrado (25 px, peso 900) y botón «Ayuda» (`help_outline`) a la derecha.
2. Foto de perfil redonda de 86 px (la del conductor aprobada o `avatar_url`). Hoy solo el conductor puede tocarla para cambiar la foto (pasa por revisión); **en la maqueta también el pasajero** (4.21, punto 10).
3. Solo conductor: tarjeta de cambios de perfil en revisión o rechazados (foto, nombre, teléfono).
4. Nombre (21 px, peso 900; «Usuario Express» si no tiene) y correo (gris).
5. Chip «WhatsApp verificado» (verde `#1B8A4B`) o «WhatsApp sin verificar · toca para verificar» (ámbar `#B26A00`).
6. Tres datos: **Viajes** (completados), **Calificación** (su nota; hoy el pasajero ve «—»; al tocarla abre Calificaciones) y **Miembro desde** (año).
7. **Cuenta**: Editar perfil · Métodos de pago · Mi billetera · Lugares guardados · **Historial** (abre el historial único, 4.14). **Se quitó «Mis pedidos de comida y súper»** y «Historial de viajes» pasa a llamarse «Historial» (propietario, 2026-12-21); no quitarlo de la app hasta que el historial único incluya los pedidos. Solo conductor: Mis servicios autorizados · Plan/Suscripción · Mi nivel · Campeonato Express (si hay campeonato); sin Lugares guardados ni pedidos.
8. **Soporte y seguridad**: Avisos · Calificaciones · Ayuda y soporte · Contactos de confianza · Privacidad y datos (4.19; hoy: Ayuda · Contactos · Privacidad). Solo conductor: Mi QR de pago (Bolivia) · Vehículo y documentos.
9. Caja final: «Conducir con Express» (el texto cambia según el estado de conductor: Cambiar de modo, Continuar registro de conductor, Solicitud de conductor en revisión, Revisar registro de conductor o Corregir documentos; en la web solo para cuentas de Prueba) y «Cerrar sesión» en rojo.
10. «Versión 1.6.16 (205)» (con « · Preview» en cuentas de Prueba).

Cada opción: tarjeta blanca de radio 20 con borde `#E5E7EB`, filas de 56 px, ícono `#4B5563` de 24 px, texto de 16 px peso 700, flecha › y una división desde los 55 px.

### 4.14 Historial único (capturas `14` a `14k`)

**Un solo historial** para viajes, envíos, restaurante y súper (decisión del propietario, 2026-12-21). Reemplaza la pantalla «Actividad» de la app (`ExpressHistoryPage`, `lib/express_account_pages.dart`, ≈ línea 221) para el **pasajero**. El historial del conductor no cambia. Usa la paleta única.

**Barra de arriba:** título «Historial», botón de rayitas (`tune`, «Elegir servicio») y «Actualizar». Ya **no** hay botones Hoy / Semana / Mes ni Todos / Completados / Cancelados / Programados, ni botones de servicio a la vista.

**Elegir servicio:** el botón de rayitas abre una hoja desde abajo, «¿Qué quieres ver?»: Todos los servicios (al entrar) · Viajes · Envíos · Restaurante · Súper. Solo se listan los servicios activos de la zona **y la lista tampoco muestra registros pasados de un servicio apagado** (vuelven al activarlo); lo que está en curso se ve siempre. Con un solo servicio activo no hay botón de rayitas. Al elegir, la hoja se cierra, el botón queda en azul y arriba de la lista aparece el nombre con una ✕ para volver a «Todos los servicios». Tocar fuera cierra la hoja.

**Lista:**

1. «En curso y programados», siempre primero. El programado muestra **para cuándo es**, no cuándo se pidió.
2. Luego por fecha: «Hoy», «Este mes» y el nombre de cada mes anterior.
3. Fila: ilustración o ícono del servicio; nombre del servicio (Mototaxi, Económico, Confort, Envío) o del local; «A [destino]» o «N productos»; fecha y hora; precio. El estado solo se escribe si está en curso, programado o cancelado. Un cancelado no muestra precio.

**Carga de 10 en 10 (obligatoria):**

- Al entrar se piden solo los 10 más recientes, ya mezclados y ordenados por el servidor. Lo que está en curso o programado se pide aparte.
- Poco antes del final se piden los 10 siguientes, con filas grises y «Cargando más…». Nunca dos pedidos a la vez.
- Al elegir un servicio se piden los 10 últimos **de ese servicio**; no se filtra en el teléfono.
- Al terminar: «Ya viste todo tu historial» y no se pregunta más.
- Si falla al bajar: se conserva lo ya cargado y sale «No pudimos cargar más.» con «Reintentar».
- En la app hace falta una función nueva en el servidor (migración nueva) que una los servicios, devuelva solo los datos de la fila, solo los del propio usuario y de su entorno, y continúe desde la fecha y el id del último registro recibido (no por número de página, para no repetir ni saltar filas). Hoy la app pide hasta 250 viajes y 250 solicitudes por periodo, y hasta 80 pedidos.

**Vacío:** «Todavía no hay nada aquí» / «Lo que pidas aparecerá aquí.». **Error al entrar:** «No pudimos cargar esta sección.» y «Reintentar».

**Detalle de un viaje o envío** (al tocar la fila; sin barra inferior): igual en contenido a `ExpressTripDetailPage` (≈ línea 850).

1. Flecha de volver y código (8 primeros caracteres).
2. Recuadro de estado: ícono, estado, fecha y precio. El programado lleva un reloj.
3. «Mapa del viaje» («Mapa del envío»), 230 px. En la app se mueve y se acerca.
4. «Ruta»: Origen y Destino.
5. «Detalles del viaje» («Detalles del envío»): código, distancia, duración estimada, tarifa («Tarifa del viaje» si hubo cupón), método de pago, conductor y, si se canceló, el motivo en rojo.
6. Completado: Recibo · Soporte · Repetir viaje («Repetir envío» en un envío) · Ruta de regreso. En los demás casos, solo «Soporte».

**Detalle de un pedido** (restaurante o súper): se abre la pantalla que ya tiene la app (`_DeliveryOrderTrackingPage`, `lib/express_delivery_v2_page.dart`). «Código de entrega» y «Calificar pedido», que hoy están en «Mis pedidos», no se pueden perder.

En la maqueta no abren nada: las filas de restaurante y súper, «Recibo» y «Soporte».

### 4.15 Billetera (capturas `15` a `15h`): contenido de la app de hoy, con la paleta única

En la app: `ExpressWalletPage` (`lib/express_account_pages.dart`, ≈ línea 1458) y `ExpressPaymentMethodsPage` (≈ línea 2363). Se copió **el contenido de hoy del pasajero**; solo cambian los colores (paleta única) y el formato del precio («$ 4.500» en vez de «CLP 4.500»). Qué cambia lo decide el propietario (D10).

**«Pagos y billetera»**, de arriba hacia abajo:

1. Tarjeta azul «Billetera Express» con el saldo (36 px) y «Saldo disponible», o «Saldo por regularizar» si es negativo. El pasajero **no** tiene botón «Recargar» (solo el conductor).
2. Solo si hay un pago sin terminar: botón «Revisar recarga digital pendiente» o «Revisar pago de deuda pendiente».
3. Solo si debe una cancelación: «Deuda por cancelación pendiente», total y botón «Pagar deuda con Mercado Pago» (Bolivia: VeriPagos).
4. Solo si hay un ajuste del panel: «Ajuste pendiente», monto, hasta 3 motivos y «Pagar ajuste pendiente».
5. «Métodos de pago»: texto y botón «Ver métodos».
6. «Movimientos»: ícono + verde o − rojo, nombre (Ingreso por viaje, Comisión Express, Pago de servicio, Devolución, Recarga, Ajuste de billetera, Cupón Express acreditado, Bono de reto), referencia (o la fecha si no hay referencia) y monto. Vacío: «Sin movimientos todavía».
7. Error: «No pudimos cargar esta sección.» y «Reintentar».

Solo conductor (no está en la maqueta): Recargar, Ingresos y Comisiones, retiros, plan o suscripción, recarga pendiente y aviso de moneda distinta.

**«Métodos de pago»** (`generador/pagos.py`; en la app, `ExpressPaymentMethodsPage`). Se abre desde el Perfil y desde «Ver métodos» en Billetera, y «Volver» regresa a donde se abrió:

1. «Método preferido para viajes» y su explicación.
2. Una tarjeta por método activo **en la zona** (`my_ride_payment_methods`), con ícono, nombre, texto y círculo de selección (`15c-metodos-trinidad`). **CAMBIA (D18)**: se quita la etiqueta «Preferido / Seleccionar» y Billetera Express muestra «Saldo $ 4.500», como la hoja del viaje. En Producción al 2026-12-21: Trinidad tiene Efectivo, QR del conductor y Billetera Express; Iquique solo Efectivo (`15d-metodos-iquique`).
3. Tocar otro guarda enseguida (`set_my_preferred_ride_payment_method`): «Método preferido actualizado.» (`15e-metodo-cambiado`). Si falla: «No se pudo cambiar el método de pago.» y sigue el anterior (`15h-metodo-no-guardado`).
4. Sin métodos en la zona: «Sin métodos disponibles» (`15f-sin-metodos`). Error al cargar: «No pudimos cargar los métodos de pago.» **CAMBIA (D18)**: con botón «Reintentar» (`15g-metodos-error`); hoy no lo tiene.
5. **Relación con el viaje**: el preferido sale elegido en «Tu ruta y pedir». Cambiarlo en la hoja de un viaje vale solo para ese viaje y no cambia el preferido. Si el preferido no existe en la zona, se usa el primero disponible. La hoja del viaje solo muestra los métodos de la zona.
6. Solo conductor (no está en la maqueta): «Métodos de cobro», donde puede aceptar varios.

Detalles de hoy que conviene decidir en D10: la tarjeta «Métodos de pago» dice «Efectivo» o «Métodos disponibles configurados por Express», y depende de una columna global (`app_settings.allow_wallet`); las recargas muestran un código interno; los movimientos con referencia no muestran la fecha; los movimientos no cargan por partes.

En la maqueta no abren nada los botones de pago y de revisión.

### 4.16 Restaurante y Súper: dos portadas separadas (capturas `16-restaurante`, `16a-super`)

En la app: `_DeliveryCategoryPageV2` y `_MerchantListSection` (`lib/express_delivery_v2_page.dart`) y `MarketServiceHomeHeader` (`lib/market_service_home.dart`). La misma pantalla sirve para los dos servicios; cambia la categoría (`restaurants` o `markets`). Se copió el contenido actual con la paleta única.

De arriba hacia abajo:

1. Flecha «Volver» al Inicio y título «Restaurante» o «Súper» (19 px, peso 900). **CAMBIA (propietario, 2026-12-22): debajo del título se ve la dirección de entrega** (12,5 px, peso 600, `#4B5563`, una línea, con flecha hacia abajo):
   - si el cliente no eligió nada, su ubicación actual: ícono `my_location` azul y la calle con número, sin la palabra «Calle» (captura `16-restaurante`);
   - si eligió una, su nombre y la calle: ícono `location_on` y «Casa · Bolívar 471» (captura `16e-restaurante-casa`).
   - Tocar el título o la dirección abre **«¿Dónde quieres recibir?»** (captura `16d-direccion`): hoja blanca con «Ubicación actual», las direcciones guardadas (ícono de casa, trabajo o punto, nombre y dirección), «Agregar nueva dirección» y, al final, la ciudad con «Cambiar» (es el «Cambiar país» de hoy, `_AddressZoneSheet`). Al tocar una dirección queda elegida y la hoja se cierra; ya no hace falta el botón «Usar esta ubicación».
   - **Otra ciudad (2026-12-23):** en la portada, una dirección o la «Ubicación actual» de otra ciudad se puede elegir y dice «Verás los locales de <ciudad>»; el carrito se vacía. Si allí no hay servicio: «Restaurante no está disponible en <ciudad>» con el botón «Cambiar dirección». En el pago no se cambia de ciudad. Fuera de cobertura no se puede elegir.
   - Es la misma hoja y la misma dirección del «Último paso»: lo que se elige arriba llega al pago.
   - En la app, los nombres y direcciones largos se cortan con «…» y deben avisar si la dirección queda fuera de la zona de entrega.
   A la derecha, el botón de carrito con su contador, siempre a la vista (igual que hoy en la app). Con productos en el carrito aparece además la barra flotante «Ver carrito · N · total» encima del menú inferior, que es nueva (capturas `16b-restaurante-carrito`, `16c-super-carrito`).
2. Buscador «Buscar en …», gris y sin borde, con resultados de locales y productos.

**APROBADA y pasada a la app (propietario, 2026-12-22).** Código: `generador/portada.py`. Fondo blanco. Capturas `16`, `16g`, `16h`, `16i` y `16k` (Restaurante) y `16a`, `16l` a `16n` (Súper).

| | Restaurante | Súper |
|---|---|---|
| 3 | **Categorías** con foto redonda, en una fila que se desliza | **Pasillos** con foto, 4 por fila; el último es «Ofertas» |
| 4 | **Anuncios de los locales**: foto, frase, local, botón y la palabra «Anuncio» | Igual |
| 5 | **Los mejores restaurantes** (por calificación), con «Ver todo» | **Ofertas de la semana**, con «Ver todo» |
| 6 | **Descuentos de hoy**: platos con % rojo y precio anterior tachado | **Los más vendidos**: 6 productos, 3 por fila |
| 7 | **Cupón disponible**: abre «Cupones y beneficios». Sin cupón, no sale | Igual |
| 8 | **Los más pedidos**: lista numerada del 1 al 4 | **Frutas y verduras**, con «Ver todo» |
| 9 | **Todos los restaurantes** hacia abajo, con los filtros encima | **Todos los supermercados**, igual |

- **Botón «+»** en cada producto: lo agrega sin salir de la portada y cambia a la cantidad en azul. Si el plato tiene opciones, abre el producto. Siguen valiendo las reglas del carrito (un solo local a la vez).
- **Local en la lista:** foto grande, «−17% hoy» en rojo y «Plus» encima, nombre, estrella y una línea «Comida casera · 20-35 min · Envío $ 1.500».
- **Al elegir categoría, «Ver todo» o un filtro**, se quitan los anuncios y las secciones: quedan los productos y los locales que cumplen, con «Quitar filtros».
- **Filtros**: Ordenar, Descuentos y Tiempo. «Express Plus» solo sale si algún local lo tiene (hoy apagado, igual que «Entrega prioritaria» en Último paso). Se quitan los dos botones de vista grande o compacta.
- **Una sección sin datos no se muestra.** Las fotos de la maqueta son de relleno (Unsplash); en la app van las del local y del producto.
- **Qué hay y qué falta en el servidor:** banners, categorías, productos destacados, etiquetas, secciones y cupones ya llegan en la portada de hoy. Falta calcular «más pedidos» y «más vendidos» con los pedidos entregados de cada ciudad, y decidir en el panel qué local aparece en los anuncios y cuándo.
- El botón flotante «Ver carrito» baja al lugar de la barra inferior cuando esta se oculta.

Se mantienen aunque la maqueta no los dibuje: chips de etiquetas de productos, secciones del inicio del servicio, locales cerrados atenuados y al final, y «Anuncio».

### 4.17 Envíos (capturas `17` a `17k`)

Mismo recorrido que un viaje, con un paso más: los datos del paquete. En la app: `serviceType == 'delivery'` en `lib/video_style_home.dart` (`_ParcelTwoPanels`, `_ParcelDetailsSecondPanel`, `_ParcelCollapsedFields`); la solicitud se guarda con `service_mode = 'parcel'` y `parcel_kind`.

```
Inicio ──(Envíos)──▶ 1 Dirección de entrega ──▶ 2 Vehículo y precio ──(«Ingresar detalles»)──▶ 3 Datos del paquete
3 ──(«Continuar»)──▶ 4 Punto de recogida ──(«Solicitar envío»)──▶ 5 Buscando repartidor ──▶ 6 Ofertas
6 ──(Aceptar)──▶ 7 Camino a recoger ──▶ 8 En la recogida ──▶ 9 Paquete en camino ──▶ 10 Entregado y calificar
```

**Condiciones al entrar a Envíos** (propietario, 2026-12-30). Al tocar Envíos (o «¿A dónde enviamos?») se abre enseguida el mapa de «Fija la dirección de entrega» y, encima de él, antes de poder elegir nada, sale una ventana (`lib/parcel_terms_dialog.dart`; «Máximo 10 kilos» lleva una pesa dibujada): «Antes de enviar tu paquete» · «Máximo 10 kilos»: «El conductor solo puede llevar algo pequeño y fácil de cargar.» · «Qué puedes enviar»: «Documentos, llaves, ropa o una caja pequeña bien cerrada.» · «Está prohibido enviar» (rojo): «Drogas, armas, explosivos, productos inflamables o cualquier cosa ilegal.» · casilla «Acepto las condiciones: mi paquete pesa 10 kilos o menos y no lleva nada prohibido.» · botón «Aceptar y continuar», apagado hasta marcarla · «Volver».
- Sale en cada entrada, siempre sin marcar. No se repite dentro del mismo pedido ni al ver un envío en curso; después de publicar un envío, el siguiente la vuelve a pedir.
- No se cierra tocando fuera. «Volver» o el botón atrás la cierran junto con el mapa: se vuelve al inicio con el servicio de siempre.
- Con un lugar guardado o reciente, o al repetir un envío del Historial, sale sobre el mapa de la ruta, antes de cotizar; con «Volver» se vuelve al inicio.
- Si se iba a escribir la dirección, la hoja sube después de aceptar.
- En una ciudad solo con Envíos, la entrada es tocar el buscador, «¿A dónde enviamos?» o un lugar guardado, no abrir la app.

1. **Dirección de entrega:** igual a 4.2, con «Fija la dirección de entrega», «¿A dónde enviamos?» y «Confirmar entrega».
2. **Vehículo y precio:** igual a 4.4, con tres vehículos siempre a la vista: **Moto, Auto y Carga** (`expressParcelVehicleCards`), cada uno con la tarifa propia de envíos (`parcel_moto`, `parcel_auto`, `parcel_carga`). En vez del número de pasajeros dice «Paquete». **Solo precio fijo** (propietario, 2026-12-25): una sola fila «Precio fijo», sin «+» ni «−», sin barra de cupones, y el envío se pide siempre con `pricing_mode = fixed` (si una ciudad todavía cotiza solo ofertado, se muestra lo que admite el servidor). Botón «Ingresar detalles».
3. **Datos del paquete** («Detalles de la solicitud»): tres partes que se abren y se cierran:
   - Remitente: nombre y teléfono (obligatorios). Salen ya escritos con los de la cuenta de quien pide, sin quedar fijos: se pueden borrar o cambiar, y lo que la persona cambie no se vuelve a pisar en esa solicitud. Con el remitente completo, «Detalles» abre directo en Destinatario (propietario, 2026-12-29);
   - Destinatario: nombre y teléfono (obligatorios);
   - Descripción y fotos (opcional): hasta 4 fotos. **Se toman con la cámara dentro de Express** (`lib/in_app_camera.dart`): «Foto del paquete», botón, «¿Se ve bien la foto?» y «Usar esta foto». Con la cámara del teléfono Android cerraba la app o el navegador al guardar (propietario, 2026-12-28); queda solo como respaldo si la propia no abre.
   - Cada parte completa muestra un visto verde y su resumen. Si falta algo: «Completa remitente y destinatario para el envío.». Volver regresa al precio sin perder lo escrito.
4. **Punto de recogida:** igual a 4.5, con «Confirma el punto de recogida», «El repartidor recoge el paquete en la calle», marcador «Recogida · …» y botón «Solicitar envío», que es el que envía la solicitud. En la app hoy «Solicitar envío» está en los datos del paquete; aquí pasa a este último paso y allí queda «Continuar».
5. y 6. **Búsqueda y ofertas:** iguales a 4.6 y 4.7, con «repartidor» en vez de «conductor». Sin sombrilla. El envío va siempre a precio fijo: «Buscando repartidor cerca de ti», «Precio fijo · $ …» y «Cancelar envío». **El mapa y «Cerca de ti» solo muestran vehículos con permiso de envíos para ese paquete** (propietario, 2026-12-28); si no hay ninguno, no se dibuja ninguno.
7. a 9. **Seguimiento:** la tarjeta de 4.8–4.10 con los textos de la app y **sin PIN** ni cuenta de espera:

| Etapa | Título | Texto |
|---|---|---|
| 7 | Repartidor camino a recoger | Llegará a recoger en aproximadamente N min |
| 8 | Repartidor en la recogida | Entrega el paquete al conductor asignado · Cuando el repartidor reciba el paquete, comenzará la ruta de entrega. |
| 9 | Paquete en camino | Tu envío se dirige al destinatario |

10. **Entregado:** «Paquete entregado en …», total del envío y «Califica al repartidor». Sin pregunta de sombrilla ni viaje gratis.

Textos nuevos de la maqueta, que hoy no están en la app: los de la dirección de entrega, los del punto de recogida, «Continuar», «Cancelar envío», «Envío programado» y los de la pantalla final.

### 4.18 Pedidos de Restaurante y Súper (capturas `18` a `21h`)

Fuente en la maqueta: `generador/pedidos.py`. Se copió lo que hoy tiene la app, con la paleta única. Los dos servicios tienen portada y local distintos; desde el carrito, los pasos son los mismos.

```
Restaurante ──▶ Portada ──▶ Menú del local ──▶ Producto ─┐
Súper ──▶ Portada ──▶ Tienda ──▶ Categoría ─────────────┴─▶ Carrito ──▶ Último paso
Último paso ──(Efectivo / Transferencia)──▶ Seguimiento
Último paso ──(Mercado Pago, Chile)──▶ Ventana de Mercado Pago ──▶ ¡Pago recibido! ──▶ Seguimiento
Último paso ──(QR, Bolivia)──▶ Paga con QR ──▶ ¡Pago recibido! ──▶ Seguimiento
Seguimiento: Pedido ▶ Preparando ▶ Repartidor ▶ En camino ▶ Entregado ▶ Calificar
```

1. **Menú del restaurante** (`18-menu`, `18d-opiniones`; `_DeliveryMerchantPageV2`): foto, logo, nombre, descripción, nota, tiempo, envío y Express Plus. Pestañas Menú, Opiniones e Información (dirección, horario y pedido mínimo). Chips por sección. Tocar un producto abre su hoja. Con productos: «Ver carrito · N».
2. **Tienda del súper** (`18b-tienda-super`, `18c-categoria`; `MarketStoreView`): buscador, portada, «Abierto hasta…», tiempo / envío / compra mínima, categorías, banner, y filas «Ofertas del día», «Los más vendidos» y una por categoría, con «Ver todo». El botón + suma sin abrir la hoja; si el producto tiene opciones, la abre. Barra: «Ver carrito · N · total».
3. **Producto** (`18a-producto`; `_DeliveryProductPage`): hoja al 92 %. Foto, promoción, precio y precio anterior, grupos de opciones («Elige 1», «Opcional»; «Incluido» o «+ $»), nota, «Otras personas lo combinaron con», cantidad y «Agregar · total». Si falta una opción: «Completa la opción: …». Al agregar: «Producto agregado al carrito.».
4. **Carrito** (`19-carrito`; `_DeliveryCartPage`): local, productos con opciones y nota, + y −, productos sugeridos del mismo local, «Volver al local y agregar más», subtotal e «Ir a pagar · total». Vacío: «Tu carrito está vacío». El carrito es de un solo local: al agregar de otro, se reemplaza (así funciona hoy).
5. **Último paso** (`20-ultimo-paso`, `20a-factura`, `20b-resumen`, `20j-direccion`; `_DeliveryCheckoutV2Page`), en este orden:
   - Compra mínima (propietario, 2026-12-24): si los productos no llegan al mínimo del local, en el carrito y aquí sale «Te faltan {monto} para la compra mínima» y el botón de continuar o pedir queda deshabilitado. El servidor también lo rechaza. No cuentan el envío, la propina ni la prioridad.
   - Entrega: mapa pequeño de 150 px con la ruta real por calles, siempre completa y centrada, e íconos de 26 px (local azul, casa verde) que no la tapan; sin ruta, solo los dos íconos (nunca una línea recta) y se vuelve a pedir sola a los 5, 15, 45 s y luego cada 60 s (`lib/delivery_route_mini_map.dart`, `lib/road_route.dart`; igual en el mapa del seguimiento). Debajo, dirección y «Cambiar» (direcciones guardadas o «Agregar nueva dirección», que abre el mapa).
   - Cómo entregar: En puerta, Llamarme, Conserjería, Dejar afuera; e indicaciones al repartidor.
   - Nota para el local, propina, entrega prioritaria y cupón.
   - Método de pago. Solo los que la cotización trae activos para ese local. Chile: Efectivo, Transferencia y Mercado Pago. Bolivia: Efectivo y QR. La maqueta no dibuja la carga: en la app, sin cotización no sale ningún método (esqueleto mientras carga; si falla, «No pudimos cargar los métodos de pago» con «Reintentar») y «Confirmar» queda deshabilitado.
   - Facturación, donación y resumen (productos, descuentos, envío, prioridad, propina, donación y total).
   - Botón «Confirmar · total» o «Pagar con QR · total».
6. **Paga con QR** (`20c-qr`, `20d-qr-pagado`, `20e-qr-vencido`; `lib/market_qr_payment_page.dart`): se paga antes de enviar el pedido al local. El pago se detecta solo; «¡Pago recibido!» abre el seguimiento a los 3 segundos o al tocar «Ver mi pedido» (la maqueta solo usa el botón). Vencido o cancelado: volver a intentar o cambiar forma de pago.
   **Paga con Mercado Pago** (`20k` a `20n`; `lib/market_mp_payment_page.dart`, Restaurante y Súper): al confirmar se crea el pedido y el cobro se abre encima de Express, en la ventana del navegador (Mercado Pago no admite WebView). Detrás queda la pantalla de espera.
   - Espera: total, «Esperando tu pago… Lo confirmamos solo.», «Abrir Mercado Pago» y «Ver mi pedido». Mientras se prepara el cobro se ve un esqueleto de carga.
   - Quien confirma es el servidor (aviso de Mercado Pago o consulta), nunca el navegador. Se revisa el pedido cada 3 segundos y también al volver a Express.
   - Confirmado: la ventana se cierra sola en la app de Android y sale «¡Pago recibido!» con «Pagado con Mercado Pago», aunque el cliente haya vuelto atrás. A los 3 segundos abre el seguimiento.
   - Si no abre: «No pudimos abrir Mercado Pago. Inténtalo de nuevo.» Atrás o «Ver mi pedido» llevan al seguimiento, donde sigue el botón «Pagar con Mercado Pago» hasta que se pague. Si el pedido se cancela, también va al seguimiento.
   - La maqueta no dibuja la página de Mercado Pago: solo marca su lugar. Los botones punteados «Simular: …» no van en la app.
7. **Transferencia** (`20f` a `20i`; `_transferCard`): «Todavía no transfieras» → datos del banco y «Subir foto del comprobante» → «Verificando tu pago» → aprobado o rechazado.
8. **Seguimiento** (`21` a `21e`; `_DeliveryOrderTrackingPage`): mapa con local, casa y repartidor, y la misma tarjeta del viaje, que sube y baja:
   - **Cancelar pedido** (propietario, 2026-12-24): botón de borde rojo mientras el local no lo acepte y el pedido no esté pagado ni tenga comprobante enviado. Confirma «¿Cancelar pedido?» («Volver» / «Cancelar pedido») y la pantalla de cancelado dice «Cancelaste el pedido». Si ya está pagado, el servidor responde «Este pedido ya está pagado. Escríbele al local para cancelarlo.».

| Estado | Título | Texto |
|---|---|---|
| Recibido | Esperando al local | Recibimos tu pedido |
| Recibido, Mercado Pago sin pagar | Falta pagar tu pedido | Esperando tu pago con Mercado Pago |
| Preparando | El local está preparando tu pedido | Te avisaremos cuando salga |
| Buscando | Buscando repartidor… | Buscando un repartidor cerca del local |
| Asignado | Repartidor camino al local | (sin texto) |
| En camino | Pedido en camino | (sin texto) |
| Entregado | Pedido entregado | Entrega completada |
| Cancelado | Pedido cancelado | El pedido fue cancelado |

   Con repartidor: Chat, Chat local y Código («Código de entrega»). **«Llamar» aparece desde «Pedido en camino»** (propietario, 2026-12-25): antes, mientras va al local, espera o recoge, no se muestra (tampoco en gris) y queda solo el chat; vale igual en restaurante y súper. El repartidor puede llamar al cliente siempre. El servidor lo exige también a las versiones ya instaladas. Viajes, fletes y envíos no cambian. El cliente no elige repartidor ni oferta: se asigna solo. Abierta, la tarjeta muestra repartidor, local, dirección, productos y pago.
9. **Entregado y calificar** (`21f`, `21g`, `21h`): resumen y «Calificar pedido»: el comercio o un producto, 1 a 5 estrellas y opinión.

Diferencias con la app de hoy, a propósito:

- «Calificar pedido» está en el pedido entregado. Hoy está en «Mis pedidos», que se quita porque el historial es único (4.14).
- Tocar un pedido del Historial abre este seguimiento.
- Con repartidor asignado, la app muestra todavía «Recibimos tu pedido»; en la maqueta ese texto no sale.

Se mantienen aunque la maqueta no los dibuje: local cerrado («Local cerrado», sin poder pedir), opiniones de cada producto, «QR Veripagos» de la prueba real y errores de conexión.

### 4.19 Avisos, soporte, calificaciones, contactos y privacidad (capturas `22` a `25a`, `13a-perfil-soporte`)

Fuente en la maqueta: `generador/soporte.py`. Hoy todo está en «Centro Express» (`lib/connected_center.dart`), una página con tres pestañas que se abre desde el menú ☰ o desde Ayuda. En la maqueta ese centro **se separa en tres pantallas** y se conserva su contenido.

| Hoy | Maqueta |
|---|---|
| Menú ☰ → Centro Express → Avisos | **Avisos**: campana con contador en Inicio, Restaurante y Súper; y Perfil → Avisos |
| Campana de pedidos → «Notificaciones» (`_DeliveryNotificationsPage`) | **Se quita**. Los avisos de estado no se guardan en ninguna lista; las promociones de comida van a Avisos |
| Centro Express → Chat | **Ayuda y soporte** → «Contactar soporte» |
| Perfil → Ayuda (`ExpressHelpPage`) | Perfil → **Ayuda y soporte** |
| Centro Express → Calificaciones | Perfil → **Calificaciones** (también al tocar la nota del Perfil) |
| Detalle del viaje → Soporte: abre Centro Express en la pestaña Avisos | Abre directo el **chat** |

El grupo «Soporte y seguridad» del Perfil queda: Avisos (contador rojo de sin leer) · Calificaciones («N por calificar») · Ayuda y soporte · Contactos de confianza · Privacidad y datos. Cada pantalla vuelve al lugar desde donde se abrió. El Centro Express del **conductor** no cambia.

1. **Avisos** (`22-avisos`; `AvisosList`, `myAnnouncements`): **solo lo que envía Express**: promociones, cupones, eventos, novedades y comunicados. Nada de viajes ni pedidos (propietario, 2026-12-21). Una lista, del más nuevo al más viejo.
   - Tarjeta: ícono o imagen del aviso, tipo, fecha, título (2 líneas), texto (2 líneas). Sin leer: borde azul, título más grueso y punto. «Importante» va en rojo; los demás, en azul (paleta única; hoy evento es morado y novedad verde).
   - Los seis botones de filtro pasan a una hoja que abre el botón de rayitas (`22a-avisos-elegir`), igual que en Historial: Todos, Sin leer, Promociones, Cupones, Avisos, Eventos, Importantes, Novedades. **Promoción** y **Cupón** son tipos nuevos: hay que agregarlos también en el panel (hoy tiene Aviso, Evento, Importante y Novedad).
   - Tocar un aviso lo marca como leído y lo abre.
   - **Notificaciones de viajes, envíos y pedidos** (paso «Tocar una notificación del teléfono», `22c-notificaciones`, solo de la maqueta). Llegan al teléfono, **no suman al contador ni aparecen en Avisos**, y al tocarlas se revisa el estado actual en el servidor:

     | Notificación | A dónde lleva |
     |---|---|
     | Solo sirve durante el servicio (conductor asignado, en camino, llegó; pedido preparando, en camino…) y **sigue activo** | Viaje o envío en curso, o seguimiento de ese pedido |
     | Lo mismo, pero **ya no está activo** | Inicio |
     | Viaje, envío o pedido **completado o entregado** | Ese mismo viaje, envío o pedido en Historial |
     | Viaje, envío o pedido **cancelado** | Ese mismo viaje, envío o pedido en Historial |
     | Promoción, cupón o comunicado | Ese aviso |

     Se abre siempre por su ID; al volver, queda en Historial. Si no se encuentra ese ID, abre Historial.

     En la app: `_handlePushEvent` (`lib/connected_experience.dart`) y `ExpressPushEvent`. **Falta el ID (comprobado en la base el 2026-12-21, últimos 30 días):** los pedidos guardan `marketplace_order_id` (88 de 88), pero los avisos de viaje no guardan `trip_id` (`trip_cancelled` 0 de 101, `trip_completed` 0 de 275, `trip_status` 8 de 839) y los de envío tampoco guardan ninguno. Para implementarlo hace falta: (1) una migración nueva que guarde el ID del viaje, envío o solicitud en `metadata`; (2) que `express-push-dispatch` envíe también el ID del pedido y del envío (hoy envía `trip_id` y `ride_request_id`); (3) que `ExpressPushEvent` lea esos ID (hoy solo `ride_request_id`). La pantalla se decide con el tipo de aviso y el estado actual en el servidor.
   - Se mantienen: deslizar para actualizar, abrir un aviso desde la notificación del teléfono, «Este aviso ya no está disponible.», vacío, filtro vacío y error con «Reintentar».
2. **Aviso abierto** (`22b-aviso-abierto`; `AvisoDetailPage`): imagen si tiene, tipo, fecha, título, texto completo, hasta 3 botones con enlace y «Este aviso se elimina automáticamente el …». En la lista ya no van los botones con enlace; están dentro del aviso.
3. **Ayuda y soporte** (`23-ayuda`): el contacto pasa arriba; luego las 6 preguntas frecuentes del pasajero y Legal (Términos y Privacidad), con los textos de la app. La última respuesta dice «Perfil → Historial» (antes «Historial de viajes»).
4. **Chat con soporte** (`23a-chat`, `23b-chat-primera-vez`; `_ChatsTab`, tabla `support_messages`): aviso de que es solo con el equipo, mensajes, campo de hasta 2000 caracteres y enviar. Con error de envío: «No se pudo enviar a soporte».
5. **Calificaciones** (`24-calificaciones`; `_RatingsTab`, `my_rating_summary`): resumen privado (nota, rango y cantidad), **Por calificar** arriba y **Ya calificados** abajo. Suma los pedidos de Restaurante y Súper, que hoy se califican aparte. Cada fila muestra con quién o qué local, destino, fecha y precio (hoy: «Viaje completado» y precio). Cargar de 10 en 10, como el Historial.
   - Rango: 4,8 Excelente · 4,5 Muy buena · 4,0 Buena · 3,0 En desarrollo · menos: Necesita mejorar · sin notas: «—» y Sin rango todavía.
   - La nota del pasajero se muestra en el Perfil (hoy sale «—» aunque el dato existe).
6. **Calificar** (`24a-calificar`): una sola ventana. Viaje o envío: texto de privacidad, 5 estrellas ya marcadas y comentario privado opcional. Pedido: elegir comercio o producto, estrellas y opinión (no es privada; sale en Opiniones). «Después» o «Enviar».
7. **Inicio no pide calificar** (2026-12-23, orden del propietario): se quitaron la barra «Califica al conductor» y la ventana suelta de la sombrilla. Las dos cosas salen solo en «Llegaste a …»; lo que quede sin calificar está en Perfil → Calificaciones.
8. **Contactos de confianza** (`25-contactos`; `_SafetyPage`): lista, vacío y «Agregar contacto» (nombre y teléfono con el código del país). Cada contacto se puede cambiar (lápiz, la misma ventana) y borrar (papelera, con la confirmación «¿Borrar contacto?») (propietario, 2026-12-24). El SOS sigue solo dentro del viaje.
9. **Privacidad y datos** (`25a-privacidad`; `ExpressPrivacyDataPage`): mismos textos, enlaces, correo y las dos confirmaciones para eliminar la cuenta (escribir ELIMINAR).

### 4.20 Lugares guardados (capturas `26` a `26d`)

Fuente en la maqueta: `generador/lugares.py`. En la app hoy: `SavedAddressesPage` (`lib/saved_addresses_page.dart`, tabla `saved_addresses`), con título «Lugares guardados» o «Elige tu destino», una lista simple y solo agregar y eliminar.

1. **Lista** (`26-lugares`, `26d-lugares-vacio`): **Casa** y **Trabajo** siempre arriba, con «Agregar» si faltan; debajo, **Otros lugares**. Casa y Trabajo se reconocen por el nombre, como hoy en el Inicio.
2. **Tocar un lugar** lleva a «Tu ruta y pedir» con ese destino (hoy, desde el Perfil no pasa nada; desde el Inicio sí).
3. **Opciones ⋮** (`26a-lugares-opciones`): Ir a este lugar, Cambiar nombre, Cambiar ubicación y Eliminar (con confirmación). **Cambiar nombre y ubicación son nuevos**: hoy hay que eliminar y volver a guardar. Casa y Trabajo no cambian de nombre.
4. **Agregar lugar** (`26b-lugares-mapa`, `26c-lugares-nombre`): el mismo mapa que se arrastra o la búsqueda, y después el nombre. Si se tocó «Agregar» en Casa o Trabajo, no se pide el nombre.
5. En el Inicio, Casa y Trabajo salen de esta lista; si falta uno, su fila dice «Agregar» y abre el mapa.
6. Error de carga con «Reintentar» (hoy un error se ve como lista vacía). Se mantiene el aviso de dirección sin ubicación en el mapa.

### 4.21 Editar perfil, foto y verificación por WhatsApp (capturas `27` a `27n`)

Fuente en la maqueta: `generador/perfil.py`. En la app: `lib/edit_profile_dialog.dart`, `lib/profile_phone_save.dart`, `lib/whatsapp_verification_gate.dart` y `_edit` en `lib/express_account_pages.dart`. Los puntos marcados **CAMBIA** los aprobó el propietario el 2026-12-21 (D17); el resto queda como hoy.

1. **Ventana «Editar perfil»** (`27-editar-perfil`, `27a-pais`): Nombre completo, código de país (Bolivia +591 / Chile +56) con Número de teléfono, Cancelar y Guardar. El correo no se edita.
2. **País inicial**: el del número guardado; si no hay, la ubicación, luego el país del perfil y al final Bolivia.
3. **CAMBIA – Errores dentro de la ventana** (`27f-error-en-ventana`): en rojo, encima de los botones, sin cerrar la ventana ni perder lo escrito; se borran al volver a escribir. Hoy la ventana se cierra y el error sale abajo. Textos: «Escribe un nombre y un teléfono válidos.», «Este número de teléfono ya está registrado en otra cuenta. Usa otro número o entra con tu cuenta existente.» y «No se pudo guardar tu perfil.»
4. **CAMBIA – Aviso al guardar**: «Perfil actualizado.» al guardar el nombre o al confirmar el número. Si no se cambió nada, solo se cierra. Si es un conductor aprobado, el cambio sigue yendo a revisión: «Solicitud enviada. Se aplicará cuando la administración la apruebe.»
5. **Número nuevo** (`27b-verificar`, `27c-codigo`): abre «Verifica tu nuevo número», se envía el código por WhatsApp y se escribe (6 dígitos; el sexto confirma solo) o se pega. Al volver de WhatsApp, un código copiado se pega solo. «Pedir otro código» espera la cuenta regresiva.
6. **CAMBIA – Cerrar la verificación** (`27j-cerrar-verificacion`): el nombre se guarda y el número no: «Nombre actualizado. Tu número sigue siendo el mismo.» (sin cambio de nombre: «Tu número sigue siendo el mismo.»). Hoy se pierden los dos. El nombre se guarda antes de abrir la verificación, pero solo si el número no está en uso.
7. **Sin código**: el primer teléfono de la cuenta y las zonas con la verificación apagada se guardan directo.
8. **Errores del código** (`27d-codigo-incorrecto`): incorrecto y vencido están en la maqueta; demasiados intentos, espera, límite diario y fallo de envío usan los textos de `whatsAppVerificationErrorText`.
9. **Chip del Perfil** (`27e-sin-verificar`): «WhatsApp verificado» o «WhatsApp sin verificar · toca para verificar», que abre «Verifica tu WhatsApp».
10. **CAMBIA – Foto del pasajero con verificación de persona real** (propietario, 2026-12-21). El retrato lleva el botón de cámara, como el del conductor (`13-perfil`). Solo se toma con la cámara, sin galería. Se comprueba que sea una persona real y, **desde el 2026-12-22, se compara con la foto anterior** (nunca con el carnet). Si pasa, se carga sola; si no es una persona real, se rechaza; si es otra cara, «Tu foto no coincide» (`27s-foto-no-coincide`) y toma otra. Al **tercer intento** no se bloquea a nadie: si es una persona real, esa foto pasa a ser la de perfil («Esta es ahora tu foto de perfil.») y la referencia de las siguientes; si es un dibujo o no se ve una cara, nunca se guarda, pero el viaje se puede pedir igual («Sigue con tu viaje. Te pedimos la foto la próxima vez.»). Nada queda pendiente de revisión. Mientras tanto la foto anterior no cambia. Recorrido:
    1. **Preparación** (`27g-foto-preparar`), **cámara con óvalo** (`27h-foto-camara`) y **revisión** (`27k-foto-revisar`): es la cámara guiada que ya existe, `showDriverGuidedCapture` con `DriverCaptureKind.face` y `allowGallery: false` (`lib/driver_guided_capture.dart`), con título «Foto de perfil». Solo cambian los colores a la paleta única.
    2. **Comprobando** (`27l-foto-comprobando`, nueva): «Comprobando tu foto…». Aquí sí se espera el resultado (la verificación de identidad de hoy no espera).
    3. **Aceptada** (`27i-foto-puesta`): vuelve al Perfil con la foto y «Foto actualizada.»
    4. **Rechazada** (`27m-foto-rechazada`, nueva): «No aceptamos esta foto», con el motivo: «Tiene que ser una foto tuya, tomada en el momento. No sirven dibujos ni fotos de otra foto.» o «No vemos tu cara en la foto.» Botones «Tomar otra foto» y «Cerrar».
    5. **Servicio caído, sin respuesta o sin cupo** (`27n-foto-servicio-caido`, nueva): nunca se acepta la foto sin comprobar. «No pudimos comprobar tu foto», con «Reintentar» y «Cerrar».

    6. **La misma foto en el primer viaje y en la selfie del día** (propietario, 2026-12-22; capturas `27o` a `27r`): detalle en `CAMBIOS_PENDIENTES.md`, punto 9.

    Cómo implementarlo en el servidor:
    - **Dos comprobaciones, en este orden**: (a) que haya una cara, con el detector propio y gratuito (`face_detector.mjs`); (b) que sea una persona real, con Luxand `/photo/liveness/v2`, como en `passenger-identity-run`, pero sin `/photo/similarity`. **Hecho distinto:** las dos cosas las dice Luxand (la comparación avisa si no hay una cara). La (b) sola no basta: hasta el 2026-12-21 aprobó todas las fotos comprobadas, incluidas 7 en las que la comparación no encontró cara en alguna de las dos fotos.
    - **Probar antes de encender**: dibujos, muñecos, foto de una pantalla, foto impresa y varias personas reales, y ajustar el mínimo (hoy 0.60). No hay ningún caso rechazado en los datos, así que **no está demostrado que rechace dibujos**.
    - **Cerrar el atajo**: hoy la app puede subir a `passenger-profile` y llamar a `passenger_set_profile_photo` directamente, sin comprobar nada. La foto debe subirse a un lugar temporal y solo el servidor, tras aprobarla, copiarla y guardar `users.profile_photo_path`. Hace falta una migración nueva para quitar ese permiso a la app; revisar también la «Foto de perfil de hoy» (`lib/passenger_verification_page.dart`), que usa la misma función.
    - **Costo**: una llamada a Luxand por foto con cara. Hay un tope mensual de 900 llamadas compartido con conductores y pasajeros, sin límite diario por pasajero (propietario, 2026-12-22); estas llamadas cuentan en el tope.
    - **Falta en la app**: el Perfil hoy lee `avatar_url`; debe mostrar `profile_photo_path` con enlace firmado y dejar `avatar_url` como reserva. El conductor hoy solo ve la foto si `passenger_verified` es verdadero (`lib/driver_request_passenger.dart`), y el viaje en curso lee `avatar_url`; revisar si la verá siempre (`driver_can_view_passenger_profile_photo`).
    - **Límite conocido**: la primera foto no se compara con nada; quien se la toma primero queda como dueño de la cara.
    - Las caras de la maqueta son dibujos de ejemplo; el botón «Simular» no pasa a la app.

### 4.22 Conducir con Express (capturas `28` y `28a`)

Fuente en la maqueta: `generador/cuenta.py`. Copiado como está hoy, con la paleta única (en la app estas pantallas usan `#01339E`, y la tarjeta de estado del registro es naranja).

1. **Texto de la fila del Perfil** según el estado de conductor (se ve con el botón «Simular» de abajo): «Conducir con Express», «Continuar registro de conductor», «Solicitud de conductor en revisión», «Corregir documentos», «Revisar registro de conductor» y «Cambiar de modo». En revisión o rechazado abre «Vehículo y documentos» (`DriverVehicleDocumentsPage`), que es del conductor y no está en la maqueta. En la web de Producción la fila no aparece (solo cuentas de Prueba). Si el registro de su ciudad está cerrado y no es conductor ni lo registró el administrador, la fila tampoco aparece («Simular: registro cerrado en su ciudad»).
2. **«¿Cómo quieres usar Express?»** (`28-elegir-modo`, `lib/mode_chooser.dart`): Pasajero, con «Modo actual», vuelve al Perfil; Conductor dice «Regístrate para conducir con Express» o «Entra a conducir con Express». Las fotos son `assets/modo/`. Es la misma pantalla que ve una cuenta nueva, sin la flecha de volver.
3. **«Registro de conductor»**: rediseñado, ver 4.25. La captura `28a-registro-conductor` muestra cómo es hoy.
4. **Problema de hoy en Iquique** (consulta del 2026-12-21): el registro de conductores está abierto, pero no hay ningún servicio visible para conductores en Producción, así que nadie puede pasar del paso 1. Desde el 2026-12-28 salen los servicios activos de cada ciudad (4.25).

### 4.23 Cerrar sesión, entrar y crear cuenta (capturas `29` a `29b`)

En la app: `_logout` (`lib/mobile_main.dart`) y `ExpressAuthPage` (`lib/auth_entry.dart`). Copiado como está hoy.

1. **Cerrar sesión** pregunta «¿Cerrar sesión?» con «Volver» y «Cerrar sesión», en el Perfil del pasajero y del conductor; al confirmar muestra la pantalla de entrada (D19 resuelto, 2026-12-24). En las pantallas de bloqueo o verificación sale sin preguntar.
2. **Entrar** (`29-entrar`, `29b-entrar-error`): correo, contraseña con ojo, «¿Olvidaste tu contraseña?», Ingresar, Continuar con Google (y con Apple solo en iPhone), Crear una cuenta, Privacidad y Términos. Los mensajes son los exactos de la app.
3. **Crear cuenta** (`29a-crear-cuenta`): nombre, país y teléfono, código de asesor (opcional), correo y contraseña de 8 caracteres o más. Google no aparece aquí, salvo si se llegó por el QR de un asesor. Al terminar vuelve a Entrar con «Cuenta Express creada. Confirma tu correo para ingresar. Tu número quedará registrado sin código SMS.»
4. No están en la maqueta: la corrección de correos mal escritos («¿Quisiste decir…?»), la revisión del código de asesor y la pantalla de contraseña nueva que abre el enlace del correo.

Los mensajes que empiezan con «(Maqueta)» y los botones «Simular» no pasan a la app.

### 4.24 Dibujos de categorías, arranque e ícono navideño (capturas `01`, `01c`, `30` y `30a`)

Fuente: `generador/arranque.py`, `generador/ilustraciones/` (modelos 3D) y `generador/img/cat_*.webp`.

1. **Dibujos.** Son propios, inspirados en el estilo que mandó el propietario; no se copian los de la otra app. Hay dos juegos: Navidad (un personaje distinto por servicio y luces: persona con gorro en Viajes, muñeco de nieve en Envíos, galleta de jengibre en Restaurante y reno en Súper) y resto del año (los mismos objetos sin adornos). Pesan entre 9 y 33 KB cada uno.
   - **Viajes** es una persona con la mano en alto, fija, y al lado el vehículo (capas `cat_rperson`, `cat_rmoto` y `cat_rcar`, mismo encuadre). El vehículo sale de los tipos de viaje activos en la zona: **solo moto activa = solo moto, sin movimiento** (hoy); moto y auto activos = se turnan cada 3 segundos, uno sale por la derecha y el otro entra por detrás de la persona; solo auto = solo auto (`01d-inicio-viajes-auto`). Nunca se muestra un vehículo que no está activo.
   - Con «reducir movimiento» no rota: se queda el primero activo. Los botones «Simular: Navidad» y «Solo moto» son solo de la maqueta.
2. **Arranque** (`30-arranque`, cuadros en `30a-arranque-cuadros`). Seis animaciones y la de hoy (`lib/express_splash.dart`). Todas se hacen con Flutter, sin paquetes nuevos: `AnimationController` más `ScaleTransition`, `ClipPath` y `CustomPainter`. La maqueta abre con la elegida; se repite con «0. Abrir la app» y se cambia con «0b». La lista «Arranque de la app» y los botones «Ver otra animación» y «Repetir» son solo de la maqueta.
   - **Elegida por el propietario (2026-12-21): «Logo que se dibuja».** Es la única que se implementa y reemplaza a la de hoy. Fondo blanco; la línea azul `#0B57D0` traza el logo en 1 s; de 0,9 a 1,25 s se rellena; de 1,1 a 1,45 s sube el nombre «Express»; de 1,75 a 2,1 s se desvanece y deja ver Inicio o Entrar. En Flutter: `CustomPainter` con `PathMetric.extractPath` sobre el trazado `D` de `arranque.py`.
   - **Es lo primero que se ve (propietario, 2026-12-28): ninguna pantalla azul, negra ni con el ícono antes.** En la web lo dibuja `web/index.html` desde que abre la página, y se queda hasta que la app tiene qué mostrar: se dibuja una sola vez. En Android la ventana de inicio es blanca y sin ícono, también en modo oscuro (`prepare_android_branding.py`).
   - Si la app sigue cargando, se queda con el logo ya dibujado y se desvanece al terminar; nunca muestra un Inicio vacío.
   - En Navidad, a las seis se les suma un gorrito que cae sobre el logo (en la elegida, al segundo 1,05) y nieve suave; fuera de esas fechas no aparecen. Usan las mismas fechas que los dibujos.
   - Con «reducir movimiento» activado en el teléfono, solo se desvanece.
3. **Ícono navideño** (`docs/maquetas/icono-navidad/`): opciones A (gorrito), B (gorrito y bolitas) y C (nieve), en PNG de 512 × 512. **Elegida por el propietario (2026-12-21): C, nieve.** Archivos en `final/`: `play-store-512.png` (ficha de Play), `icono-1024.png`, y las capas `android-fondo.png` y `android-frente.png`. Todavía no reemplazan a `assets/branding/express_app_icon.png`; esa imagen también la usan Entrar y el arranque, así que el ícono navideño va en un archivo aparte.
   - El ícono del teléfono solo cambia con una versión nueva de la app, y hace falta otra para quitarlo. El de la ficha de Play se sube aparte en Play Console.
   - Hoy `flutter_launcher_icons` genera solo el ícono clásico, sin capas adaptables; al implementar se agregan `adaptive_icon_background` y `adaptive_icon_foreground` con las dos capas (sin margen extra: el dibujo ya entra en la zona segura de 66 dp).

### 4.25 Registro de conductor rediseñado (capturas `31` a `31i`)

**Aprobado por el propietario el 2026-12-27 y pasado a la app.** Fuente en la maqueta: `generador/registro.py`. En la app: `DriverSetupPage` (`lib/driver_setup.dart`) con las piezas de `lib/driver_registration_kit.dart`. Pide los mismos datos que antes; cambia la presentación. «Hoy», abajo, es la pantalla anterior.

**Qué cambia respecto de hoy**

| Hoy | Rediseño |
|---|---|
| Tarjeta de estado, barra de avance y lista vertical de pasos, todo a la vez | Una pantalla por paso: título, «Paso N de M» y una barra por tramos |
| Los servicios se eligen en Zona y otra vez en Vehículo | Solo en Zona; Vehículo muestra lo elegido |
| Salen Moto Express y Moto Plus, y el conductor no sabe cuál apretar | Los servicios activos en la ciudad, con los nombres de «Mis servicios autorizados» (pedido del propietario, 2026-12-28) |
| El carné se carga en Perfil y reaparece en Documentos | Se carga en Perfil; en Documentos solo figura como «Ya la cargaste» |
| La casilla «Confirmo que…» viene marcada y bloqueada | El conductor la marca; sin marcarla no se envía |
| Para corregir algo hay que volver paso por paso | «Editar» en cada bloque de Revisión, y «Guardar» vuelve ahí |
| Botones «Atrás» y «Continuar» abajo | Solo «Continuar»; volver es la flecha de arriba |
| El aviso final es un cuadro de diálogo | Pantalla «Registro enviado» con el mismo texto |

1. **Antes de empezar** (`31-registro-inicio`): nueva. Lista lo que hay que tener a mano. «Tu avance se guarda solo» es cierto hoy (`_persistDraftSoon`).
2. **Zona** (`31a-registro-zona`, `31b-registro-zona-auto`): país, ciudad y «Detectar de nuevo». **Servicios:** se elige en qué trabaja, no la tarifa.
   - «Taxi y pasajeros», «Paquetería y documentos» y «Pedidos de restaurantes». Sale solo lo que está activo en la ciudad (`work_services` de `driver_onboarding_catalog`); lo apagado no se nombra. Se pueden elegir varios.
   - Moto Plus no es un servicio: es la sombrilla y se elige al conectarse. Por debajo se guarda la tarifa que pide el servidor (`driverServiceTariffs`).
   - Si hay más de un tipo de vehículo en la ciudad, se elige aquí. Si hay un solo servicio, viene elegido.
   - Paquetería y restaurantes quedan solicitados al enviar el registro; se ven en «Mis servicios autorizados».
3. **Perfil** (`31c-registro-perfil`): número, frente, reverso y foto de perfil, que es una sola (4.26). Las fotos usan la cámara guiada de hoy (`lib/driver_guided_capture.dart`, `31d-registro-camara`), con sus consejos previos, linterna y galería, que la maqueta no repite.
   - **Chile con Socure encendido** (`31h-registro-socure`): primero sale «Verifica tu identidad» y nada más. Al volver aprobado, el RUT y las fotos ya están puestos. Si Socure está apagado, falla o no responde, salen las fotos a mano.
   - **Foto de perfil mal sacada** (`31i-registro-foto-rechazada`): el motivo en rojo y «Tomar otra foto». Cara y cuerpo limpios: sin audífonos, lentes, gorra, casco, capucha, mascarilla ni objetos en las manos o delante (propietario, 2026-12-27). Son 5 intentos, con los que quedan a la vista; después «Espera unos minutos» con «Entendido», 10 minutos y otros 5. Nunca pasa a revisión manual por la calidad de la foto. Si la selfie de Socure sirvió para verificar pero no para el perfil, se conserva y solo se pide la de perfil.
   - **Cámara de la foto de perfil** (saltos «Registro 2. Foto: …»): antes de abrirla, «Prepárate para la cámara» con cinco consejos; si sale mal, «Necesitamos otra foto» con el motivo y los intentos que quedan; al quinto, «Espera unos minutos». El recuadro rojo dentro del paso 2 es solo para la selfie de Socure (Chile) que no sirve de perfil. En Bolivia el carnet lleva «Vencimiento (opcional)».
4. **Vehículo** (`31e-registro-vehiculo`): marca, modelo, placa, año, color y de 1 a 4 fotos. Año y color siguen siendo opcionales. El color pasa de texto libre a muestras y guarda el nombre («Azul»); «Otro» deja escribir uno que no está. Si la opción elegida admite más de un tipo de vehículo, aquí se pregunta cuál.
5. **Documentos** (`31f-registro-documentos`): solo los que pide la ciudad además del carné. Hoy Chile pide la licencia (número, frente, reverso y vencimiento); Bolivia no pide nada más, así que el paso no aparece y son 4 en lugar de 5. La lista sale de `driver_document_requirements`.
6. **Revisión** (`31g-registro-revision`) y **Registro enviado**. Al salir sin terminar, el Perfil avisa «Completa tus datos de conductor y vehículo para enviar la solicitud.» «Confirma que la información es correcta.» es el único mensaje nuevo.

No cambia la base de datos, salvo la foto única (4.26).

### 4.26 Vehículo y documentos: corregir lo rechazado (capturas `32` a `32d`)

Pedido del propietario (2026-12-21). Fuente en la maqueta: `generador/vehdoc.py`. En la app: `DriverVehicleDocumentsPage` (`lib/driver_setup.dart`). Se abre desde el aviso o desde Perfil → «Corregir documentos» o «Solicitud de conductor en revisión».

1. **Aviso** (`32-documentos-aviso`): uno por cada cosa rechazada, con el motivo escrito en el panel. Al tocarlo abre esta pantalla en la lista.
2. **Lista** (`32a-documentos-corregir`): arriba, cuántas cosas hay por corregir; cada una con su motivo y un botón que abre directamente la cámara de esa foto. Debajo, el resto con su estado, «Editar» en el vehículo y «Cambiar» en país y zona (igual que hoy). Lo aprobado no se vuelve a pedir.
3. **Foto nueva** (`32b-documentos-foto-nueva`): queda «Foto nueva, sin enviar» y aparece «Enviar a revisión». Se envía lo que esté listo; lo demás sigue por corregir.
4. **Vehículo** (`32c-documentos-vehiculo`): solo se edita, con el formulario del registro, y se guarda al momento.
   - **Decidido por el propietario (2026-12-21): el vehículo no se revisa ni se rechaza.** Lo que el conductor ingrese queda visible y aprobado automáticamente, porque no hay forma de comprobar con la placa si el color o los datos son verdaderos. No agregar al panel botones para rechazar vehículos.
5. **En revisión** (`32d-documentos-revision`): solo cuando no queda nada por corregir. En la app, la foto de perfil o del vehículo pedida otra vez sale en la lista con su motivo.

**En la app (2026-12-28):** cada documento por corregir es una tarjeta con sus partes rechazadas y el motivo; el botón abre su formulario, con las mismas piezas del registro. Las pantallas exactas están en `flujo-conductor`, sección «14. Bolivia».

La maqueta no muestra lo que sigue y debe conservarse: los avisos de vencimiento («Documento vencido», «Tu documento se vencerá pronto») y los demás documentos de la zona (licencia en Chile), que se corrigen de la misma forma por frente y reverso.

**Una sola foto: perfil y reconocimiento facial**

- Se toma una vez, con la cámara; es la que verifica el sistema, la que revisa el panel y la que ven los pasajeros. En toda la app y en el panel se llama **«Foto de perfil»**; desaparecen «Fotografía facial», «Foto facial» y «selfie» en los documentos del conductor.
- Un solo archivo, un solo estado y un solo rechazo. Rechazarla pide una foto nueva, que reemplaza a la anterior en los dos lugares.
- Cambiarla después desde Editar perfil reemplaza la misma foto única y pasa por la misma verificación.

**Qué existe hoy y qué falta** (código y base revisados el 2026-12-21)

| Parte | Hoy | Falta |
|---|---|---|
| Frente y reverso del carné | El panel los rechaza por separado con motivo (`admin_driver_kyc_bolivia_manual_review_part`) y avisa | Solo la pantalla nueva |
| Licencia y otros documentos | Igual (`admin_driver_license_review_part`, `admin_driver_document_review_part_v2`) | Solo la pantalla nueva |
| Vehículo | Nadie lo revisa; editarlo no cambia el estado del conductor (migración `20261221233000`) | Nada |
| Foto única | Se guarda en `selfie_object_path` y en `profile_photo_path`. En el panel salen dos tarjetas, «Fotografía facial» y «Foto de perfil», que se aprueban por separado. De 72 conductores con foto facial, 57 usan el mismo archivo y 15 tienen dos archivos distintos (4 de ellos con idéntico contenido) | Una sola tarjeta en el panel; en la base, que cambiar una cambie la otra; en la app, no subir la copia (`profileMirrorPath`) |

Los avisos de carné y foto abren hoy el formulario del carné; deben abrir la lista. Los conductores con dos fotos distintas no se tocan sin decidir antes cuál queda (D22).

### 4.27 «Cerca de ti» en vivo (capturas `01`, `01a`, `01d`, `01e`, `01f`, `02`)

Pedido del propietario (2026-12-21): el mapa debe ser real, mostrar a los conductores en tiempo real, buscarlos de verdad y decir a cuántos minutos están. **Está prohibido implementarlo como dibujo o con números fijos.** Fuente en la maqueta: `generador/cerca.py`; ahí las posiciones son simuladas, pero el número y los minutos se calculan con ellas.

**Qué se ve**

| Estado | Texto de la píldora |
|---|---|
| Buscando (primera consulta) | «Buscando conductores cerca…», con un pulso en tu punto |
| Con conductores | «6 motos cerca · la más cercana a 3 min»; con uno, «1 moto cerca · a 3 min». Punto verde «En vivo» |
| Nadie (`01e-cerca-nadie`) | «Ahora no hay conductores cerca» |
| Sin permiso o sin GPS (`01f-cerca-sin-ubicacion`) | «Activa tu ubicación para ver quién está cerca». Al tocar, pide el permiso |

- Dice «motos», «autos» o «conductores» según los servicios activos de la zona, y solo muestra esos vehículos.
- «Fija tu destino» muestra los mismos conductores y la misma píldora sobre el mapa grande.
- El vehículo es el marcador de la app (`mapVehicleMarker`, `assets/map_markers/`), girado hacia donde avanza.

**Los dos se rastrean: conductores y pasajero** (pedido del propietario, 2026-12-21)

- **El mapa de «Cerca de ti» no lo puede mover el usuario** (propietario, 2026-12-21): ni arrastrar, ni acercar, ni girar. Se mueve solo, siguiendo su ubicación. Deslizar el dedo encima solo desplaza el inicio; un toque abre «Fija tu destino», que es el único de los dos que se arrastra.
- El punto azul es la ubicación real del pasajero y avanza con él; no es un punto fijo. En «Cerca de ti» y en «Fija tu destino» el mapa lo sigue.
- En «Fija tu destino», si arrastra el mapa, el mapa deja de seguirlo y queda donde lo puso, pero el punto azul sigue moviéndose. «Mi ubicación» vuelve a seguirlo.
- Al moverse, la búsqueda, la cantidad y los minutos se rehacen **desde donde está ahora**, y el punto de partida automático se actualiza. Si eligió un punto de partida a mano, ese no se toca.

| Quién | Hoy | Debe ser |
|---|---|---|
| Pasajero | GPS cada 8 s o 15 m (`_startPassengerMapFollow`). Guarda `current` y mueve la cámara, pero no actualiza `pickup` | Igual, y además actualizar `pickup` mientras `_pickupFromGps` sea verdadero |
| Búsqueda de cercanos | Usa `pickup` antes que `current`: si el pasajero caminó, sigue buscando desde donde abrió la app | Buscar desde la posición actual; repetir al moverse 30 m o cada 5 s |
| Conductor libre en línea | GPS cada **20 s**, precisión media (`driverHeartbeat`), para cuidar la batería | En movimiento, cada 5 s o 15 m con precisión alta; quieto, se mantiene el latido de 20 s |
| Conductor con viaje | Fuera de esta tarjeta: no aparece en «Cerca de ti» | Sin cambios |

Sin el cambio del conductor libre, consultar más seguido no sirve: la posición guardada seguiría teniendo hasta 20 segundos. Gasta algo más de batería, así que se mide en un teléfono antes de publicarlo. Con la app en segundo plano o sin permiso no se rastrea al pasajero, y su ubicación no se muestra a ningún conductor antes de pedir.

**Cómo se conecta (ya existe en la app)**

- Conductores: `nearbyOnlineDriverMarkers` → `nearby_online_driver_markers`. Devuelve solo aprobados, en línea (no los ocupados en un viaje), con GPS de hace menos de 3 minutos, de la misma zona y del mismo entorno (Prueba o Producción), hasta 16. El radio sale de `max_driver_request_radius_km`. No hace falta tocar la base.
- Mapa: el mismo de `ExpressMapProvider` (Mapbox), centrado en la persona, sin gestos dentro de la tarjeta para no trabar el desplazamiento del inicio.

**Qué falta**

1. La tarjeta en el nuevo inicio.
2. **Refresco:** hoy el inicio consulta cada 15 segundos. Bajar a 5 segundos solo mientras el mapa está a la vista (inicio o «Fija tu destino»), y parar con la app en segundo plano. Entre una consulta y otra el vehículo se desliza, no salta. Para poder deslizarlo hace falta emparejar cada vehículo con el de la consulta anterior por cercanía, porque la función no entrega identificadores (es a propósito, por privacidad).
3. **Minutos:** para el más cercano, tiempo de ruta de Mapbox; se recalcula solo si cambia el más cercano o se movió más de 200 m. Si la ruta falla, distancia a 22 km/h, como `courierEtaMinutes`. Nunca menos de 1 minuto.
4. Si una consulta falla, se conserva la última lista hasta 25 segundos (`_nearbyDriversStaleGrace`); después no se muestra un número viejo.
5. **Precisión: hecho.** La posición se entrega con 4 decimales (unos 11 m; antes 110 m) desde la migración `20261221230000_conductores_cerca_precision_11m` (D23).

### 4.28 Cupones y beneficios (capturas `33` a `33d`)

Fuente en la maqueta: `generador/beneficios.py`. En la app reemplaza a `lib/benefits_page.dart`, solo para el pasajero. Se abre desde Perfil → «Cupones y beneficios». De arriba hacia abajo:

1. **Viaje gratis** (`33-beneficios`): tarjeta `#0B3E91` con «Te faltan 2 viajes para uno gratis», una casilla por viaje y el regalo al final. Con el premio ganado (`33c-beneficios-gratis`): «¡Tu próximo viaje es gratis!» y «Usar mi viaje gratis». Datos: `benefit_loyalty_progress_v1` (`threshold`, `progress`, `remaining`, `free_trip_cap`, `ends_at`, `coupon_available`). La cantidad de casillas sale de `threshold`; con más de 6, usar una barra. Sin programa activo en la zona, no se muestra.
2. **Tus cupones**: un boleto por cupón, con el descuento en grande, dónde vale, cuándo vence (en naranja si vence hoy o mañana) y «Usar». Junta los de viaje (`my_benefits_overview.coupons`) y los de comida (`deliveryMyCoupons`). Los programas para todos (por ejemplo, primer viaje) solo aparecen si esa persona los puede usar.
3. **Detalle** (`33a-beneficios-detalle`): al tocar el boleto; descuento, dónde vale, fecha, código con «Copiar» y el botón para usarlo.
4. **Usar**: en viajes abre «Fija tu destino» con el cupón ya puesto y el precio fijo elegido; en comida abre los restaurantes.
5. **¿Tienes un código?**: escribir y «Agregar» (`claim_gift_coupon_v1`; si no es un regalo, los de comida con `deliverySaveCoupon`). El error sale debajo del campo, con el mensaje del servidor.
6. **Cómo funcionan**: tres líneas.
7. **Cupones usados** (`33b-beneficios-abajo`): cerrado al entrar; nombre, fecha y cuánto ahorró (`history`). El servidor hoy no manda el nombre del cupón: hay que agregarlo.
8. **Vacío** (`33d-beneficios-vacio`) y **error**, con «Reintentar».

Los botones «Simular» no pasan a la app.

**Hecho (2026-12-22):** `lib/passenger_benefits_page.dart`, datos de `passenger_benefits_v1` (migración `20261222233000`, que ya manda el nombre del cupón).

### 4.29 Esqueletos de carga (capturas `34` a `34f`)

**Pedido del propietario (2026-12-22):** donde se carga información no se muestra un círculo que gira, sino formas grises con la forma del contenido que va a llegar. En la app: `ExpressSkeleton` (`lib/design/express_skeleton.dart`); en la maqueta: `generador/esqueletos.py`.

- **Aspecto:** formas `#E5E7EB` con un brillo `#EDEFF3` que pasa cada 1,3 s; tarjetas blancas con borde `#E5E7EB` y radio 18. Con «reducir movimiento» quedan quietas. El lector de pantalla dice «Cargando».
- **Formas:** inicio, portada (Restaurante y Súper), menú del local, lista (historial, avisos, lugares, contactos), tarjetas (calificaciones, cupones, pedidos), billetera, perfil, conversación, formulario, detalle, código QR y mapa.
- **Los títulos y la barra inferior se ven desde el primer momento;** el esqueleto ocupa solo el lugar del contenido.
- **Se quedan con círculo:** los botones ocupados («Enviando…»), los contadores de tiempo, «Buscando conductor», «Esperando el pago» y las fotos o videos a pantalla completa.
- «Cargando más…» del Historial muestra dos filas de esqueleto, sin círculo.
- Una pantalla nueva que carga datos debe usar `ExpressSkeleton`; la prueba `express_skeleton_test.dart` falla si vuelve el círculo centrado.

### 4.30 Llamada con el teléfono bloqueado y en segundo plano (capturas `35` a `35f`)

La pantalla de llamada es la de la app (`lib/express_call_page.dart`). El conductor tiene los mismos estados (4k a 4n de su maqueta). En la maqueta, `generador/llamada.py`; la usan las dos.

- **Permisos al empezar el viaje (`35`, `35a`):** una sola vez, sobre la pantalla del viaje. Primero el cuadro de Android «¿Permitir que Express te envíe notificaciones?» y después la hoja «Ver las llamadas con el teléfono bloqueado», «Permite que Express encienda la pantalla para contestar sin desbloquear el teléfono.», «Permitir» y «Ahora no». Cualquier respuesta deja seguir con el viaje.
- **Entrante con el teléfono bloqueado (`35b`):** pantalla completa, con la hora y la fecha del teléfono arriba. «Rechazar» y «Contestar». Se contesta sin desbloquear y queda en «En llamada» con la hora arriba (`35d`).
- **Micrófono (`35c`):** solo la primera vez que contesta o llama, cuadro de Android «¿Permitir que Express grabe audio?» («Mientras la app está en uso», «Solo esta vez», «No permitir») antes de «En llamada». Con «No permitir» vuelve a la llamada entrante. En la maqueta se ve al contestar desde el aviso o el bloqueo; no hay pantalla de «llamando».
- **Usando otra app (`35e`):** aviso de llamada de Android arriba, con el nombre, «Te está llamando por Express», «Rechazar» y «Contestar».
- **En llamada con la app en segundo plano (`35f`):** aviso fijo con el nombre, el cronómetro y «Colgar». Tocarlo vuelve a la llamada.
- Solo Android. Los cuadros de permiso los dibuja el teléfono: su texto exacto puede cambiar según la versión. Los botones «Simular: …» son de la maqueta y no van en la app.

### 4.31 Formas de pedir (aprobado por el propietario, 2026-12-27)

**En la app (fase A):** el precio bajo lo sugerido y «Tarifa propuesta por el conductor», detrás de `ride_request_modes_enabled` (Prueba encendido, Producción apagado), y «Precio fijo» solo con motivo (sin interruptor). **«Pedir sin destino» (fase B) también está en la app**, con el mismo interruptor. Faltan aplicar las migraciones `20270103000000_formas_de_pedir` y `20270104000000_pedir_sin_destino`. Usa las pantallas, textos y lógica de hoy; lo que sigue es lo único nuevo.

- **Precio bajo lo sugerido** (paso «4f»): la fila de oferta queda como hoy (nombre del servicio y «Tú eliges tu precio»). El monto baja del sugerido (se detiene en $ 100) y al tocarlo se escribe. Donde decía «{Servicio} · mínimo $ …» dice «{Servicio} · sugerido $ …». Debajo de la fila, aviso ámbar que no bloquea: «Está por debajo de lo sugerido. Súbelo si quieres que más conductores se animen.» con «Usar $ 2.500».
- **«Tarifa propuesta por el conductor»** (pasos «4g» y «7b»): fila nueva con el nombre del servicio y ese texto, sin monto ni nada a la derecha, sin cupón, billetera ni medidor de demanda; botón «Pedir viaje», que sigue como un viaje normal: punto de partida, buscando conductor y ofertas con el precio de cada conductor. Buscando: «Buscando conductor», sin aceptar automáticamente. Ofertas y viaje: como hoy, con PIN y el precio aceptado en «Tarifa del viaje» y en el total.
- **«Precio fijo» no sale solo** (propietario, 2026-12-27): ver §4.4, punto 3.
- **En el servidor:** `pricing_mode = driver_offer`, `proposed_fare` nulo hasta que se acepta una oferta; sin cupón, billetera, envío ni adicional por lluvia.
- **«Pedir sin destino»** (pasos «Sin destino 1» a «6»): botón bajo «¿A dónde vas?». La pantalla «Confirma el punto de partida» del viaje normal, con sus puntos de la calle (`PickupConfirmationPage`), más el carrusel de servicios, «Destino y precio: los acuerdas con el conductor. Le pagas directo.» y «Pedir ahora». La búsqueda, la tarjeta del viaje (Chat, Llamar, Compartir, SOS) y el fin son los de hoy, sin PIN, tarifa, QR de pago, ruta ni destino; en la tarjeta, «Ya están conectados. Acuerden el destino y el precio.»; al final, «Viaje finalizado». El conductor finaliza al recoger o al llegar.

## Efectos de movimiento (maqueta, 2026-12-26)

**Aprobación del propietario pendiente; no está en la app.** Código de la maqueta: `generador/efectos.py`. No cambian colores, tarjetas, textos, tamaños ni el flujo: al terminar, cada pantalla queda igual que sin efectos. Solo se anima `transform`, `opacity` y `stroke-dashoffset` (y el radio de las esquinas de la foto que vuela). Ningún efecto bloquea toques.

| Efecto | Qué hace | Duración y curva | Archivo de la app |
|---|---|---|---|
| La foto crece | Al tocar un local en la portada (tarjeta o anuncio), su foto crece desde su sitio hasta la portada del local; las esquinas pasan de redondeadas a rectas. El resto del local entra después, con opacidad y 12 px de subida, escalonado 40 ms. Entrando así no se muestra el esqueleto de carga del local. | Foto 380 ms, `cubic-bezier(.2,.8,.2,1)`; resto desde 300 ms; total menor de 700 ms | `lib/market_service_home.dart` → `lib/market_store_page.dart` |
| Vuelta | Con la flecha, la foto regresa a su tarjeta si sigue a la vista; si no, un fundido. En la maqueta la portada vuelve arriba del todo; en la app conserva su posición. | 300 ms (fundido 250 ms) | Los mismos |
| El producto vuela | Al agregar de verdad («+» de la tienda del súper o «Agregar» de la hoja del producto), una miniatura redonda de 44 px va en arco hasta «Ver carrito». El carrito cambia al instante; al llegar la miniatura, la barra late y la cifra rueda de la anterior a la nueva. La barra sube suave la primera vez. Sin la opción obligatoria no vuela; quitar tampoco. | Vuelo 520 ms; latido 1→1.06→1 en 180 ms; cifra 350 ms; subida 260 ms | `lib/market_store_page.dart`, `lib/express_delivery_v2_page.dart` |
| La ruta se dibuja | Solo al abrir el seguimiento: la línea se traza, el pin de la casa aparece con un rebote, el repartidor aparece con fundido y las etapas se marcan una tras otra. Al avanzar de paso solo se anima la etapa nueva y el repartidor se desliza. | Línea 900 ms; pin 320 ms desde 820 ms; repartidor 350 ms desde 500 ms; etapas cada 90 ms; deslizamiento 600 ms | `lib/tracked_market_order.dart` |

**Accesibilidad:** con «reducir movimiento» (`prefers-reduced-motion: reduce` en la web; `MediaQuery.disableAnimations` en la app) todo aparece directo, sin animar.

## 5. Decisiones pendientes (preguntar antes de implementar)

- **D1 – Letra.** La maqueta usa Inter en el inicio y el mapa, y Roboto en el resto; la app usa la letra del sistema. ¿Se agrega Inter o todo queda con la del sistema?
- **D2 – Barra inferior.** La maqueta muestra siempre Inicio / Billetera / Historial / Perfil. En la app, esos accesos hoy reemplazan a la barra de servicios solo cuando hay un único servicio activo (`passenger_service_bar.dart`). ¿Cuál regla queda?
- **D3 – Horarios al programar.** La maqueta muestra botones de horas («Hoy 18:00»…). La app usa selectores de fecha y hora. ¿Botones fijos, selectores, o botones más «Otra hora»?
- **D4 – Carrusel.** La app hoy agrupa por vehículo (pestañas Moto / Auto / Motocar / Carga, con los niveles como filas). La maqueta tiene un recuadro por servicio. ¿Se cambia a un recuadro por servicio?
- **D5 – Inventario del viaje.** Hay elementos de la app que la maqueta no muestra: lluvia, desglose de cupón y billetera, emergencia, modo QR, identidad de socio («SOCIOS»/«Pertenece a…»), foto del vehículo y botón de candado. ¿Cuáles se quedan?
- **D6 – Conductor Moto Express / Plus.** ¿El conductor elige al conectarse o en cada oferta?
- **D7 – Nombre «Mototaxi».** La maqueta llama «Mototaxi» al servicio del pasajero (sin la fila Moto Plus). Para cambiarlo en la app hace falta una migración nueva para el nombre y cambiar los textos fijos.
- **D8 – Perfil.** Qué se queda, qué se quita y qué cambia del inventario de 4.13 (los colores ya pasaron a la paleta única).
- **D9 – Historial único.** ¿Hace falta algún filtro por estado (solo cancelados)?
- **D10 – Billetera.** Qué se queda, qué se quita y qué cambia del inventario de 4.15.
- **D11 – Puntos de recogida.** Resuelto (2026-12-22): si no hay calles cerca, el punto se pone a mano. Pendiente: ¿El panel podrá agregar, mover o quitar puntos (terminal, hospital, mall)? ¿El destino también usa puntos fijos? Al ser un cambio grande, ¿lleva interruptor por zona?
- **D12 – Precio y punto de partida.** El precio se ve antes de elegir el punto exacto, que puede moverse hasta 200 m. ¿Se mantiene el precio mostrado (sugerido) o se recalcula?
- **D13 – Envíos.** (a) En la app hay que elegir el vehículo; la maqueta entra con Moto ya elegida. (b) Resuelto (propietario, 2026-12-29): el remitente sale ya escrito con el nombre y teléfono de la cuenta, se puede cambiar, y el destinatario sigue vacío. (c) ¿Pedir un código al destinatario para confirmar la entrega? Hoy los envíos no tienen PIN. (d) ¿Qué métodos de pago admite un envío y puede pagar el destinatario?
- **D14 – Pedidos.** (a) Resuelto (propietario, 2026-12-24): el cliente cancela hasta que el local lo acepte, salvo pedido ya pagado. (b) Al agregar de otro local el carrito se vacía sin avisar: ¿se pregunta antes (sugerido)? (c) Un cupón que no sirve no muestra ningún aviso: ¿se agrega (sugerido)? (d) Resuelto (2026-12-24): la compra mínima impide pedir.

- **D15 – Avisos, soporte y calificaciones.** (a) Resuelto: Avisos es solo para lo que envía Express; las notificaciones de viajes y pedidos no se guardan ahí. (b) ¿El pasajero ve su nota en el Perfil (sugerido)? (c) ¿El chat abierto desde un viaje le dice a soporte de qué viaje se trata (sugerido)? Hoy no lo dice. (d) ¿Se avisa cuando soporte responde, con un contador? (e) Resuelto (2026-12-24): se pueden cambiar y borrar.
- **D16 – Lugares guardados.** ¿Se agregan «Cambiar nombre» y «Cambiar ubicación» (sugerido)?
- **D17 – Editar perfil.** Resuelto (propietario, 2026-12-21): errores dentro de la ventana, «Perfil actualizado», guardar el nombre aunque se cierre la verificación, y foto del pasajero solo con la cámara y con verificación de persona real. Desde el 2026-12-22 se compara con la anterior (4.21).
- **D18 – Métodos de pago.** Resuelto (propietario, 2026-12-21): saldo en Billetera Express, botón «Reintentar» y sin la etiqueta «Preferido / Seleccionar» (4.15).
- **D19 – Cuenta.** (a) Resuelto (propietario, 2026-12-24): se pregunta antes de cerrar sesión. (b) Iquique: ¿activar un servicio para conductores o cerrar el registro ahí hasta que lo haya (hoy se quedan trabados en el paso 1)?
- **D20 – Navidad y arranque.** (a) Animación de arranque: resuelto, «Logo que se dibuja». (b) Ícono: resuelto, C. (c) ¿Desde y hasta qué fecha se ven los dibujos navideños?
- **D21 – Registro de conductor.** (a) Rediseño aprobado el 2026-12-27. (b) Bolivia no pide licencia de conducir: ¿es a propósito? (c) «Vehículo y documentos»: rediseñado, ver 4.26.
- **D23 – Precisión en «Cerca de ti»: DECIDIDO (2026-12-21).** De unos 110 m a unos 11 m. Ya aplicado en la base.
- **D22 – Correcciones y foto única.** (a) ¿Se aprueba 4.26? (b) A los 11 conductores que tienen dos fotos con contenido distinto, ¿se les deja la de perfil o la facial? (c) **Decidido (2026-12-21):** editar el vehículo no manda a revisión ni saca de línea; solo carné, licencia y foto de perfil. Migración `20261221233000_editar_vehiculo_sin_revision`. Verificar vehículos queda para más adelante.

## 6. Lista de verificación final (todas deben quedar ✅)

Para cada pantalla de la sección 4:

- [ ] Se hizo el inventario y el propietario decidió qué queda.
- [ ] Todos los textos son idénticos (mayúsculas, tildes, signos y «·»).
- [ ] Colores, tamaños, radios y orden iguales a la captura.
- [ ] Todo lo que se toca hace lo que dice este documento (incluidos cerrar hojas tocando fuera, el handle y deslizar).
- [ ] No quedó nada de la sección 1 (los «Simular…» ni los datos de ejemplo).
- [ ] Probado en web (cuenta de Prueba) y, cuando haya build, en teléfono real.
- [ ] En «Fija tu destino» el mapa se arrastra.
- [ ] Captura de la app al lado de la captura de la maqueta, entregada al propietario.

## 7. Cómo se mantiene este documento

Cada cambio de la maqueta se guarda en el repo con:

1. `generador/proto.py`;
2. `proyecto/Prototipo.dc.html`;
3. la captura nueva o cambiada en `capturas/`;
4. la actualización de este documento.

Todo va en el mismo PR. Si la maqueta y este documento no coinciden, manda la maqueta y se corrige el documento.

## Conductor lejos (3 km o más) y suspensión por cancelar (2026-12-30)

Aprobado por el propietario. Pasos «Lejos 1 a 4» de la maqueta (`generador/lejos.py`). En la app: `lib/far_driver_dialogs.dart`. Interruptor `far_driver_warning_enabled` (Prueba encendido, Producción apagado); sin él o a menos de 3 km no cambia nada.

1. **Al tocar Aceptar:** «Este conductor está lejos», km y minutos aproximados (3,3 + 2 × km, redondeado), «¿Puedes esperarlo?» y «Si lo aceptas y después cancelas por la espera, tu cuenta se suspende por 1 día.» Botones «Buscar otro conductor» (rechaza la oferta) y «Sí, lo espero». Si la oferta vence, se cierra sola.
2. **Al cancelar** (antes del motivo y el cobro): «¿Cancelar el viaje?», «Seguir esperando» y «Cancelar de todos modos». Solo sale si cancelar suspende.
3. **Suspendido 1 día** (primera y segunda vez en 30 días): en lugar del inicio, con «Podrás volver a pedir: Hoy/Mañana a las HH:MM», «Escribir a soporte» y «Cerrar sesión».
4. **Tercera vez:** igual, sin fecha: un administrador revisa la cuenta.

La barra inferior sigue visible (desde Perfil se puede pasar a modo conductor) y con un viaje, envío o pedido abierto la pantalla no lo tapa. La regla la decide el servidor: aceptación guardada, viaje asignado o en camino, dentro de los minutos avisados más 3 y conductor avanzando.

## Panamá: mandado (2026-12-31)

En Panamá el pasajero lee «mandado» donde en el resto lee «envío». Manda la moneda del viaje (USD = Panamá; CLP y BOB, no) y, sin viaje, el país de la zona que se está viendo. No cambian las pantallas del conductor ni del comercio, ni el «envío» (costo de reparto) de Restaurante y Súper.

| Resto | Panamá |
|---|---|
| Envíos / Envío | Mandados / Mandado |
| ¿A dónde enviamos? | ¿A dónde lo llevamos? |
| Antes de enviar tu paquete | Antes de hacer tu mandado |
| Qué puedes enviar | Qué puedes mandar |
| Está prohibido enviar | Está prohibido mandar |
| Solicitar envío / Planifica tu envío / Cancelar envío | Solicitar mandado / Planifica tu mandado / Cancelar mandado |
| Chat, mapa, detalles, código, total y «Repetir» del envío | lo mismo, «del mandado» / «Repetir mandado» |
| Gracias por enviar con Express | Gracias por pedir tu mandado en Express |

## Pegar código o coordenadas (2026-12-31)

Los buscadores de dirección reconocen un texto pegado y muestran un único resultado, con la dirección de ese punto o, si no se conoce, el texto pegado. El campo se ve igual.

- Plus Code completo («66WV9HRF+P9») o corto («9HRF+P9 David»), este último completado con el punto que se está viendo.
- Coordenadas («8.391813, -82.426563»), con al menos 3 decimales.
- Enlaces largos de Google Maps; los cortos no.
- En «Planifica tu viaje», si el punto cae fuera de la zona: «Ese punto está fuera de la zona de servicio.».
