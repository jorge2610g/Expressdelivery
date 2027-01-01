// Mapa base oficial de Mapbox (SDK nativo) para Android y iPhone. En web existe
// `vector_basemap.dart` (Mapbox GL JS); en pruebas y en otros destinos este
// archivo no dibuja nada y `expressMapboxNativeSupported` es falso.
export 'mapbox_native_basemap_stub.dart'
    if (dart.library.io) 'mapbox_native_basemap_native.dart';
