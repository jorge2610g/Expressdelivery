import 'package:flutter/foundation.dart' show mapEquals;

typedef DriverRows = List<Map<String, dynamic>>;

bool sameHeatCells(DriverRows previous, DriverRows next) {
  if (previous.length != next.length) return false;
  for (var i = 0; i < next.length; i++) {
    if (!mapEquals(previous[i], next[i])) return false;
  }
  return true;
}

/// Both endpoints apply their own authorization and return independent lists.
Future<({DriverRows rides, DriverRows deliveries})> loadDriverOffers({
  required Set<String> approved,
  required Future<DriverRows> Function() loadRides,
  required Future<DriverRows> Function() loadDeliveries,
}) async {
  final rides = approved.contains('ride') || approved.contains('parcel');
  final deliveries = approved.contains('market') || approved.contains('parcel');
  final results = await Future.wait<DriverRows>([
    if (rides) loadRides(),
    if (deliveries) loadDeliveries(),
  ], eagerError: true);
  return (
    rides: rides ? results.first : <Map<String, dynamic>>[],
    deliveries: deliveries ? results.last : <Map<String, dynamic>>[],
  );
}

/// Only gates network writes. The local marker follows every GPS event.
bool shouldSyncDriverLocation({
  required bool inFlight,
  required bool active,
  required Duration? elapsed,
  required double heading,
  required double? previousHeading,
  required double Function() distanceMeters,
}) {
  if (inFlight) return false;
  final heartbeat = active
      ? const Duration(seconds: 12)
      : const Duration(seconds: 20);
  if (elapsed == null || elapsed >= heartbeat) return true;
  final minimum = active
      ? const Duration(seconds: 3)
      : const Duration(seconds: 10);
  if (elapsed < minimum) return false;
  final delta = previousHeading == null
      ? 360.0
      : (heading - previousHeading).abs() % 360;
  final turn = delta > 180 ? 360 - delta : delta;
  return turn >= (active ? 15 : 35) || distanceMeters() >= (active ? 5 : 20);
}

/// Only used when dispatch priority is disabled.
void sortDriverRides(
  DriverRows rides,
  double? Function(Map<String, dynamic>) distance,
) {
  if (rides.length < 2) return;
  final distances = Map<Map<String, dynamic>, double>.identity();
  final times = Map<Map<String, dynamic>, DateTime>.identity();
  DateTime created(Map<String, dynamic> row) => times[row] ??=
      DateTime.tryParse(row['created_at']?.toString() ?? '') ??
      DateTime.fromMillisecondsSinceEpoch(0);
  for (final ride in rides) {
    distances[ride] = distance(ride) ?? double.infinity;
  }
  rides.sort((a, b) {
    final order = distances[a]!.compareTo(distances[b]!);
    return order != 0 ? order : created(a).compareTo(created(b));
  });
}
