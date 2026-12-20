# Traspaso 2026-12-20 — Lote de 3 correcciones (DETENIDO a pedido del propietario)

Rama: `claude/exciting-hawking-hov3hs` (Expressdelivery). Base: `origin/main` 120ee548.
Estado: **nada publicado**. Sin PR, sin migraciones aplicadas en Supabase, sin APK.
El propietario pidió las 3 correcciones juntas, «para verlo en prueba», con el flujo de agentes
(explore localiza → programador implementa → explore revisa → coordinador abre PR, espera CI,
une, aplica migraciones, comprueba `version.json`). A mitad de las correcciones de revisión dijo
«Detén todo». **Antes de seguir, confirmar con el propietario que quiere retomar.**

## Commits de la rama (en orden)

| Commit | Qué es | Estado |
|---|---|---|
| `cb0e57cb` | Corrección 1: local cerrado en vivo | Terminado y probado |
| `a2e4ba37` | Corrección 3: nuevo inicio con barra de servicios | Terminado; **revisión sin hacer** |
| `25e4c154` | WIP ajustes de revisión a la 1 | **A medias, sin revisar** (solo se arregló un `;` del test después) |
| `f2883564` | Corrección 2: el local libera el pedido | Terminado y probado |
| `86466f83` | WIP ajustes de revisión a la 2 | **A medias, sin revisar** |
| (último) | Este documento + `;` del test | — |

Estado verificado al detener: `flutter analyze` de los archivos tocados sin errores; pasan
`test/market_local_cerrado_test.dart` (6), `test/market_local_libera_pedido_test.dart` y
`test/passenger_service_bar_test.dart` (16). **No se corrió la suite completa después de los WIP.**
El worktree `/home/user/ed-liberar` (rama local `tmp/liberar-pedido`) ya está incorporado aquí; se puede borrar.

## Corrección 1 — Local cerrado en la app del cliente (sin interruptor)

Maqueta aprobada: https://claude.ai/artifact/Biq2UrEWQnSy6xGDNSqopA
- Migración `supabase/migrations/20261220020000_market_local_cerrado.sql`:
  - Parchea en vivo `marketplace_compute_quote` (patrón `pg_get_functiondef` + `regexp_replace` + `execute`):
    con `open_override = false` lanza «El local está cerrado por el momento. Puedes ver el menú, pero no recibe pedidos ahora.».
    Cubre cotizar/crear v1 y v2.
  - Parchea `marketplace_category_feed_v2` para devolver `open_override`.
  - Tabla espejo `marketplace_merchant_live` (RLS, lectura, disparador `zz_marketplace_merchant_live`, en `supabase_realtime`).
  - **Probada contra la base real con rollback** (versión de cb0e57cb): 5 locales en el espejo, Pizza Tattu cerrado → cotizar rechazado con el mensaje.
- Cliente: `lib/market_merchant_open.dart` (nuevo) y `lib/express_delivery_v2_page.dart`: tarjetas atenuadas con
  «Cerrado por el momento», cerrados al final, aviso en menú, «Agregar» → «Local cerrado», «Ir a pagar» y «Confirmar» desactivados, todo en vivo.
- Revisión (hallazgos; el WIP `25e4c154` intenta cubrirlos, **verificar cada uno**):
  1. Checkout: `widget.items.first.merchantId` en cada build, y `cart` se vacía en `_placeOrder` → StateError. Usar un campo final.
  2. `.subscribe()` sin callback: al reconectar no recarga → un local que abrió puede quedar bloqueado. Recargar en `RealtimeSubscribeStatus.subscribed`.
  3. `_load`: carrera con eventos en vivo y respuesta después de `stop()` (contador de generación).
  4. Producto/carrito/checkout sin respaldo `open_override` si el espejo no cargó.
  5. Migración: política solo `to authenticated` (sin anon) y `raise warning` en vez de `null` en el disparador.
     **Si el WIP cambió la migración, volver a probarla con rollback antes de aplicar.**

## Corrección 2 — El local libera el pedido al retirar (CON interruptor)

Maqueta aprobada: https://claude.ai/artifact/BmsgpbSehisZw5BmkY7Jkk
Interruptor por alcance `marketplace_pickup_release_enabled`: Prueba encendido, Producción apagado (lo pidió el propietario).
- Migración `supabase/migrations/20261220030000_market_local_libera_pedido.sql`:
  - Copia de `feature_switch_scoped_keys_v1()` + la clave nueva; `insert ... ('preview', true)`.
  - Columnas `marketplace_orders.released_at/released_by/release_mode`.
  - Guardia BEFORE UPDATE OF status en `delivery_requests` y `marketplace_orders`: sin liberar no pasa a `picked_up`.
  - RPC `marketplace_order_release_state_v1`, `marketplace_merchant_release_order_v1(p_mode 'paid_driver'|'cash')`,
    `marketplace_merchant_change_payment_v1(p_method 'cash'|'transfer')`; recálculo de `marketplace_order_financials`.
  - La política de `marketplace_order_live` añade al repartidor asignado.
  - **Probada contra la base real con rollback** (versión de f2883564, pedido de Prueba feaa5de6): bloquea el retiro, cambia transferencia→efectivo
    (finanzas: el repartidor le debe 7500 al local, texto «PAGA AL LOCAL CLP 7500 · COBRA AL CLIENTE CLP 10500»), libera y luego deja retirar.
- App: `MerchantReleaseCard` (`lib/marketplace_settlement_cards.dart`), `lib/marketplace_merchant_page.dart`,
  tarjeta del repartidor en `lib/video_style_home.dart`, servicio en `lib/services/express_service.dart`.
- Revisión (11 puntos; el WIP `86466f83` intenta cubrirlos, **verificar cada uno**):
  1. El repartidor registraba `_settle` antes de un retiro que el servidor puede rechazar → registrar solo si el retiro funcionó.
  2. Ocultar la tarjeta del local con `!released && !can_release`.
  3. Mantener «Ya le pagué»/«Confirmar pago al repartidor» si `can_release` es false y aún se debe.
  4. «El cliente paga en efectivo» solo con `payment_method == 'transfer'`.
  5. Aviso en los diálogos: «Úsalo solo si el cliente no transfirió o si ya le devolviste la transferencia…».
  6. Al cambiar el pago, borrar `marketplace_order_driver_checks` del pedido (ya está en la migración del WIP).
  7. Canal en vivo del repartidor con nombre único (`identityHashCode(this)`).
  8. `_load` del repartidor con contador de generación y try/catch.
  9. Doble toque en `_releaseOrder`/`_changePayment`.
  10. Mensaje neutro de la guardia: «El local todavía no libera el pedido: debe liberarlo desde su panel antes del retiro.» (ya en el WIP).
  11. Etiqueta corta del botón: «Esperando al local».
  **La migración cambió en el WIP: volver a probarla con rollback.**

## Corrección 3 — Nuevo inicio del pasajero (CON interruptor)

Maqueta aprobada: https://claude.ai/artifact/HACUFdjCZaX1LgCgVUVghf (barra flotante blanca en píldora
**Viajes · Restaurante · Envíos · Supermercado**; cada servicio muestra su pantalla actual; servicio desactivado = tachado + «Muy pronto»,
al tocar «X llega muy pronto.»; Historial/Pagos/Perfil van al botón de cuenta arriba a la derecha).
El propietario eligió **con interruptor**: `passenger_service_bar_enabled`, Prueba encendido, Producción apagado.
- Migración `supabase/migrations/20261220040000_inicio_barra_servicios.sql`: lista de claves = la de 20261219200000 +
  `marketplace_pickup_release_enabled` + `passenger_service_bar_enabled` (se aplica DESPUÉS de la 03 para no borrar su clave).
  **Sin probar contra la base.**
- `lib/passenger_service_bar.dart` (nuevo), `lib/connected_experience.dart` (`_CustomerShellState` lee `settings['passenger_service_bar_enabled']`),
  `lib/express_delivery_v2_page.dart` (`initialCategoryKey`, `embeddedInServiceBar`, `trailingAction`), `lib/video_style_home.dart` (`topRightReserve`).
- Reglas de «Muy pronto»: Viajes/Envíos si el módulo falta o `coming_soon`; Restaurante si falta `market`;
  Supermercado si falta `market` o no hay locales de categoría `markets` en la zona.
- **Revisión pendiente** (se detuvo antes de terminar). Revisar sobre todo:
  - con el interruptor apagado o null, comportamiento idéntico a antes (el `build` ahora va dentro de un `FutureBuilder`: ¿pierde estado el `IndexedStack`?);
  - viaje en curso, pedido rastreado (hoy reabre en Restaurante aunque sea de supermercado), botón atrás (en market ahora sale de la app);
  - el botón de cuenta encima de `homeTopBanner`;
  - un parpadeo de la portada antigua al primer arranque.

## Pendiente fuera de esta rama

- **Panel Adminexpress**: agregar las dos claves nuevas al grupo correspondiente de `_groups` en
  `/home/user/Adminexpress/lib/admin_feature_switches_card.dart`, como hizo #340 con
  `marketplace_courier_live_map_enabled`: `marketplace_pickup_release_enabled` en «Restaurantes» y `passenger_service_bar_enabled` en el de pasajero.
  Sin eso, los interruptores funcionan pero no se pueden encender ni apagar desde el panel.
  Ojo: `marketplace_merchant_payments_enabled` y `marketplace_fixed_dispatch_enabled` tampoco están hoy en `_groups`.

## Cómo terminar (cuando el propietario lo autorice)

1. Revisar y completar los dos WIP y la revisión de la corrección 3 (flujo: explore revisa → programador corrige).
2. `flutter analyze` y la suite completa `flutter test`.
3. Probar cada migración con rollback en `execute_sql`: pegar el SQL y al final `raise exception 'PRUEBA…'`.
   Orden: 20261220020000 → 20261220030000 → 20261220040000.
4. Ordenar los commits si se quiere (squash de los WIP), quitar «(PR pendiente)» del CHANGELOG y poner el número de PR, y actualizar `docs/ESTADO_ACTUAL.md`.
5. Abrir un solo PR a `main` (texto en español), esperar CI verde y unir.
6. Aplicar las 3 migraciones en orden con `apply_migration` y confirmar que quedan registradas.
7. Comprobar que el deploy web publicó el SHA (`https://expressviajes.online/version.json`; desde el contenedor
   suele estar bloqueado por la red, así que revisar el workflow `deploy-web.yml`).
8. PR aparte en Adminexpress con las dos claves en el panel, y desplegar el panel.
9. Avisar al propietario para probar con su **cuenta de Prueba**. No generar APK sin «genera APK» literal.
   No encender nada en Producción.

## Otras notas de la sesión

- PR #979 (código de entrega) publicado y aún sin probar por el propietario.
- PR #982 («Android 206: ofertas que encienden la pantalla bloqueada») lo unió otra sesión y no tiene línea en el CHANGELOG.
- Maquetas anteriores descartadas del inicio: https://claude.ai/artifact/VjVf3HaycjdJN3FFLDi7CL y https://claude.ai/artifact/YJgvmmRTjPmjy3SdvBCfrs.
- Flutter 3.50.3 instalado en `/home/user/fl/flutter/bin` (se pierde con el contenedor). `flutter pub get` toca `pubspec.lock`: descartar ese cambio.
