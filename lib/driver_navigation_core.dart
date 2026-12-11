import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

/// Aviso de voz de un paso: se dice cuando faltan [atMeters] o menos para su final.
class NavVoice {
  final double atMeters;
  final String text;
  const NavVoice(this.atMeters, this.text);
}

/// Un tramo de la ruta (de una maniobra a la siguiente).
class NavStep {
  final String name;
  final String instruction;
  final String maneuverType;
  final String maneuverModifier;
  final double distance;
  final List<LatLng> geometry;
  final List<NavVoice> voice;

  const NavStep({
    required this.name,
    required this.instruction,
    required this.maneuverType,
    required this.maneuverModifier,
    required this.distance,
    required this.geometry,
    required this.voice,
  });
}

class NavRoute {
  final List<LatLng> points;
  final List<NavStep> steps;
  final double distance;
  final double duration;

  const NavRoute({
    required this.points,
    required this.steps,
    required this.distance,
    required this.duration,
  });

  /// Lee la primera ruta de Mapbox (con `steps=true`, `voice_instructions=true`).
  /// Devuelve null si no trae pasos utilizables.
  static NavRoute? fromMapbox(Map<String, dynamic> route) {
    List<LatLng> coords(Object? geometry) {
      if (geometry is! Map || geometry['coordinates'] is! List) return const [];
      final out = <LatLng>[];
      for (final c in geometry['coordinates'] as List) {
        if (c is List && c.length >= 2 && c[0] is num && c[1] is num) {
          out.add(LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()));
        }
      }
      return out;
    }

    final points = coords(route['geometry']);
    final legs = route['legs'];
    if (points.length < 2 || legs is! List) return null;
    final steps = <NavStep>[];
    for (final leg in legs) {
      if (leg is! Map || leg['steps'] is! List) continue;
      for (final raw in leg['steps'] as List) {
        if (raw is! Map) continue;
        final maneuver = raw['maneuver'] is Map ? raw['maneuver'] as Map : const {};
        final voice = <NavVoice>[];
        if (raw['voiceInstructions'] is List) {
          for (final v in raw['voiceInstructions'] as List) {
            if (v is Map &&
                v['distanceAlongGeometry'] is num &&
                (v['announcement']?.toString().trim().isNotEmpty ?? false)) {
              voice.add(NavVoice(
                (v['distanceAlongGeometry'] as num).toDouble(),
                v['announcement'].toString().trim(),
              ));
            }
          }
          voice.sort((a, b) => b.atMeters.compareTo(a.atMeters));
        }
        steps.add(NavStep(
          name: raw['name']?.toString().trim() ?? '',
          instruction: maneuver['instruction']?.toString().trim() ?? '',
          maneuverType: maneuver['type']?.toString() ?? '',
          maneuverModifier: maneuver['modifier']?.toString() ?? '',
          distance: (raw['distance'] as num?)?.toDouble() ?? 0,
          geometry: coords(raw['geometry']),
          voice: voice,
        ));
      }
    }
    if (steps.isEmpty) return null;
    return NavRoute(
      points: points,
      steps: steps,
      distance: (route['distance'] as num?)?.toDouble() ?? 0,
      duration: (route['duration'] as num?)?.toDouble() ?? 0,
    );
  }
}

/// Dónde va el conductor sobre la ruta.
class NavProgress {
  final int stepIndex;
  final double metersToManeuver; // hasta el final del paso actual
  final double metersRemaining; // hasta el destino
  final double secondsRemaining;
  final double offRouteMeters; // distancia a la ruta
  final bool arrived;

  const NavProgress({
    required this.stepIndex,
    required this.metersToManeuver,
    required this.metersRemaining,
    required this.secondsRemaining,
    required this.offRouteMeters,
    required this.arrived,
  });
}

const _dist = Distance();

/// Distancia de [p] al segmento a-b y el punto más cercano del segmento.
({double meters, LatLng point, double along}) _toSegment(
    LatLng p, LatLng a, LatLng b) {
  // Proyección plana local: suficiente para tramos de calle.
  final lat0 = a.latitudeInRad;
  final kx = math.cos(lat0) * 111320.0;
  const ky = 110574.0;
  const ax = 0.0, ay = 0.0;
  final bx = (b.longitude - a.longitude) * kx;
  final by = (b.latitude - a.latitude) * ky;
  final px = (p.longitude - a.longitude) * kx;
  final py = (p.latitude - a.latitude) * ky;
  final len2 = bx * bx + by * by;
  var t = len2 == 0 ? 0.0 : ((px - ax) * bx + (py - ay) * by) / len2;
  t = t.clamp(0.0, 1.0);
  final cx = bx * t, cy = by * t;
  final meters = math.sqrt((px - cx) * (px - cx) + (py - cy) * (py - cy));
  final point = LatLng(
    a.latitude + cy / ky,
    a.longitude + cx / kx,
  );
  return (meters: meters, point: point, along: t * math.sqrt(len2));
}

/// Calcula el avance del conductor [position] sobre [route].
/// [fromStep] evita volver a un paso ya recorrido.
NavProgress? navProgress(NavRoute route, LatLng position, {int fromStep = 0}) {
  double bestMeters = double.infinity;
  int bestStep = -1;
  double bestRemainingInStep = 0;
  final start = fromStep.clamp(0, route.steps.length - 1);
  for (var i = start; i < route.steps.length; i++) {
    final g = route.steps[i].geometry;
    if (g.length < 2) continue;
    for (var j = 0; j < g.length - 1; j++) {
      final s = _toSegment(position, g[j], g[j + 1]);
      if (s.meters < bestMeters) {
        bestMeters = s.meters;
        bestStep = i;
        var rest = _dist.as(LengthUnit.Meter, s.point, g[j + 1]);
        for (var k = j + 1; k < g.length - 1; k++) {
          rest += _dist.as(LengthUnit.Meter, g[k], g[k + 1]);
        }
        bestRemainingInStep = rest;
      }
    }
  }
  if (bestStep < 0) return null;
  var remaining = bestRemainingInStep;
  var seconds = 0.0;
  final cur = route.steps[bestStep];
  if (cur.distance > 0) {
    seconds += route.duration *
        (bestRemainingInStep / math.max(route.distance, 1));
  }
  for (var i = bestStep + 1; i < route.steps.length; i++) {
    remaining += route.steps[i].distance;
    seconds += route.duration *
        (route.steps[i].distance / math.max(route.distance, 1));
  }
  return NavProgress(
    stepIndex: bestStep,
    metersToManeuver: bestRemainingInStep,
    metersRemaining: remaining,
    secondsRemaining: seconds,
    offRouteMeters: bestMeters,
    // Llegar exige estar sobre la ruta: estar cerca del final pero fuera de ella no cuenta.
    arrived: remaining <= 30 && bestMeters < 40,
  );
}

/// Aviso de voz pendiente del paso [stepIndex] (el de umbral más pequeño que ya
/// corresponde). [spoken] guarda los umbrales ya dichos como «paso:texto».
String? nextVoice(NavRoute route, NavProgress p, Set<String> spoken) {
  final step = route.steps[p.stepIndex];
  NavVoice? chosen;
  for (final v in step.voice) {
    if (v.atMeters >= p.metersToManeuver) chosen = v; // descendente: queda el menor
  }
  if (chosen == null) return null;
  final key = '${p.stepIndex}:${chosen.text}';
  if (spoken.contains(key)) return null;
  for (final v in step.voice) {
    if (v.atMeters >= p.metersToManeuver) spoken.add('${p.stepIndex}:${v.text}');
  }
  return chosen.text;
}

/// Texto grande de la franja: la calle (o la instrucción) de la siguiente maniobra.
String navBannerTitle(NavRoute route, int stepIndex) {
  final next = stepIndex + 1 < route.steps.length ? route.steps[stepIndex + 1] : null;
  if (next == null) return 'Llegada';
  if (next.maneuverType == 'arrive') return 'Llegada';
  if (next.name.isNotEmpty) return next.name;
  return next.instruction.isNotEmpty ? next.instruction : 'Continúa';
}

/// Tipo y modificador de la maniobra que muestra la franja.
({String type, String modifier}) navBannerManeuver(NavRoute route, int stepIndex) {
  final next = stepIndex + 1 < route.steps.length ? route.steps[stepIndex + 1] : null;
  if (next == null) return (type: 'arrive', modifier: '');
  return (type: next.maneuverType, modifier: next.maneuverModifier);
}

/// «50 m» o «1,2 km».
String navFormatDistance(double meters) {
  if (meters < 1000) {
    final rounded = meters < 100 ? (meters / 10).round() * 10 : (meters / 50).round() * 50;
    return '${rounded < 10 ? 10 : rounded} m';
  }
  return '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
}

/// Parte de la ruta que falta por recorrer: desde la posición del conductor
/// (proyectada sobre la ruta) hasta el final, para no dejar pintada la franja
/// que ya quedó atrás. [fromIndex] evita volver a un tramo ya recorrido.
/// Si el conductor está lejos de la ruta (más de [maxOffMeters]) devuelve la
/// ruta completa. [index] es el tramo en el que va, para la siguiente llamada.
({List<LatLng> points, int index}) routeAhead(
  List<LatLng> points,
  LatLng position, {
  int fromIndex = 0,
  double maxOffMeters = 80,
}) {
  if (points.length < 2) return (points: points, index: 0);
  var best = double.infinity;
  var bestIndex = -1;
  late LatLng bestPoint;
  final start = fromIndex.clamp(0, points.length - 2);
  for (var j = start; j < points.length - 1; j++) {
    final s = _toSegment(position, points[j], points[j + 1]);
    if (s.meters < best) {
      best = s.meters;
      bestIndex = j;
      bestPoint = s.point;
    }
  }
  if (bestIndex < 0 || best > maxOffMeters) {
    return (points: points, index: start);
  }
  return (
    points: [bestPoint, ...points.sublist(bestIndex + 1)],
    index: bestIndex,
  );
}
