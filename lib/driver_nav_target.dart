import 'package:latlong2/latlong.dart';

/// Tramo que el conductor puede navegar con «Navegar»: el destino y la clave
/// que lo identifica (al cambiar la clave, la navegación en curso se cierra y
/// el botón vuelve para el tramo siguiente).
class DriverNavJob {
  final LatLng target;
  final String key;
  const DriverNavJob(this.target, this.key);
}

double? _asDouble(Object? value) {
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value);
  return null;
}

LatLng? _point(Map<String, dynamic> row, String lat, String lng) {
  final a = _asDouble(row[lat]);
  final b = _asDouble(row[lng]);
  if (a == null || b == null) return null;
  return LatLng(a, b);
}

String _navKey(String prefix, Object? id, LatLng target) =>
    '$prefix$id:${target.latitude.toStringAsFixed(5)},'
    '${target.longitude.toStringAsFixed(5)}';

/// Viaje de taxi o envío por viaje: hacia A antes de recoger y hacia B en
/// viaje. Esperando al pasajero (driver_waiting) no hay ruta que navegar.
DriverNavJob? driverTripNavJob(Map<String, dynamic>? trip) {
  if (trip == null) return null;
  final status = trip['status']?.toString() ?? '';
  const toPickup = {'driver_assigned', 'driver_arriving'};
  const toDestination = {'in_progress', 'emergency'};
  if (!toPickup.contains(status) && !toDestination.contains(status)) {
    return null;
  }
  final rawRide = trip['ride_requests'];
  if (rawRide is! Map) return null;
  final ride = Map<String, dynamic>.from(rawRide);
  final target = toPickup.contains(status)
      ? _point(ride, 'pickup_latitude', 'pickup_longitude')
      : _point(ride, 'destination_latitude', 'destination_longitude');
  if (target == null) return null;
  return DriverNavJob(target, _navKey('', trip['id'], target));
}

/// Pedido de restaurante o envío (`delivery_requests`): hacia el local o el
/// retiro mientras está aceptado, y hacia el cliente después de recoger.
///
/// [restaurantStep] es el paso de la tarjeta del pedido de restaurante
/// (1 al local, 2 en el local, 3 en camino, 4 con el cliente). En los pasos
/// 2 y 4 el conductor ya llegó, así que no hay botón.
DriverNavJob? driverDeliveryNavJob(
  Map<String, dynamic>? delivery, {
  int? restaurantStep,
}) {
  if (delivery == null) return null;
  final status = delivery['status']?.toString() ?? '';
  LatLng? target;
  if (status == 'accepted') {
    if (restaurantStep == 2) return null;
    target = _point(delivery, 'pickup_latitude', 'pickup_longitude');
  } else if (status == 'picked_up' || status == 'in_transit') {
    if (restaurantStep == 4) return null;
    target = _point(delivery, 'dropoff_latitude', 'dropoff_longitude');
  }
  if (target == null) return null;
  return DriverNavJob(target, _navKey('delivery:', delivery['id'], target));
}
