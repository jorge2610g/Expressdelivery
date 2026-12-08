// Capa de mapa vectorial para flutter_map en Android/iOS (paquete
// `vector_map_tiles`). En web no existe: allí el mapa vectorial es Mapbox GL
// JS (`vector_basemap.dart`) y este archivo no incluye `vector_map_tiles`.
export 'vector_tiles_layer_stub.dart'
    if (dart.library.io) 'vector_tiles_layer_native.dart';
