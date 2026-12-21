# Guía de rediseño de Express tomando Uber como referencia (2026-12-21)

Fuente: grabación de la app de Uber en Iquique (95 s): inicio, buscar destino, elegir viaje, punto de partida, pago en efectivo y verificación de identidad.
Se toma de Uber **el patrón** (orden, jerarquía, cantidad de pasos). No se copian marca, ilustraciones ni textos propios de Uber.

## 1. Lo que hace Uber, pantalla por pantalla

| # | Pantalla Uber | Qué tiene |
|---|---|---|
| 1 | Inicio | Buscador «¿A dónde vas?» con botón «Más tarde» dentro. Debajo, una tarjeta con mapa pequeño: «Un conductor está a 9 min de distancia» y botón negro «Solicitar». Fila «Reserva tu primer viaje» con tarjetas de servicio (etiqueta Popular/Económico, foto del vehículo, nombre, una línea). Tarjeta de confianza («Todos los conductores son verificados»). «Completa la compra» (carrito pendiente). Fila «Para ti» de accesos redondos. Carruseles de comida, ofertas, tiendas cerca con minutos, «Más maneras de usar…». |
| 2 | Inicio al bajar | Arriba quedan fijas las pestañas por negocio (Viajes · Comida · Envíos · Tienda) y el buscador. Barra inferior flotante: Inicio · Servicios · Actividad · Cuenta. |
| 3 | Planifica tu viaje | Chips «Iniciar viaje ▾» y «Para mí ▾». Origen y destino apilados en una caja, «+» para paradas. Fila de accesos: Casa · Trabajo · Guardados. Lista de lugares sugeridos con distancia en km a la izquierda. «Buscar en otra ciudad» y «Establece la ubicación en el mapa». Teclado abierto de una vez. |
| 4 | Fija tu destino | Mapa completo con pin fijo al centro, hoja pequeña con el campo y botón «Buscar destino». |
| 5 | Elige viaje | Mapa con la ruta y etiqueta del origen/destino arriba. Hoja con aviso «Tarifas más altas de lo normal». Lista de servicios: el elegido con borde negro grueso; cada fila = foto, nombre, asientos, hora de llegada · minutos, precio a la derecha, una línea de descripción. «Mostrar más». Fila de método de pago. Botón «Elegir viaje UberX» + botón cuadrado de programar. |
| 6 | Confirma el punto de partida | Mapa con pin y globo «Inicio de viaje en …», dirección en la hoja, botón «Confirma el inicio de viaje». |
| 7 | Método de pago | Lista corta (Efectivo, Tarjeta). Al elegir efectivo: pantalla con ilustración que explica cómo se paga y «Siguiente». Aviso tipo toast «Se agregó Efectivo». |
| 8 | Verificación | Hoja «Se requiere verificación» con tres salidas: Cambia el método de pago / Verificar / Cierra. Luego carnet + selfie con texto legal. |

## 2. Principios que conviene copiar

1. **Una acción por pantalla y un solo botón negro (en Express: azul `#004AAD`) abajo.** El resto es gris claro o texto.
2. **El inicio es una lista que se desplaza**, no un mapa con panel. El mapa es una tarjeta más (la primera) y solo ocupa la pantalla cuando ya hay ruta.
3. **Tarjetas grises `#F3F3F3`, radio 12, sin sombras ni degradados**, títulos de sección en negrita 18–20 con «›» al lado si llevan a más.
4. **Elección por lista, no por controles.** Precio, hora de llegada y asientos se leen en una fila; el elegido se marca con borde grueso.
5. **Programar siempre a mano** («Más tarde» en el buscador y botón de calendario junto al botón principal).
6. **Lugares primero, teclado después:** Casa/Trabajo/recientes con distancia antes de escribir.
7. **Las verificaciones salen en una hoja con salida alternativa** (cambiar método de pago), no bloquean sin opción.
8. **Barra inferior flotante de 4 pestañas** y pestañas por negocio arriba al bajar.

## 3. Express hoy frente a Uber

Express ya tiene la base visual (Estilo v3, #1005: azul único, Inter, grises `#EEEEEE`/`#F3F3F3`, radios 8/12/16, botones de 52) y menos pantallas al pedir (#1006). Lo que falta:

| Tema | Express hoy (`lib/video_style_home.dart`) | Propuesta |
|---|---|---|
| Inicio | Mapa a pantalla completa con panel inferior plegable (`_PassengerBottomPanel`, `_HomeDestinationSearch`, `_SavedPlacesGrid`, `_LoyaltyHomeBar`) y barra de servicios (`passenger_service_bar.dart`) | Inicio desplazable: buscador con «Más tarde», tarjeta de mapa con «Conductor a N min · Pedir», fila de tarjetas de servicio de la zona, accesos «Para ti» (Viaje, Moto, Envíos, Restaurantes, Súper), banners del panel, locales cerca. |
| Navegación | Sin barra inferior; perfil en botón redondo (#986) | Barra inferior flotante: Inicio · Servicios · Actividad (historial + pedidos) · Cuenta. |
| Buscar destino | Campo dentro del panel | Pantalla «Planifica tu viaje»: origen/destino apilados, Casa/Trabajo/Guardados, recientes con km, «Fijar en el mapa». |
| Elegir servicio | `_RideServiceChooserPanel`, `_RideServiceSlots`, `_RideFareControlCard` con botones +/− de tarifa | Lista de servicios con precio y llegada en cada fila; el ajuste de tarifa (ofertas) como fila secundaria «Ofrecer otro precio», no como control principal. |
| Punto de partida | #1006 lo quitó del flujo (queda «Punto de encuentro · Cambiar») | Mantener el criterio de #1006; solo mostrar la pantalla si el GPS es impreciso o el origen está lejos de la calle. |
| Pago | Efectivo / QR / billetera en el panel | Fila «Método de pago ›» que abre lista corta; explicación de efectivo/QR una sola vez. |
| Verificación de carnet | `passenger_verification_page.dart` | Hoja con tres salidas como en Uber (cambiar pago / verificar / cerrar). |

## 4. Orden sugerido (un PR por paso, sin interruptor: son cambios de diseño)

1. Inicio desplazable + barra inferior (lo que más cambia la percepción).
2. Pantalla «Planifica tu viaje» (búsqueda de destino).
3. Lista de servicios con precio por fila y botón «Pedir <servicio>» + calendario.
4. Hoja de método de pago y hoja de verificación.

Limitación: desde esta sesión la web solo se puede ver hasta el login (Supabase y Mapbox no están permitidos en la red), así que la revisión visual de cada paso con sesión iniciada la tiene que hacer el propietario o hay que permitir esos dominios.

## 5. Los demás servicios (segundo video, 30 s)

Arriba de todo el inicio hay una cabecera fija: dirección de entrega con «▾» a la izquierda y «Carrito (N)» a la derecha. Debajo, **pestañas por servicio** con ícono (Viajes · Comida · Envíos · Tiendas); la elegida va subrayada en negro. La barra inferior (Inicio · Servicios · Actividad · Cuenta) es la misma en todas las pestañas. Cada pestaña cambia el buscador y el contenido, sin abrir otra pantalla.

| Pestaña | Qué tiene |
|---|---|
| Comida | Buscador «Buscar en …». Fila de chips de rubro (Todos · Súper · Alcohol · Hogar…). Categorías en círculos con foto (Sushi, Pizza, Pollo…). Filtros en píldoras (Para llevar · Ofertas · Menos de 30 min). «Tiendas cerca de ti» en logos redondos con minutos y «Ver todas». Secciones con «→»: productos del súper, Alcohol, «Ofertas imperdibles» de un local con su logo. Tarjeta de producto: foto, «+» para agregar, precio de oferta en rojo, precio tachado, etiqueta «-20 %», nombre y tamaño. Tarjeta de local: foto grande, nombre, corazón de favorito, costo de envío · minutos, nota y número de opiniones, «Abre a las…» si está cerrado. Botón flotante «Ver carrito (N)». |
| Envíos | Buscador «¿Entregar en…?». Título «Entrega a pedido» con una línea. Dos filas grandes: **Enviar ›** y **Recibir ›**. «Tus tareas listas rápidamente»: chips con ícono (Envía documentos · ¿Te olvidaste de algo? · Recibe suministros · Envía un regalo) que abren el envío ya rellenado. Tarjeta de beneficios con ✓ (seguimiento en tiempo real, recolección al instante o programada…). |
| Tiendas | Buscador «Buscar tiendas». Productos en oferta con precio por unidad (por litro, por metro). «Tiendas con ofertas» con etiqueta roja «1000+ artículos en descuento». Secciones por rubro (Botillerías cerca de ti). «Ver todas» abre una **lista**: logo redondo, nombre, minutos u «Abre a las …», etiqueta de oferta y corazón. |

### Express frente a esto

- Express ya tiene Restaurante y Supermercado con inicio propio (buscador, banners, categorías con foto y secciones configurables desde el panel; `lib/market_service_home.dart`) y Envíos dentro del panel del mapa (`_ParcelTwoPanels`, `_ParcelDetailsSecondPanel`).
- **Falta unirlos bajo una sola cabecera**: pestañas Viajes · Restaurantes · Súper · Envíos con la dirección y el carrito arriba, en lugar de pantallas separadas o la barra de servicios actual.
- **Restaurantes/Súper:** agregar las píldoras de filtro (Ofertas, Menos de 30 min, Para llevar), los logos redondos de «Cerca de ti» con minutos, el corazón de favorito, el precio tachado con etiqueta de descuento, el «+» sobre la foto del producto, «Abre a las…» en locales cerrados y el botón flotante «Ver carrito (N)».
- **Envíos:** cambiar el formulario de entrada por dos filas «Enviar» y «Recibir» y chips de tareas rápidas que abran el envío con el tipo y la descripción ya rellenados (los datos de remitente y destinatario actuales se piden después).
- Paso nuevo en el orden de la sección 4: **5. Cabecera con pestañas por servicio + rediseño de Envíos; 6. Detalles de tarjetas de Restaurantes y Súper.**
