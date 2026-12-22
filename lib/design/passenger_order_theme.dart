import 'package:flutter/material.dart';

import 'passenger_palette.dart';

/// Tema de las pantallas del pago con QR del pedido: azul de marca en los
/// botones y fondo de la paleta (también en modo oscuro).
class PassengerOrderTheme extends StatelessWidget {
  final Widget child;

  const PassengerOrderTheme({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final surface = PassengerPalette.surface(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(14),
    );
    return Theme(
      data: base.copyWith(
        scaffoldBackgroundColor: surface,
        colorScheme: base.colorScheme.copyWith(
          primary: PassengerPalette.accent(context),
          surface: surface,
          onSurface: PassengerPalette.text(context),
          onSurfaceVariant: PassengerPalette.muted(context),
          outlineVariant: PassengerPalette.border(context),
          error: PassengerPalette.red,
        ),
        appBarTheme: base.appBarTheme.copyWith(
          backgroundColor: surface,
          foregroundColor: PassengerPalette.text(context),
          surfaceTintColor: Colors.transparent,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: PassengerPalette.blue,
            foregroundColor: Colors.white,
            shape: shape,
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: PassengerPalette.text(context),
            side: BorderSide(color: PassengerPalette.border(context)),
            shape: shape,
          ),
        ),
      ),
      child: child,
    );
  }
}
