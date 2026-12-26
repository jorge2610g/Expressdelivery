# Encargo: ofertado y precio fijo (dos formas de trabajar del conductor)

Pedido por el propietario el 2026-12-26. Este documento es para la sesión que lo programa. Otra sesión lo revisará al final con la lista de la sección 9.

**Estado:** programado el 2026-12-26. Encendido en Prueba y apagado en Producción. Avance y lo no probado, en la sección 8.

## Cambio del 2026-12-26: plan sin comisión o precio fijo con deuda

**Reemplaza al prepago** descrito más abajo (saldo previo, mínimo de Bs 5 y comisión con los dos modos). Lo demás de este documento sigue como referencia. Todo sigue detrás de `driver_work_modes_enabled`.

| | Sin plan vigente | Con plan vigente |
|---|---|---|
| Recibe | Solo precio fijo, encendido solo, sin poder apagarlo | Elige ofertado, precio fijo o los dos (sin elección guardada: los dos) |
| Comisión | % por viaje (10) | Ninguna, tampoco en precio fijo |
| Saldo | Puede deber hasta el límite (Bs 10 / CLP 1400) | No hace falta |
| Cupones, adicionales, retos | Sí | Sí, solo en viajes de precio fijo |

- «En pausa» (sin plan): saldo libre + límite menor que la comisión mínima posible de la ciudad. Un viaje nunca pasa del límite y uno en curso no se corta.
- La comisión se acuerda al aceptar. La elección guardada se conserva si el plan vence.
- El panel cambia: porcentaje, límite de deuda (`debt_limit`) y comisión de envíos.
- Migración `20261231235000_plan_sin_comision_o_deuda`, aplicada (registrada como `20261226051651`). Pantallas 13a a 13j de la maqueta del conductor.

## 1. Antes de empezar

1. Leer `CLAUDE.md`, `docs/START_HERE.md` y `docs/ESTADO_ACTUAL.md`. En el panel, `Adminexpress/CLAUDE.md`. Mandan sobre este documento.
2. Mirar las maquetas, que son la guía de las pantallas:
   - Conductor: pantallas **13a a 13j**, en `docs/maquetas/flujo-conductor/` (sección «Pantalla 13» de su `LEEME.md`, capturas `13*.png`).
   - Panel: pantallas **R42, R43 y R44**, en `Adminexpress/docs/maquetas/flujo-panel/`.
3. Hacer `git fetch` y partir de `main`: hay varias sesiones trabajando.
4. Los fragmentos de base de datos de abajo se leyeron el 2026-12-26. Volver a leer cada función con `pg_get_functiondef` justo antes de cambiarla.

## 2. Reglas del propietario

| | Ofertado | Precio fijo |
|---|---|---|
| Qué paga el conductor | Su plan, como hoy | Comisión por viaje terminado, sin plan |
| Saldo | No hace falta | Prepago: recarga antes y de ahí se descuenta |
| Cupones, adicionales por barrio y por demanda, retos y demás beneficios | **Ninguno** | Sí |

- El conductor enciende uno o los dos, como con «Métodos de cobro». Al menos uno. **Nadie está obligado al precio fijo:** son dos opciones de trabajo.
- Con los dos: plan para los ofertados y comisión solo en los fijos. Si vence el plan, siguen los fijos. Si se acaba el saldo, siguen los ofertados.
- Con saldo bajo el mínimo, precio fijo queda **«En pausa»**: el interruptor sigue encendido y vuelve solo al recargar. Nunca se corta un viaje en curso.
- El cupón: si el viaje vale Bs 7 y el pasajero paga Bs 5, el conductor ve «Viaje Bs 7 · El pasajero te paga Bs 5 · Express te pone Bs 2». No se le llama «adicional» ni «extra», porque es parte de los Bs 7. Los adicionales por barrio sí, en su propia línea.

### Valores propuestos (el propietario no los objetó; se cambian en el panel)

- Comisión 10 % (de 0 a 30) sobre el **valor completo** del viaje, con la parte que pone el cupón. No se cobra sobre el adicional por barrio.
- Saldo mínimo Bs 5 y aviso de saldo bajo Bs 10. En Iquique, CLP 700 y CLP 1.400.
- Nunca queda debiendo: un viaje fijo solo se ofrece si el saldo libre cubre el mínimo **y** la comisión de ese viaje.
- **Envíos y pedidos de restaurante: igual que hoy.** Sin comisión y con las mismas condiciones de plan, aunque sean de precio fijo. El ajuste «Envíos con comisión» de R42 queda apagado; si se programa, apagado de fábrica.

## 3. Lo que ya existe (reutilizar, no duplicar)

- `ride_requests.pricing_mode`: `fixed` u `offer`. `service_mode`: `taxi`, `parcel`…
- Métodos de cobro: `driver_profiles.accepted_payment_methods`, `set_my_driver_payment_methods`, `driver_accepts_ride_payment_v1` (patrón para el nuevo filtro). Pantalla en `lib/express_account_pages.dart`, llamada en `lib/services/express_service.dart`.
- Plan: `driver_subscription_allows_dispatch(driver)`. Página `lib/driver_subscription_page.dart`. En Trinidad el plan es obligatorio; en Iquique, solo en Prueba (propietario, 2026-12-26; `enforce_access_preview`).
- Billetera por país (`wallet_country_accounts`, `wallet_transactions`), recarga con QR VeriPagos en Bolivia y Mercado Pago en Chile, «Recargar» y tipo de movimiento `commission`: `lib/driver_wallet_part.dart`.
- El detalle del viaje y las ganancias ya muestran «Comisión Express» si es mayor que cero: `lib/driver_money_part.dart`.
- Oferta en la app y tarjeta flotante: `lib/driver_floating_offer_data.dart` (`driverCounterOfferRules`, `driverFloatingPriceCaption`).
- Cupón: `apply_benefit_coupon_fixed_price` ya impide cupones en ofertado y guarda `benefit_original_fare` y `benefit_discount_amount`.

## 4. Servidor (migraciones nuevas; nunca editar las aplicadas)

1. **Interruptor** `driver_work_modes_enabled` en `feature_switch_scoped_keys_v1()`, resuelto por ciudad y entorno en `app_runtime_config()`. Encendido en Prueba y **apagado en Producción**. Está autorizado por el propietario. Apagado = todo exactamente como hoy.
2. **Ajustes** por entorno y ciudad: comisión, saldo mínimo y aviso. RPC de leer y guardar solo para el administrador principal, con validación en el servidor y auditoría. RLS cerrada a clientes.
3. **Elección del conductor:** dos valores (ofertado, fijo) con una RPC propia que exija al menos uno y rechace cuentas inactivas o que no sean conductor. Sin elección guardada = ofertado encendido y precio fijo apagado: nadie paga comisión sin haberlo elegido.
4. **Una sola función de decisión**, por ejemplo `driver_can_take_ride_v1(driver, request)`: interruptor apagado o servicio `parcel` → la regla de hoy; ofertado → modo encendido y plan válido; fijo → modo encendido y saldo suficiente. Otra, `driver_can_work_v1(driver)`, dice si puede estar en línea.
5. Cambiar por esas funciones **todos** los sitios que hoy miran solo el plan:
   - Con pedido: `ride_dispatch_candidates`, `queued_dispatch_candidates_v1`, `available_ride_requests_for_driver`, `enforce_driver_subscription_offer` (disparador de `driver_offers`), `notify_ride_offer`.
   - Sin pedido: `enforce_driver_subscription_online`, `expire_driver_subscriptions_offline_v1` (el aviso «Tu plan acaba de vencer» solo si es la causa) y `admin_drivers_board_v1` (motivo «plan»).
   - Revisar también `fixed_dispatch_advance_v1`, `driver_accept_queued_dispatch_v1`, `notify_ride_candidates`, `available_ride_requests_for_driver_v3` y `passenger_fixed_dispatch_state_v1`.
   - `available_ride_requests_for_driver` devuelve hoy una lista vacía si no hay plan: con precio fijo eso ya no vale.
6. **Comprobar otra vez al aceptar**, con la fila del saldo bloqueada: el saldo pudo gastarse entre la oferta y la aceptación. Con varios viajes a la vez, contar las comisiones de los que siguen en curso.
7. **Guardar la comisión acordada en el viaje al asignarlo** (porcentaje y monto). Si el panel la cambia después, ese viaje cobra lo que vio el conductor.
8. **Adicionales solo en precio fijo:** en `driver_zone_extra_quote_v1`, y en lo que ve el conductor (`my_driver_zone_extras_for_requests_v1` y afines). Con el interruptor encendido, un ofertado no paga adicional. La demanda (`driver_zone_extra_demand_tick_v1`) puede seguir contando pasajeros de ambos modos; lo que cambia es el pago.
9. **Retos y referidos de conductores:** solo cuentan viajes de precio fijo cuando el interruptor está encendido. Los beneficios del pasajero no se tocan.

### Trampas del cobro (comprobadas en el código)

- `settle_wallet_payment` pone la comisión en **0** para todo viaje o envío, a propósito.
- Después corre `settle_trip_benefits_for_payment`, que vuelve a escribir `commission_percent=0, commission_amount=0`. Cobrar solo en la primera deja la billetera descontada y el recibo en cero.
- Valor completo del viaje: con `benefit_original_fare`, es `final_fare + benefit_discount_amount`; sin él (incluido el cupón del 100 %), es `final_fare`.
- `consume_benefit_driver_trip_credit` da viajes sin comisión: hoy no tienen efecto y con esto empezarán a valer. Respetarlos.
- `settle_driver_benefit_referrals` paga al que refirió un porcentaje de `commission_amount`: hoy es 0 y con esto empezaría a pagar. Se ejecuta con el monto que haya en ese momento; decidirlo y probarlo.
- El cobro debe ser **único por viaje** (referencia única o índice), aunque el pago se reintente o cambie de estado. Con pago por billetera, mixto, efectivo y QR del conductor.
- En Producción, cada movimiento lleva también `mirror_legacy_wallet_delta`.
- Retiros: igual que hoy. Lo que Express pone por el cupón se puede retirar; las recargas y los adicionales, no. `driver_withdrawable_v1` y `driver_zone_extra_unspent_v1`: comprobar que la comisión no vuelva retirable una recarga ni un adicional.
- Primero se acredita el cupón y el adicional, y después se cobra la comisión.

## 5. App del conductor (Expressdelivery)

Pantallas 13a a 13j, con las piezas del diseño actual, en claro, oscuro, letra grande y 360 px. Con el interruptor apagado, **nada de esto aparece** (regla 6 de `CLAUDE.md`).

- Después de recargar, el modo vuelve solo, sin cerrar la app.
- En la oferta (13g): «Comisión Bs 0,70 · Te quedan Bs 7,30», con el adicional ya sumado. Los planes de la maqueta son de ejemplo; en la app salen los reales y se pagan como hoy.
- Los montos de la oferta salen del servidor; la app no calcula la comisión por su cuenta.
- Cambiar la ayuda de `express_account_pages.dart` (~3150), que habla de la comisión.
- Mapa y tarjetas de adicionales: quitar «y ofertados» cuando el interruptor esté encendido.
- Es también web: probarlo con una cuenta de Prueba.

## 6. Panel (Adminexpress)

R42 a R44, con el patrón de «Adicionales» (`lib/admin_pricing_extras.dart` y su prueba). R42: interruptor con confirmación en Producción, ajustes, ejemplo que se recalcula y planes. R43: cuántos eligieron cada modo, con lista. R44: bloque de solo lectura en la ficha del conductor.

## 7. Orden y límites

1. Servidor, con pruebas de contrato y una prueba en la base que se deshace al final (`begin … rollback`) con cuentas de **Prueba**.
2. App del conductor. 3. Panel. 4. Maquetas: quitar «propuesta» de lo que quede igual. 5. Documentación.

- Un PR por parte. Pruebas en verde, unir y comprobar `version.json`. El panel necesita `[deploy-admin-central]` en el título al unir.
- **No** encender el interruptor en Producción, ni generar APK, ni enviar avisos, ni publicar en Play sin orden literal del propietario.
- No usar cuentas, dinero ni datos de Producción para probar.
- No tocar planes ni sus precios, tarifas, cupones existentes, la lluvia, ni los adicionales de Trinidad (están apagados).
- No escribir claves en el repositorio: es público.
- Agentes: solo `programador` y `explorador`. Nunca `git stash`. Todo en español.
- Si algo contradice estas reglas o falta una decisión de dinero, preguntar al propietario en vez de suponer.

**Para encenderlo en Producción (decide el propietario):** las apps instaladas que no tengan la pantalla nueva no pueden elegir precio fijo, así que se quedarían sin esos viajes. Antes hace falta una versión nueva en Play y que los conductores hayan elegido y recargado; si no, los pasajeros de precio fijo se quedan sin conductores.

## 8. Avance (lo llena la sesión que programa)

- [x] Servidor: interruptor, ajustes y elección — PR: #1225
- [x] Servidor: quién recibe cada viaje — PR: #1225
- [x] Servidor: cobro de la comisión y beneficios — PR: #1225 (dos ajustes en #1226)
- [x] App del conductor — PR: #1226
- [x] Panel — PR: Adminexpress #410
- [x] Maquetas y documentación — PR: #1227 y Adminexpress #410

Migraciones: `20261231180000_ofertado_y_precio_fijo` (registrada como `20261226022647`), `20261231190000_ofertado_precio_fijo_ajustes` (registrada como `20261226024646`) y `20261231200000_ofertado_precio_fijo_plan_en_lista` (registrada como `20261226025726`; lista del panel con el plan).

**Probado en el servidor**, con cuentas de Prueba y deshaciendo todo al final: apagado, igual que antes; efectivo, QR, billetera, mixto (parcial y completo); cupón fijo, en porcentaje y del 100 %; adicional; comisión de 0 %; pago repetido; cancelación; saldo insuficiente; viaje encadenado; viaje programado (reservar, liberar, activar y cobrar); cambio de comisión con el viaje ya asignado; permisos. La billetera completa con cupón la rechaza una regla que ya existía (el cupón solo va con efectivo o QR).

**No probado:**

- En teléfono: nada. Tampoco con una sesión real en la web ni en el panel; las pantallas se compararon con la maqueta en imágenes sacadas de las pruebas (13b, 13c, 13e, 13g y 13i).
- Recarga real con QR y el encendido solo al entrar el dinero. En Prueba la recarga es simulada desde #1229 (el saldo entra al momento, sin cobro).
- Dos aceptaciones en el mismo instante desde dos teléfonos (sí el viaje encadenado, que reserva las dos comisiones).
- «Envíos con comisión» encendido, y un envío completo con el interruptor encendido: solo la regla que los deja fuera.

**Pendiente:** subir las maquetas del conductor y del panel a sus artefactos (la sesión no tenía acceso a ellos); en los repositorios ya están al día.

**Diferencias con la maqueta:** decimales con punto, como toda la app; la billetera (13j) conserva sus totales y su fila del plan; la tarjeta flotante de Android usa líneas de texto; «Viaje terminado» sale después de calificar y solo con comisión. El encendido solo tras recargar se recuerda 24 horas en ese teléfono.

**Decisiones de dinero para el propietario:**

1. Resuelto (propietario, 2026-12-26; #1230): con un cupón de más del 50 %, Express acredita al conductor el cupón completo. Antes lo limitaba a lo que pagaba el pasajero.
2. Los referidos de conductores que pagan un «% de la comisión» usan la comisión realmente cobrada: con esto encendido, solo cuentan los viajes de precio fijo. Hoy ningún programa activo lo usa.

## 9. Revisión final (se comprueba cada punto)

1. Interruptor apagado: todo igual que hoy, en servidor, app y panel. Sin textos nuevos a la vista.
2. Solo ofertado, con plan: recibe ofertados y ningún fijo; sin adicional, reto ni comisión.
3. Solo fijo, sin plan y con saldo: se conecta, recibe fijos y ningún ofertado.
4. Los dos: vence el plan → siguen los fijos; se acaba el saldo → siguen los ofertados; las dos cosas → queda fuera de línea con el motivo correcto.
5. Viaje de Bs 7 con cupón de Bs 2 y adicional de Bs 1: efectivo 5, billetera + 2 + 1 − 0,70, y el recibo dice «Te queda Bs 7,30». Repetido con QR, billetera y pago mixto.
6. Cupón del 100 %, viaje sin cupón y comisión de 0 %.
7. Pago reintentado: una sola comisión. Viaje cancelado: ninguna.
8. Saldo justo: no se ofrece un viaje cuya comisión no cubre. Dos viajes a la vez no dejan saldo negativo.
9. Cambiar la comisión en el panel no cambia un viaje ya asignado.
10. Envíos y pedidos de restaurante, idénticos a hoy.
11. Un conductor no puede cambiar la elección de otro, ni la comisión, ni leer los ajustes de administración. Prueba y Producción no se mezclan.
12. Las pantallas coinciden con 13a a 13j y R42 a R44.
