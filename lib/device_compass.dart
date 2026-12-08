import 'device_compass_stub.dart'
    if (dart.library.html) 'device_compass_web.dart'
    if (dart.library.io) 'device_compass_native.dart'
    as platform;

/// Rumbo del teléfono en grados (0 = norte). Emite solo si el dispositivo
/// tiene brújula y la entrega; si no, el flujo queda vacío y el punto azul se
/// ve sin franja. En la web usa DeviceOrientation (Android Chrome; iPhone
/// pide permiso). En la app Android usa el sensor de brújula del teléfono.
Stream<double> deviceCompassHeading() => platform.deviceCompassHeading();
