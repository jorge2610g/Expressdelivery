import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' hide Theme;
import 'package:http/http.dart' as http;
import 'package:vector_map_tiles/vector_map_tiles.dart';
import 'package:vector_tile_renderer/vector_tile_renderer.dart' as vtr;

import 'express_vector_style.dart';

const bool expressNativeVectorSupported = true;

/// Dirección de las teselas vectoriales de Mapbox Streets v8. El token se
/// agrega en cada petición y nunca se escribe en el registro de eventos.
const String expressMapboxVectorTileUrl =
    'https://api.mapbox.com/v4/mapbox.mapbox-streets-v8/{z}/{x}/{y}.mvt';

final Map<(bool, bool), vtr.Theme?> _themes = <(bool, bool), vtr.Theme?>{};

/// Estilo ya leído, uno por modo. Devuelve null si el estilo no se puede
/// leer; entonces el mapa usa las teselas de siempre.
@visibleForTesting
vtr.Theme? expressVectorTheme({required bool dark, bool night = false}) {
  return _themes.putIfAbsent((dark, night), () {
    try {
      return vtr.ThemeReader()
          .read(expressVectorStyle(dark: dark, night: night));
    } catch (_) {
      return null;
    }
  });
}

/// Proveedor de teselas vectoriales de Mapbox que avisa a la cuota y al
/// cortacircuitos de Express (mismos contadores que las teselas raster).
class ExpressMapboxVectorTileProvider extends VectorTileProvider {
  ExpressMapboxVectorTileProvider({
    required this.token,
    http.Client? client,
    this.onRequest,
    this.onSuccess,
    this.onFailure,
  }) : _client = client ?? http.Client();

  final String token;
  final http.Client _client;
  final VoidCallback? onRequest;
  final VoidCallback? onSuccess;
  final VoidCallback? onFailure;

  @override
  int get maximumZoom => 16;

  @override
  int get minimumZoom => 0;

  @override
  TileOffset get tileOffset => TileOffset.mapbox;

  @override
  TileProviderType get type => TileProviderType.vector;

  /// Dirección de una tesela (con token). No imprimir.
  @visibleForTesting
  Uri uriFor(TileIdentity tile) {
    final path = expressMapboxVectorTileUrl
        .replaceFirst('{z}', '${tile.z}')
        .replaceFirst('{x}', '${tile.x}')
        .replaceFirst('{y}', '${tile.y}');
    return Uri.parse(path).replace(queryParameters: {'access_token': token});
  }

  @override
  Future<Uint8List> provide(TileIdentity tile) async {
    if (tile.z > maximumZoom || tile.z < minimumZoom || !tile.isValid()) {
      throw ProviderException(
        message: 'Tesela fuera de rango',
        statusCode: 400,
        retryable: Retryable.none,
      );
    }
    onRequest?.call();
    try {
      final response = await _client.get(uriFor(tile));
      final code = response.statusCode;
      if (code == 200) {
        onSuccess?.call();
        return response.bodyBytes;
      }
      // 401/403/429 y 5xx cuentan para el cortacircuitos de Mapbox.
      if (code == 401 || code == 403 || code == 429 || code >= 500) {
        onFailure?.call();
      }
      throw ProviderException(
        message: 'Mapbox vectorial: HTTP $code',
        statusCode: code,
        retryable: (code == 408 || code == 503)
            ? Retryable.retry
            : Retryable.none,
      );
    } on http.ClientException catch (e) {
      // Sin red no es una falla de Mapbox: no abre el cortacircuitos.
      throw ProviderException(
        message: e.runtimeType.toString(),
        retryable: Retryable.retry,
      );
    }
  }

  void close() => _client.close();
}

/// Capa de flutter_map con el mapa vectorial de Express. Si el estilo no se
/// puede leer, muestra [fallback] (el mapa de teselas de siempre).
class ExpressNativeVectorTileLayer extends StatefulWidget {
  const ExpressNativeVectorTileLayer({
    super.key,
    required this.token,
    required this.dark,
    this.night = false,
    required this.fallback,
    this.onTileRequest,
    this.onTileSuccess,
    this.onTileFailure,
  });

  final String token;
  final bool dark;
  final bool night;
  final Widget fallback;
  final VoidCallback? onTileRequest;
  final VoidCallback? onTileSuccess;
  final VoidCallback? onTileFailure;

  @override
  State<ExpressNativeVectorTileLayer> createState() =>
      _ExpressNativeVectorTileLayerState();
}

class _ExpressNativeVectorTileLayerState
    extends State<ExpressNativeVectorTileLayer> {
  late ExpressMapboxVectorTileProvider _provider;
  late TileProviders _providers;

  @override
  void initState() {
    super.initState();
    _createProvider();
  }

  void _createProvider() {
    _provider = ExpressMapboxVectorTileProvider(
      token: widget.token,
      onRequest: widget.onTileRequest,
      onSuccess: widget.onTileSuccess,
      onFailure: widget.onTileFailure,
    );
    _providers = TileProviders({expressVectorSourceId: _provider});
  }

  @override
  void didUpdateWidget(covariant ExpressNativeVectorTileLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.token != widget.token) {
      _provider.close();
      _createProvider();
    }
  }

  @override
  void dispose() {
    _provider.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme =
        expressVectorTheme(dark: widget.dark, night: widget.night);
    if (theme == null || widget.token.isEmpty) return widget.fallback;
    return VectorTileLayer(
      // Cambiar de claro a oscuro rehace la capa con el estilo nuevo.
      key: ValueKey<(bool, bool)>((widget.dark, widget.night)),
      tileProviders: _providers,
      theme: theme,
      tileOffset: TileOffset.mapbox,
      // Dibuja las teselas como imágenes: más fluido en teléfonos modestos.
      layerMode: VectorTileLayerMode.raster,
      maximumZoom: 19,
      concurrency: 2,
      fileCacheMaximumSizeInBytes: 30 * 1024 * 1024,
    );
  }
}
