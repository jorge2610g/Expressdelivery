// Estilo del mapa vectorial de Android (claro y oscuro) para las teselas
// vectoriales de Mapbox Streets v8. Es JSON de estilo de Mapbox GL que lee
// `vector_tile_renderer`. La paleta oscura es la MISMA que usa la web en
// `paintDark` (web/index.html): si se cambia una, se cambia la otra.

/// Nombre de la fuente de teselas dentro del estilo y de `TileProviders`.
const String expressVectorSourceId = 'mapbox';

/// Paleta de colores del mapa vectorial.
class ExpressVectorPalette {
  const ExpressVectorPalette({
    required this.land,
    required this.green,
    required this.water,
    required this.building,
    required this.majorRoad,
    required this.majorCasing,
    required this.minorRoad,
    required this.minorCasing,
    required this.boundary,
    required this.text,
    required this.halo,
    this.midRoad,
  });

  final String land;
  final String green;
  final String water;
  final String building;
  final String majorRoad;
  final String majorCasing;
  final String minorRoad;

  /// Calles intermedias (secundarias y terciarias), si van en otro tono.
  final String? midRoad;
  final String minorCasing;
  final String boundary;
  final String text;
  final String halo;

  /// Modo oscuro: igual que la web (fondo/tierra #202a36, agua #1e304e,
  /// edificios #1a2430, calles principales #607284, menores #46556a, bordes
  /// #182430, límites #34445a, texto #a9b8cb con halo #202a36).
  static const dark = ExpressVectorPalette(
    land: '#202a36',
    green: '#202a36',
    water: '#1e304e',
    building: '#1a2430',
    majorRoad: '#607284',
    majorCasing: '#182430',
    minorRoad: '#46556a',
    minorCasing: '#182430',
    boundary: '#34445a',
    text: '#a9b8cb',
    halo: '#202a36',
  );

  /// «Noche» (solo el Inicio del conductor con barrios): los colores del
  /// modelo aprobado, igual que la web.
  static const night = ExpressVectorPalette(
    land: '#1e2636',
    green: '#1e2636',
    water: '#0b2a6b',
    building: '#222b3d',
    majorRoad: '#46546f',
    midRoad: '#38445d',
    minorRoad: '#2c364c',
    majorCasing: '#1e2636',
    minorCasing: '#1e2636',
    boundary: '#38445d',
    text: '#8d9bb7',
    halo: '#181f2e',
  );

  /// Modo claro: parecido a Mapbox Streets.
  static const light = ExpressVectorPalette(
    land: '#f4f1ea',
    green: '#d3e8c8',
    water: '#a9d3f0',
    building: '#e6e0d6',
    majorRoad: '#ffffff',
    majorCasing: '#d9a65a',
    minorRoad: '#ffffff',
    minorCasing: '#d6d0c5',
    boundary: '#b9b2c4',
    text: '#44505e',
    halo: '#ffffff',
  );
}

const List<String> _majorClasses = [
  'motorway',
  'motorway_link',
  'trunk',
  'trunk_link',
  'primary',
  'primary_link',
  'secondary',
  'secondary_link',
];

const List<String> _minorClasses = [
  'tertiary',
  'tertiary_link',
  'street',
  'street_limited',
  'service',
  'pedestrian',
  'track',
];

Map<String, dynamic> _width(double base, List<List<num>> stops) => {
      'base': base,
      'stops': stops,
    };

/// Estilo completo (Mapbox GL style JSON) para el modo pedido.
Map<String, dynamic> expressVectorStyle({
  required bool dark,
  bool night = false,
}) {
  final p = night
      ? ExpressVectorPalette.night
      : dark
          ? ExpressVectorPalette.dark
          : ExpressVectorPalette.light;
  final text = {
    'text-color': p.text,
    'text-halo-color': p.halo,
    'text-halo-width': 1.4,
  };

  Map<String, dynamic> road(
    String id,
    List<String> classes,
    String color,
    Map<String, dynamic> width, {
    int? minzoom,
  }) =>
      {
        'id': id,
        'type': 'line',
        'source': expressVectorSourceId,
        'source-layer': 'road',
        if (minzoom != null) 'minzoom': minzoom,
        'filter': ['in', 'class', ...classes],
        'layout': {'line-cap': 'round', 'line-join': 'round'},
        'paint': {'line-color': color, 'line-width': width},
      };

  final layers = <Map<String, dynamic>>[
    {
      'id': 'background',
      'type': 'background',
      'paint': {'background-color': p.land},
    },
    if (!dark && !night)
      {
        'id': 'landuse-green',
        'type': 'fill',
        'source': expressVectorSourceId,
        'source-layer': 'landuse',
        'filter': ['in', 'class', 'park', 'grass', 'pitch', 'wood', 'scrub'],
        'paint': {'fill-color': p.green},
      },
    {
      'id': 'water',
      'type': 'fill',
      'source': expressVectorSourceId,
      'source-layer': 'water',
      'paint': {'fill-color': p.water},
    },
    {
      'id': 'waterway',
      'type': 'line',
      'source': expressVectorSourceId,
      'source-layer': 'waterway',
      'paint': {
        'line-color': p.water,
        'line-width': _width(1.3, [
          [9, 0.5],
          [18, 6],
        ]),
      },
    },
    {
      'id': 'building',
      'type': 'fill',
      'source': expressVectorSourceId,
      'source-layer': 'building',
      'minzoom': 14,
      'paint': {'fill-color': p.building},
    },
    // Bordes primero y rellenos después, para que los cruces queden limpios.
    road(
      'road-minor-casing',
      _minorClasses,
      p.minorCasing,
      _width(1.5, [
        [13, 1.2],
        [18, 20],
      ]),
      minzoom: 13,
    ),
    road(
      'road-major-casing',
      _majorClasses,
      p.majorCasing,
      _width(1.5, [
        [6, 1],
        [12, 4],
        [18, 28],
      ]),
    ),
    road(
      'road-minor',
      _minorClasses,
      p.minorRoad,
      _width(1.5, [
        [13, 0.6],
        [18, 16],
      ]),
      minzoom: 13,
    ),
    road(
      'road-major',
      _majorClasses,
      p.majorRoad,
      _width(1.5, [
        [6, 0.6],
        [12, 2.4],
        [18, 24],
      ]),
    ),
    if (p.midRoad != null) ...[
      road(
        'road-mid-minor',
        const ['tertiary', 'tertiary_link'],
        p.midRoad!,
        _width(1.5, [
          [13, 0.6],
          [18, 16],
        ]),
        minzoom: 13,
      ),
      road(
        'road-mid-major',
        const ['secondary', 'secondary_link'],
        p.midRoad!,
        _width(1.5, [
          [6, 0.6],
          [12, 2.4],
          [18, 24],
        ]),
      ),
    ],
    {
      'id': 'admin-boundary',
      'type': 'line',
      'source': expressVectorSourceId,
      'source-layer': 'admin',
      'filter': ['<=', 'admin_level', 2],
      'paint': {
        'line-color': p.boundary,
        'line-width': _width(1.2, [
          [2, 0.6],
          [10, 2],
        ]),
      },
    },
    {
      'id': 'road-label',
      'type': 'symbol',
      'source': expressVectorSourceId,
      'source-layer': 'road',
      'minzoom': 14,
      'filter': [
        'in',
        'class',
        ..._majorClasses,
        'tertiary',
        'street',
        'street_limited',
      ],
      'layout': {
        'text-field': ['coalesce', ['get', 'name_es'], ['get', 'name']],
        'text-font': ['Roboto Regular'],
        'text-size': 11,
        'symbol-placement': 'line',
      },
      'paint': text,
    },
    {
      'id': 'place-label',
      'type': 'symbol',
      'source': expressVectorSourceId,
      'source-layer': 'place_label',
      'filter': ['in', 'class', 'settlement', 'settlement_subdivision'],
      'layout': {
        'text-field': ['coalesce', ['get', 'name_es'], ['get', 'name']],
        'text-font': ['Roboto Medium'],
        'text-size': 13,
      },
      'paint': text,
    },
  ];

  return {
    'version': 8,
    'name': night
        ? 'express-vector-night'
        : dark
            ? 'express-vector-dark'
            : 'express-vector-light',
    'id': night
        ? 'express-vector-night'
        : dark
            ? 'express-vector-dark'
            : 'express-vector-light',
    'metadata': {'version': 'express-vector-1'},
    'sources': {
      expressVectorSourceId: {'type': 'vector'},
    },
    'layers': layers,
  };
}
