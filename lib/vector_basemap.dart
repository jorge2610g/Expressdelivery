// Mapa de fondo vectorial (Mapbox GL JS) para la prueba del inicio del
// conductor. Solo existe en web; en Android/iOS el widget no dibuja nada y
// `vectorBasemapSupported` es falso.
export 'vector_basemap_stub.dart'
    if (dart.library.js_interop) 'vector_basemap_web.dart';
