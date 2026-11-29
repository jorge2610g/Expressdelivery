import 'dart:convert';

import 'package:expressdelivery/trip_photo_viewer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// PNG de 1x1 píxel.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

void main() {
  testWidgets('la foto se abre completa con título, nombre y se cierra con la X',
      (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TripTappablePhoto(
                onTap: () => showTripPhotoViewer(
                  context,
                  title: 'Conductor',
                  icon: Icons.person_rounded,
                  caption: 'Cristobal Agapito',
                  bytes: _png,
                ),
                child: const SizedBox(width: 48, height: 48),
              ),
            ),
          ),
        ),
      ),
    );

    // El iconito de ampliar se ve cuando la foto se puede tocar.
    expect(find.byIcon(Icons.open_in_full_rounded), findsOneWidget);

    await tester.tap(find.byType(TripTappablePhoto));
    await tester.pumpAndSettle();
    expect(find.text('Conductor'), findsOneWidget);
    expect(find.text('Cristobal Agapito'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.text('Cristobal Agapito'), findsNothing);
  });

  testWidgets('sin foto no se muestra el iconito ni se puede tocar',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Center(
            child: TripTappablePhoto(child: SizedBox(width: 48, height: 48)),
          ),
        ),
      ),
    );
    expect(find.byIcon(Icons.open_in_full_rounded), findsNothing);
  });
}
