import 'dart:async';

import 'package:expressdelivery/location_picker.dart';
import 'package:expressdelivery/parcel_terms_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Las condiciones de Envíos salen sobre el mapa de entrega, no sobre el inicio.
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://127.0.0.1:1',
      anonKey: 'prueba',
      authOptions: const FlutterAuthClientOptions(autoRefreshToken: false),
    );
  });

  // El mapa tiene temporizadores propios: no se usa pumpAndSettle.
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  VoidCallback restoreErrors = () {};

  Future<List<PickedLocation?>> openMap(
    WidgetTester t, {
    Future<bool> Function(BuildContext)? gate,
    LocationPlanField? openPlan,
  }) async {
    // Las imágenes del mapa (su logo) vienen de internet, que en las pruebas no
    // hay. Solo se ignora ese error; los demás siguen haciendo fallar la prueba.
    final report = FlutterError.onError;
    restoreErrors = () => FlutterError.onError = report;
    FlutterError.onError = (details) {
      if (details.exception is! NetworkImageLoadException) report?.call(details);
    };
    t.view.physicalSize = const Size(390, 844);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final results = <PickedLocation?>[];
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => results.add(
              await Navigator.push<PickedLocation>(
                context,
                MaterialPageRoute(
                  builder: (_) => LocationPickerPage(
                    title: 'Dirección de entrega',
                    parcel: true,
                    openPlan: openPlan,
                    // Como en la app: la hoja lleva origen y destino.
                    onPlanOrigin: (_) {},
                    beforeUse: gate ?? showParcelTermsDialog,
                    // Con origen no se pide el GPS.
                    forbiddenLatitude: -20.2401,
                    forbiddenLongitude: -70.1301,
                  ),
                ),
              ),
            ),
            child: const Text('Envíos'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('Envíos'));
    await settle(t);
    return results;
  }

  // Cierra el mapa y deja vencer sus temporizadores.
  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 60));
    restoreErrors();
    expect(t.takeException(), isNull);
  }

  final check = find.byKey(const ValueKey('parcel-terms-check'));
  final accept = find.widgetWithText(FilledButton, 'Aceptar y continuar');
  final sheet = find.text('Planifica tu envío');

  Future<void> acceptTerms(WidgetTester t) async {
    await t.ensureVisible(check);
    await t.pump();
    await t.tap(check);
    await t.pump();
    await t.ensureVisible(accept);
    await t.pump();
    await t.tap(accept);
    await settle(t);
  }

  testWidgets('la ventana sale sobre el mapa y al aceptar se puede usar',
      (t) async {
    final results = await openMap(t);
    expect(find.byType(ParcelTermsDialog), findsOneWidget);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text('Fija la dirección de entrega'), findsOneWidget);
    await acceptTerms(t);
    expect(find.byType(ParcelTermsDialog), findsNothing);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(results, isEmpty);
    final search = find.text('Buscar dirección');
    await t.ensureVisible(search);
    await t.pump();
    await t.tap(search);
    await settle(t);
    expect(sheet, findsOneWidget);
    await close(t);
  });

  testWidgets('«Volver» cierra también el mapa', (t) async {
    final results = await openMap(t, openPlan: LocationPlanField.destination);
    final back = find.widgetWithText(TextButton, 'Volver');
    await t.ensureVisible(back);
    await t.pump();
    await t.tap(back);
    await settle(t);
    expect(find.byType(LocationPickerPage), findsNothing);
    expect(sheet, findsNothing);
    expect(find.text('Envíos'), findsOneWidget);
    expect(results, [null]);
    await close(t);
  });

  testWidgets('el botón atrás de Android también vuelve al inicio', (t) async {
    final results = await openMap(t);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(find.byType(ParcelTermsDialog), findsNothing);
    expect(find.byType(LocationPickerPage), findsNothing);
    expect(results, [null]);
    await close(t);
  });

  testWidgets('la hoja para escribir sube solo después de aceptar', (t) async {
    await openMap(t, openPlan: LocationPlanField.destination);
    expect(find.byType(ParcelTermsDialog), findsOneWidget);
    expect(sheet, findsNothing);
    await acceptTerms(t);
    expect(sheet, findsOneWidget);
    await close(t);
  });

  testWidgets('se pregunta una vez y no falla si el mapa ya se cerró',
      (t) async {
    final answer = Completer<bool>();
    var asked = 0;
    final results = await openMap(
      t,
      openPlan: LocationPlanField.destination,
      gate: (_) {
        asked++;
        return answer.future;
      },
    );
    expect(asked, 1);
    Navigator.of(t.element(find.byType(LocationPickerPage))).pop();
    await settle(t);
    answer.complete(true);
    await settle(t);
    expect(find.byType(LocationPickerPage), findsNothing);
    expect(sheet, findsNothing);
    expect(asked, 1);
    expect(results, [null]);
    await close(t);
  });
}
