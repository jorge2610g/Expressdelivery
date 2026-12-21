import 'package:flutter/material.dart';

/// Express · guía de estilo v3 (estilo Uber con el azul del logo).
///
/// Blanco, grises neutros y un solo color de marca: azul 004AAD. Sin degradados,
/// sin sombras y sin naranja. Verde (ok) y rojo (danger) solo para estados.
/// Rejilla de 4 px. Todo texto cumple contraste 4,5:1.
abstract final class ExpressColors {
  // Guía v3.
  static const blue = Color(0xFF004AAD);
  static const bluePressed = Color(0xFF003A8A);
  static const text = Color(0xFF141414);
  static const textSoft = Color(0xFF6B6B6B);
  static const control = Color(0xFFEEEEEE); // buscador, botón secundario, chips
  static const tile = Color(0xFFF3F3F3); // cuadros de servicios, tarjetas, placa
  static const surface = Color(0xFFFFFFFF);
  static const ok = Color(0xFF15803D);
  static const danger = Color(0xFFC2413B);

  // Nombres anteriores, reasignados a la guía.
  static const ground = Color(0xFFFFFFFF);
  static const mapGround = Color(0xFFF3F3F3);
  static const card = Color(0xFFF3F3F3);
  static const raised = Color(0xFFEEEEEE);
  static const border = Color(0xFFE2E2E2);
  static const borderStrong = Color(0xFFE2E2E2);

  static const blueInk = Color(0xFFF3F3F3);
  static const blueSoft = Color(0xFF003A8A);
  static const blueText = Color(0xFF004AAD);

  static const amber = Color(0xFF004AAD);
  static const amberInk = Color(0xFFF3F3F3);

  static const mint = Color(0xFF15803D);
  static const mintInk = Color(0xFFF3F3F3);
  static const mintOn = Color(0xFFFFFFFF);

  static const coral = Color(0xFFC2413B);
  static const coralInk = Color(0xFFF3F3F3);
  static const coralLine = Color(0xFFE2E2E2);

  static const textMuted = Color(0xFF6B6B6B);
  static const textFaint = Color(0xFF9E9E9E);
}

/// Medidas (múltiplos de 4).
abstract final class ExpressSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
  static const double touch = 44; // alto mínimo de un control
}

abstract final class ExpressRadii {
  static const double button = 8;
  static const double tile = 12;
  static const double sheet = 16;
  static const double pill = 999;
  // Alias anteriores.
  static const double card = 12;
  static const double control = 8;
}

/// Tipografía: una sola familia (Inter, empaquetada en assets/fonts/Inter) y
/// solo grosores 500 y 700.
abstract final class ExpressType {
  static String? family = 'Inter';

  static TextStyle _s(double size, FontWeight weight, Color color,
          {double? height, double? letterSpacing}) =>
      TextStyle(
        fontFamily: family,
        fontSize: size,
        fontWeight: weight,
        color: color,
        height: height,
        letterSpacing: letterSpacing,
      );

  static TextStyle get price => _s(28, FontWeight.w700, ExpressColors.text);
  static TextStyle get priceSmall =>
      _s(22, FontWeight.w700, ExpressColors.text);
  static TextStyle get title => _s(28, FontWeight.w700, ExpressColors.text);
  static TextStyle get headline => _s(22, FontWeight.w700, ExpressColors.text);
  static TextStyle get heading => _s(16, FontWeight.w700, ExpressColors.text);
  static TextStyle get bodyStrong =>
      _s(16, FontWeight.w700, ExpressColors.text);
  static TextStyle get body =>
      _s(16, FontWeight.w500, ExpressColors.textSoft, height: 1.4);
  static TextStyle get caption =>
      _s(13, FontWeight.w500, ExpressColors.textMuted, height: 1.4);
  static TextStyle get label =>
      _s(13, FontWeight.w700, ExpressColors.textMuted);
}

/// Tema claro único de Express.
abstract final class ExpressTheme {
  static ThemeData light() {
    const scheme = ColorScheme(
      brightness: Brightness.light,
      primary: ExpressColors.blue,
      onPrimary: Colors.white,
      secondary: ExpressColors.control,
      onSecondary: ExpressColors.text,
      surface: ExpressColors.surface,
      onSurface: ExpressColors.text,
      surfaceContainerHighest: ExpressColors.tile,
      outline: ExpressColors.control,
      error: ExpressColors.danger,
      onError: Colors.white,
    );
    final shape8 = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(ExpressRadii.button),
    );
    final noBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(ExpressRadii.button),
      borderSide: BorderSide.none,
    );
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: ExpressType.family,
      scaffoldBackgroundColor: ExpressColors.surface,
      dividerColor: ExpressColors.control,
      textTheme: TextTheme(
        headlineSmall: ExpressType.title,
        titleLarge: ExpressType.headline,
        bodyLarge: _t(16, FontWeight.w500, ExpressColors.text),
        bodyMedium: _t(16, FontWeight.w500, ExpressColors.text),
        bodySmall: _t(13, FontWeight.w500, ExpressColors.textSoft),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 52),
          backgroundColor: ExpressColors.blue,
          foregroundColor: Colors.white,
          elevation: 0,
          shape: shape8,
          textStyle: _t(16, FontWeight.w700, Colors.white),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(64, 52),
          backgroundColor: ExpressColors.control,
          foregroundColor: ExpressColors.text,
          elevation: 0,
          shadowColor: Colors.transparent,
          shape: shape8,
          textStyle: _t(16, FontWeight.w700, ExpressColors.text),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 52),
          foregroundColor: ExpressColors.text,
          side: const BorderSide(color: ExpressColors.border),
          shape: shape8,
          textStyle: _t(16, FontWeight.w700, ExpressColors.text),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: ExpressColors.blue,
          textStyle: _t(16, FontWeight.w700, ExpressColors.blue),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: ExpressColors.control,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: noBorder,
        enabledBorder: noBorder,
        focusedBorder: noBorder,
        errorBorder: noBorder,
        focusedErrorBorder: noBorder,
        disabledBorder: noBorder,
        hintStyle: _t(16, FontWeight.w500, ExpressColors.textSoft),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: ExpressColors.surface,
        foregroundColor: ExpressColors.text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: ExpressType.headline,
        iconTheme: const IconThemeData(size: 24, color: ExpressColors.text),
      ),
      cardTheme: CardThemeData(
        color: ExpressColors.tile,
        surfaceTintColor: Colors.transparent,
        shadowColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ExpressRadii.tile),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        iconColor: ExpressColors.blue,
        minLeadingWidth: 28,
        contentPadding: EdgeInsets.symmetric(horizontal: 16),
      ),
      iconTheme: const IconThemeData(size: 24, color: ExpressColors.blue),
      dividerTheme: const DividerThemeData(
        color: ExpressColors.control,
        thickness: 1,
        space: 1,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: ExpressColors.control,
        selectedColor: ExpressColors.blue,
        side: BorderSide.none,
        labelStyle: _t(13, FontWeight.w500, ExpressColors.text),
        secondaryLabelStyle: _t(13, FontWeight.w500, Colors.white),
        checkmarkColor: Colors.white,
        shape: const StadiumBorder(),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: ExpressColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ExpressRadii.sheet),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: ExpressColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius:
              BorderRadius.vertical(top: Radius.circular(ExpressRadii.sheet)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: ExpressColors.surface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        indicatorColor: Colors.transparent,
        height: 64,
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              size: 24,
              color: states.contains(WidgetState.selected)
                  ? ExpressColors.blue
                  : ExpressColors.textSoft,
            )),
        labelTextStyle: WidgetStateProperty.resolveWith((states) => _t(
            13,
            FontWeight.w500,
            states.contains(WidgetState.selected)
                ? ExpressColors.blue
                : ExpressColors.textSoft)),
      ),
    );
  }

  static TextStyle _t(double size, FontWeight w, Color c) => TextStyle(
        fontFamily: ExpressType.family,
        fontSize: size,
        fontWeight: w,
        color: c,
      );
}
