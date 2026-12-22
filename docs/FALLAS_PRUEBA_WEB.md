# Fallas anotadas por el propietario al probar la web

Se anotan mientras prueba y se corrigen todas juntas cuando lo pida. Cada arreglo se hace también en la maqueta.

## Pasajero

1. **El descuento no dice de qué es** (2026-12-22, tarjeta de la ruta). Con «Billetera» elegida se ve «Pagarás $ 65 · −$ 1.535» y debajo «Disfruta los cupones disponibles», sin decir de dónde salen los $ 1.535.
   - Comprobado: en ese caso no era un cupón, era el saldo de la billetera (la cuenta de Prueba tiene $ 1.535).
   - Causa: `_fixedPrice` en `lib/passenger_route_card.dart` suma cupón y billetera en una sola etiqueta sin nombre. El cupón automático solo muestra «Cupón aplicado · −monto»; que es el de primer viaje lo dice un aviso de 6 segundos.
   - Propuesta: una línea por descuento con su nombre («Cupón de primer viaje −$ X», «Billetera −$ X») y con qué se paga el resto.

## Conductor

(sin anotaciones)
