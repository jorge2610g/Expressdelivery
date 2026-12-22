import 'dart:io';

import 'package:expressdelivery/driver_heat_layer.dart';
import 'package:expressdelivery/driver_home_pieces.dart';
import 'package:expressdelivery/driver_notice_sheet.dart';
import 'package:expressdelivery/driver_tutorials_page.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Service extends ExpressService {
  int tutorials = 2;
  @override
  String get userId => 'a';
  @override
  String get runtimeChannel => 'preview';
  @override
  Future<int> unreadAnnouncementsCount() async => 3;
  @override
  Future<Map<String, dynamic>?> myUser({bool forceRefresh = false}) async =>
      {'full_name': 'María del Mar', 'avatar_url': null};
  @override
  Future<Map<String, dynamic>> driverTutorials() async => {
        'items': List.filled(tutorials, const <String, dynamic>{}),
        'new_count': tutorials,
      };
}

Future<void> _pump(WidgetTester tester, Widget child,
    {double width = 390, double text = 1}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: MediaQuery(
      data: MediaQueryData(
          size: Size(width, 844), textScaler: TextScaler.linear(text)),
      child: Scaffold(body: child),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  late List<String> tapped;
  Widget menu(_Service service) => Builder(
        builder: (context) => TextButton(
          onPressed: () => showDriverSheet<void>(context, builder: (_) => [
            DriverMenu(
              service: service,
              photoPath: null,
              actions: DriverMenuActions(
                onChallenges: () => tapped.add('retos'),
                onReferrals: () => tapped.add('referidos'),
                onTutorials: () => tapped.add('tutoriales'),
                onEarnings: () => tapped.add('ganancias'),
                onCenter: () => tapped.add('centro'),
                onPermissions: () => tapped.add('permisos'),
                onFloatingWindow: () => tapped.add('ventana'),
                onSwitchMode: () => tapped.add('modo'),
              ),
            ),
          ]),
          child: const Text('abrir'),
        ),
      );

  setUp(() {
    tapped = [];
    DriverTutorialsBadge.total.value = 0;
    DriverTutorialsBadge.newCount.value = 0;
  });

  testWidgets('el menú conserva todas las opciones y cada una abre lo suyo',
      (tester) async {
    await _pump(tester, menu(_Service()));
    const options = {
      'Retos': 'retos',
      'Referidos': 'referidos',
      'Tutoriales': 'tutoriales',
      'Ganancias': 'ganancias',
      'Centro Express': 'centro',
      'Permisos y servicios': 'permisos',
      'Ventana flotante': 'ventana',
      'Cambiar de modo': 'modo',
    };
    for (final option in options.keys) {
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.text('2 nuevos'), findsOneWidget);
      // Sin foto se ven las iniciales.
      expect(find.text('MD'), findsOneWidget);
      await tester.ensureVisible(find.text(option));
      await tester.tap(find.text(option));
      await tester.pumpAndSettle();
      expect(find.text('Modo Conductor'), findsNothing);
    }
    expect(tapped, options.values.toList());
  });

  testWidgets('sin videos no aparece Tutoriales', (tester) async {
    await _pump(tester, menu(_Service()..tutorials = 0));
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(find.text('Tutoriales'), findsNothing);
    expect(find.text('Ganancias'), findsOneWidget);
  });

  testWidgets('el menú no se corta en pantalla chica con letra grande',
      (tester) async {
    await _pump(tester, menu(_Service()), width: 320, text: 1.6);
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('el botón Tutoriales recibe toques en toda su superficie',
      (tester) async {
    await _pump(tester,
        Align(alignment: Alignment.topRight, child: DriverTutorialsFab(service: _Service())));
    final box = tester.getRect(find.byKey(const ValueKey('driver-tutorials-fab')));
    expect(box.height, greaterThanOrEqualTo(44));
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('el aviso devuelve si se tocó el botón principal', (tester) async {
    bool? result;
    await _pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => result = await showDriverNotice(
            context,
            icon: Icons.location_off_rounded,
            danger: true,
            title: 'No fue posible validar tu GPS',
            message: 'Activa la ubicación precisa y vuelve a intentarlo.',
            primaryLabel: 'Abrir ajustes',
          ),
          child: const Text('abrir'),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Abrir ajustes'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ahora no'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
  });

  testWidgets('Moto Plus exige aceptar la regla', (tester) async {
    String? choice;
    await _pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async =>
              choice = await showDriverMotoModeSheet(context, comfort: false),
          child: const Text('abrir'),
        ),
      ),
    );
    await tester.tap(find.text('abrir'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Moto Plus'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Conectarme como Moto Plus'));
    await tester.pumpAndSettle();
    expect(choice, isNull);
    await tester.tap(find.byType(CheckboxListTile));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Conectarme como Moto Plus'));
    await tester.pumpAndSettle();
    expect(choice, 'comfort');
  });

  test('mapa de calor: más viajes, más rojo; sin datos no hay imagen', () {
    expect(paintDriverHeat(const []), isNull);
    expect(driverHeatColor(0).$4, 0);
    expect(driverHeatColor(1).$1, greaterThan(driverHeatColor(1).$2));
    final cells = driverHeatCellsOf([
      {'latitude': -14.848, 'longitude': '-64.9', 'intensity': .35},
      {'latitude': null, 'longitude': -64.9, 'intensity': 1},
      {'latitude': -14.8, 'longitude': -64.9, 'intensity': 0},
    ]);
    expect(cells, hasLength(1));
    final picture = paintDriverHeat(cells)!;
    expect(picture.pixels.length, picture.width * picture.height * 4);
    expect(picture.northWest.latitude, greaterThan(-14.848));
    // Las esquinas quedan transparentes: no se ve un cuadrado en el mapa.
    expect(picture.pixels[3], 0);
  });

  test('zonas muy separadas no crean una imagen enorme', () {
    final picture = paintDriverHeat(const [
      (latitude: -20.0, longitude: -70.0, intensity: 1),
      (latitude: -21.0, longitude: -69.0, intensity: 1),
    ])!;
    expect(picture.width, lessThanOrEqualTo(321));
    expect(picture.height, lessThanOrEqualTo(321));
  });

  test('al enviar la solicitud entra al modo conductor con la franja pendiente', () {
    final shell = File('lib/connected_experience.dart').readAsStringSync();
    expect(shell, isNot(contains('Tu solicitud de conductor está en revisión')));
    final home = File('lib/video_style_home.dart').readAsStringSync();
    expect(home, contains("title: 'Aprobación pendiente'"));
    expect(home, contains('Ya recibimos tu solicitud.'));
    final portal =
        File('lib/driver_registration_web_portal.dart').readAsStringSync();
    expect(portal, contains("setActiveMode('driver')"));
  });
}
