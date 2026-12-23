/// Altura de la hoja «Confirma tu ruta» como fracción de la pantalla.
double routeConfirmationSheetFraction({
  required double height,
  required double classicNavigationInset,
}) {
  if (height <= 0) return .42;
  return ((350.0 + classicNavigationInset) / height).clamp(.34, .50).toDouble();
}
