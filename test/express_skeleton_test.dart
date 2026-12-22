import 'dart:io';

import 'package:expressdelivery/design/express_skeleton.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final kind in ExpressSkeletonKind.values) {
    testWidgets('${kind.name}: cabe en pantalla chica y dentro de una lista',
        (t) async {
      t.view.physicalSize = const Size(320, 480);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      for (final brightness in Brightness.values) {
        await t.pumpWidget(MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(body: ExpressSkeleton(kind)),
        ));
        await t.pump(const Duration(milliseconds: 400));
        expect(find.byType(SkeletonBone), findsWidgets);
        expect(find.byType(CircularProgressIndicator), findsNothing);
      }
      await t.pumpWidget(MaterialApp(
        home: Scaffold(
          body: ListView(children: [ExpressSkeleton.inline(kind)]),
        ),
      ));
      await t.pump();
      expect(t.takeException(), isNull);
    });
  }

  testWidgets('avisa «Cargando» y queda quieto con movimiento reducido',
      (t) async {
    final semantics = t.ensureSemantics();
    await t.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: const Scaffold(body: ExpressSkeleton(ExpressSkeletonKind.list)),
    ));
    expect(find.bySemanticsLabel('Cargando'), findsOneWidget);
    // Sin animación pendiente: si algo se moviera, esto no terminaría.
    await t.pumpAndSettle();
    semantics.dispose();
  });

  test('ninguna pantalla que carga datos vuelve al círculo que gira', () {
    // Foto a pantalla completa, documento, video, mapa del repartidor y paso intermedio.
    const allowed = {
      'lib/trip_photo_viewer.dart',
      'lib/driver_document_preview.dart',
      'lib/driver_tutorials_page.dart',
      'lib/restaurant_courier_live_map.dart',
      'lib/connected_shell.dart',
    };
    final spinner =
        RegExp(r'Center\(\s*child:\s*(const\s+)?CircularProgressIndicator');
    final found = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .where((f) => spinner.hasMatch(f.readAsStringSync()))
        .map((f) => f.path.replaceAll(r'\', '/'))
        .toSet();
    expect(found.difference(allowed), isEmpty);
  });
}
