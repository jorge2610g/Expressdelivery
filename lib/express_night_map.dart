// Mapa base «Noche» (modelo 1 aprobado): mar azul profundo, tierra gris
// azulada oscura, calles apenas más claras y letras discretas. Solo lo usa el
// Inicio del conductor cuando muestra los barrios; el oscuro de siempre no
// cambia. Los mismos colores están en `paintDark` (web/index.html).
import 'package:flutter/widgets.dart';

const Color expressNightLand = Color(0xFF1E2636);
const Color expressNightWater = Color(0xFF0B2A6B);

/// Marca el mapa (o mapas) de debajo como «Noche». Debe estar siempre en el
/// árbol: cambiar [night] no recrea el mapa.
class ExpressNightBasemap extends InheritedWidget {
  const ExpressNightBasemap({
    super.key,
    required this.night,
    required super.child,
  });

  final bool night;

  static bool of(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<ExpressNightBasemap>()
          ?.night ??
      false;

  @override
  bool updateShouldNotify(ExpressNightBasemap oldWidget) =>
      oldWidget.night != night;
}

/// Pasa las teselas claras (Mapbox Streets y OpenStreetMap) a «Noche».
///
/// Una sola matriz no sirve: las calles (blancas) y las letras (oscuras) están
/// a lados opuestos del color de la tierra y ambas deben quedar más claras.
/// Por eso son tres filtros: (1) separa el brillo (rojo) de «cuánto es agua»
/// (verde, por lo que el azul supera al rojo); (2) deja en el brillo su
/// distancia a la tierra clara; (3) pinta con los colores de «Noche».
Widget expressNightTiles(Widget tiles) => ClipRect(
      child: ColorFiltered(
        colorFilter: const ColorFilter.matrix(_paint),
        child: ColorFiltered(
          // |brillo - tierra clara (239)|; el canal del agua no cambia.
          colorFilter: const ColorFilter.mode(
            Color(0xFFEF0000),
            BlendMode.difference,
          ),
          child: ColorFiltered(
            colorFilter: const ColorFilter.matrix(_split),
            child: tiles,
          ),
        ),
      ),
    );

const List<double> _split = <double>[
  0.2126, 0.7152, 0.0722, 0, 0, //
  -8, 0, 8, 0, -160, //
  0, 0, 0, 0, 0, //
  0, 0, 0, 1, 0, //
];

// salida = tierra + k · distancia + agua · (agua - tierra - k · 36) / 255,
// con 36 la distancia propia del agua clara.
const List<double> _paint = <double>[
  0.85, -0.194, 0, 0, 30, //
  0.90, -0.111, 0, 0, 38, //
  1.00, 0.055, 0, 0, 54, //
  0, 0, 0, 1, 0, //
];
