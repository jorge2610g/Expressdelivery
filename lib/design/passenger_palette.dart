import 'package:flutter/material.dart';

/// Paleta única del pasajero (docs/maquetas/flujo-pasajero/ESPECIFICACION.md,
/// sección 2). Un color que no esté aquí es un error, salvo los niveles de
/// demanda y los colores propios del mapa.
abstract final class PassengerPalette {
  static const Color blue = Color(0xFF0B57D0);
  static const Color blueDark = Color(0xFF0B3E91);
  static const Color blueLight = Color(0xFFE6EEFC);
  static const Color blueBorder = Color(0xFFA9C2F0);

  static const Color ink = Color(0xFF111827);
  static const Color inkSoft = Color(0xFF4B5563);
  static const Color gray = Color(0xFFF1F3F6);
  static const Color line = Color(0xFFE5E7EB);
  static const Color fieldLine = Color(0xFFD1D5DB);
  static const Color disabledInk = Color(0xFF6B7280);

  static const Color red = Color(0xFFD92D20);
  static const Color redLight = Color(0xFFFEF2F2);
  static const Color redBorder = Color(0xFFE8A0A0);
  static const Color green = Color(0xFF16A34A);
  static const Color greenLight = Color(0xFFECFDF3);
  static const Color greenBand = Color(0xFFDCFCE7);
  static const Color greenBorder = Color(0xFFB5E1C8);
  static const Color orange = Color(0xFFF79009);
  static const Color star = Color(0xFFF59E0B);

  /// Solo «WhatsApp sin verificar».
  static const Color amber = Color(0xFFB26A00);

  static bool isDark(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark;

  // La maqueta es clara; el tema oscuro que ya tiene la app se conserva.
  static Color surface(BuildContext context) =>
      isDark(context) ? const Color(0xFF141414) : Colors.white;
  static Color text(BuildContext context) =>
      isDark(context) ? Colors.white : ink;
  static Color muted(BuildContext context) =>
      isDark(context) ? const Color(0xFF9CA3AF) : inkSoft;
  static Color soft(BuildContext context) =>
      isDark(context) ? const Color(0xFF1E1E1E) : gray;
  static Color border(BuildContext context) =>
      isDark(context) ? const Color(0xFF303030) : line;
  static Color accent(BuildContext context) =>
      isDark(context) ? const Color(0xFF8AB4F8) : blue;
  static Color accentSoft(BuildContext context) =>
      isDark(context) ? const Color(0x331A73E8) : blueLight;
}

/// Espacio libre al final de las pantallas con la barra flotante encima.
const double passengerBarClearance = 104;

/// Espacio libre bajo el contenido para que la barra flotante no tape nada,
/// incluida la franja de gestos del teléfono.
double passengerBarInset(BuildContext context) {
  final bottom = MediaQuery.paddingOf(context).bottom + 16;
  return bottom > passengerBarClearance ? bottom : passengerBarClearance;
}
