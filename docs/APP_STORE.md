# Ficha de Express en la App Store: lo que falta

Consultado en App Store Connect el 2027-01-01 con el workflow «Estado de TestFlight» (solo lectura; dice si cada dato está, no su contenido).

| Dato | Estado |
|---|---|
| Build | 1.6.33 (224) procesado y en prueba interna. Sin elegir en la ficha |
| Número de la ficha | Dice 1.0; tiene que ser el del build, 1.6.33 |
| Descripción, subtítulo, soporte, privacidad, categoría, precio | Están |
| Capturas de iPhone | Faltan |
| Palabras clave, copyright | Faltan |
| Países | Faltan |
| Clasificación por edad | 3 respuestas vacías |
| Contacto, cuenta de prueba y notas para la revisión | Faltan |
| Etiquetas de privacidad (qué datos usa la app) | La consulta no las ve: revisarlas a mano |

La clave de la cuenta de prueba se escribe solo en App Store Connect, nunca en este repositorio.

## Antes de enviarla

1. **Entrar sin dar la ubicación.** `lib/startup_permission_gate.dart` no deja pasar a quien niega el permiso. Apple suele rechazarlo (guía 5.1.1): tiene que poder entrar y escribir su dirección.
2. **Revisor en Estados Unidos.** Comprobar con una cuenta de Prueba qué se ve con la ubicación fuera de Trinidad e Iquique. Si no puede pedir, Apple no puede revisar.
3. **Probar la 224 en un iPhone:** título y buscador al cargar el mapa, moto y ruta al mover el mapa, llamada con la app cerrada, y ubicación del conductor al cambiar de app.
4. **Planes de conductor pagados por QR:** riesgo por la guía 3.1.1 (compras dentro de la app). Se explica en las notas.
5. **Borrar también las fotos al eliminar la cuenta.** `delete_my_account` borra los datos, pero no los archivos de `passenger-verification`, `driver-onboarding`, `passenger-profile`, `driver-payment-qr` y `withdrawal-qr`.

## Etiquetas de privacidad

Todas para «Funcionalidad de la app», vinculadas al usuario y sin rastreo.

- **Express:** nombre, correo, teléfono, dirección física, contactos (SOS), ubicación precisa y aproximada, fotos, mensajes y soporte, información de pago (QR del conductor), otra información financiera (billetera), historial de compras, información confidencial (rostro), ID de usuario, ID del dispositivo, datos de fallos, otros tipos de datos (carnet).
- **Express Aliados:** nombre, correo, teléfono, dirección física, ubicación precisa, fotos, mensajes y soporte, información de pago (cuentas y QR), otra información financiera (cobros), historial de compras (pedidos), ID de usuario, ID del dispositivo, otros tipos de datos (documento del titular).

Con la próxima versión de iPhone, poner lo mismo en `PrivacyInfo.xcprivacy` de las dos apps.

## Textos propuestos

- **Palabras clave (máximo 100):** `viajes,mototaxi,taxi,moto,envíos,delivery,restaurante,pedidos,conductor,Trinidad,Bolivia`
- **Notas para la revisión:**

> Express conecta pasajeros con conductores de moto y auto, y permite pedir envíos. Opera en ciudades concretas de Bolivia, Chile y Panamá. La cuenta de prueba trabaja con datos de prueba, separados de los clientes; pagar en efectivo.
>
> Background location: a driver shares location only while online or during a trip, so the passenger can see the driver arriving. iOS shows its location indicator. It stops when the driver goes offline.
>
> Payments: passengers pay for real-world transport and delivery. The driver plan gives access to real-world ride requests; it does not unlock digital content.
>
> Account deletion is available inside the app.
