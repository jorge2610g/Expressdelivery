import 'package:expressdelivery/driver_heading_camera.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

void main() {
  group('rotación rumbo arriba', () {
    test('la rotación objetivo es -rumbo', () {
      expect(DriverHeadingCamera.targetRotation(0), 0);
      expect(DriverHeadingCamera.targetRotation(90), 270);
      expect(DriverHeadingCamera.targetRotation(180), 180);
      expect(DriverHeadingCamera.targetRotation(270), 90);
    });

    test('gira por el camino más corto (359 -> 1 no da la vuelta larga)', () {
      // Rumbo 1° tras rumbo 359°: la rotación pasa de 1° a 359° (-1°).
      final r = DriverHeadingCamera.nextRotation(
        currentRotation: 1,
        courseDegrees: 1,
        hasCourse: true,
        speedMps: 8,
      );
      expect(r, closeTo(-1, 1e-9));
      final r2 = DriverHeadingCamera.nextRotation(
        currentRotation: 359,
        courseDegrees: 359,
        hasCourse: true,
        speedMps: 8,
      );
      expect(r2, closeTo(361, 1e-9));
    });

    test('parado o lento conserva el rumbo; sin rumbo no gira', () {
      for (final speed in [0.0, 1.0, 1.3]) {
        expect(
          DriverHeadingCamera.nextRotation(
            currentRotation: 40,
            courseDegrees: 200,
            hasCourse: true,
            speedMps: speed,
          ),
          40,
        );
      }
      expect(
        DriverHeadingCamera.nextRotation(
          currentRotation: 40,
          courseDegrees: 200,
          hasCourse: false,
          speedMps: 10,
        ),
        40,
      );
    });

    test('velocidad desconocida (web) sí gira; 5 km/h es el umbral', () {
      expect(DriverHeadingCamera.isSlow(null), isFalse);
      expect(DriverHeadingCamera.isSlow(1.38), isTrue);
      expect(DriverHeadingCamera.isSlow(1.4), isFalse);
      expect(
        DriverHeadingCamera.nextRotation(
          currentRotation: 0,
          courseDegrees: 90,
          hasCourse: true,
        ),
        closeTo(-90, 1e-9),
      );
    });
  });

  group('pausa por arrastre manual', () {
    final now = DateTime(2026, 12, 19, 12);
    test('sin toque sigue', () {
      expect(
        DriverHeadingCamera.shouldFollow(userMovedAt: null, now: now),
        isTrue,
      );
    });
    test('antes de 10 s no sigue; a los 10 s vuelve', () {
      expect(
        DriverHeadingCamera.shouldFollow(
          userMovedAt: now.subtract(const Duration(seconds: 9)),
          now: now,
        ),
        isFalse,
      );
      expect(
        DriverHeadingCamera.shouldFollow(
          userMovedAt: now.subtract(const Duration(seconds: 10)),
          now: now,
        ),
        isTrue,
      );
    });
  });

  group('vehículo en la parte baja', () {
    test('queda al 68 % de la altura visible', () {
      final y = DriverHeadingCamera.vehicleScreenY(
        viewportHeight: 800,
        topInset: 100,
        bottomOccludedHeight: 300,
      );
      // visible 100..500 -> 100 + 400 * .68
      expect(y, closeTo(372, 1e-9));
    });

    test('el centro se corre hacia adelante si el vehículo está bajo el centro',
        () {
      const car = LatLng(-12.0, -77.0);
      final c = DriverHeadingCamera.forwardCenter(
        vehicle: car,
        courseDegrees: 0, // norte
        viewportHeight: 800,
        vehicleY: 600, // 200 px bajo el centro
        zoom: 16.5,
      );
      expect(c.latitude, greaterThan(car.latitude));
      expect(c.longitude, closeTo(car.longitude, 1e-9));
      final meters = const Distance().as(LengthUnit.Meter, car, c);
      expect(
        meters,
        closeTo(200 * DriverHeadingCamera.metersPerPixel(-12.0, 16.5), 1),
      );
    });

    test('hacia el sur el centro baja; vehículo en el centro no se corre', () {
      const car = LatLng(-12.0, -77.0);
      final south = DriverHeadingCamera.forwardCenter(
        vehicle: car,
        courseDegrees: 180,
        viewportHeight: 800,
        vehicleY: 600,
        zoom: 16.5,
      );
      expect(south.latitude, lessThan(car.latitude));
      expect(
        DriverHeadingCamera.forwardCenter(
          vehicle: car,
          courseDegrees: 90,
          viewportHeight: 800,
          vehicleY: 400,
          zoom: 16.5,
        ),
        car,
      );
    });
  });
}
