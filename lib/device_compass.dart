import 'device_compass_stub.dart'
    if (dart.library.html) 'device_compass_web.dart'
    as platform;

/// Rumbo del teléfono en grados (0 = norte). Emite solo si el dispositivo
/// tiene brújula y la entrega; si no, el flujo queda vacío y el punto azul se
/// ve sin franja. En la web usa DeviceOrientation (Android Chrome; iPhone
/// pide permiso). En la app Android llega con un paquete de brújula nuevo.
Stream<double> deviceCompassHeading() => platform.deviceCompassHeading();
