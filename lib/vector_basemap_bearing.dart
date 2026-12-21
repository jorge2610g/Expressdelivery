/// Rumbo de Mapbox a partir de la rotación de flutter_map.
///
/// flutter_map gira el mapa con `camera.rotation` (grados) y Mapbox usa
/// `bearing`, que va en sentido contrario. Es el mismo cálculo que usa el
/// mapa de Android (`mapbox_native_basemap_native.dart`), para que el fondo
/// gire igual que la ruta y los marcadores.
double vectorBasemapBearing(double flutterMapRotation) {
  if (!flutterMapRotation.isFinite) return 0;
  return (-flutterMapRotation) % 360;
}
