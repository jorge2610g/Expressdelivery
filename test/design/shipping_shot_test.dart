import 'dart:io';

import 'package:expressdelivery/design/express_tokens.dart';
import 'package:expressdelivery/restaurant_shell.dart';
import 'package:expressdelivery/restaurant_ui.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../shipping_fake.dart';
import 'restaurant_shot_fonts.dart';

/// Capturas del módulo de envíos junto a su pantalla J de la maqueta; solo con
/// EXPRESS_GOLDEN=1.
final bool _skipShots = Platform.environment['EXPRESS_GOLDEN'] != '1';

void main() {
  if (_skipShots) return;
  setUpAll(() async {
    await loadPortalShotFonts();
    ExpressType.family = 'Roboto';
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
        url: 'http://127.0.0.1:1',
        publishableKey: 'x',
        authOptions: const FlutterAuthClientOptions(detectSessionInUri: false));
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder.first);
    await tester.pump();
    await tester.tap(finder.first);
    await settle(tester);
  }

  Finder field(String label) => find.byWidgetPredicate((w) =>
      w is TextField &&
      (w.decoration?.labelText == label || w.decoration?.hintText == label));

  Future<void> fill(WidgetTester tester) async {
    await tester.enterText(field('Dirección de entrega *'), 'Panamericana');
    await settle(tester);
    await tap(tester, find.widgetWithText(ListTile, 'Av. Panamericana 850, Trinidad'));
    await tester.enterText(
        field('Referencia (opcional)'), 'Portón verde, frente a la cancha');
    await tester.enterText(field('Nombre de quien recibe *'), 'Sofía Montero Aguilera');
    await tester.enterText(field('Teléfono de quien recibe *'), '+591 718 33204');
    await tester.enterText(field('Descripción corta *'), 'Repuesto de motor');
    await tester.enterText(
        field('Nota para el repartidor (opcional)'), 'Frágil, no voltear');
  }

  Future<void> openCode(WidgetTester tester, String code, [String? filter]) async {
    if (filter != null) await tap(tester, find.textContaining(filter));
    await tap(tester, find.text('#$code'));
  }

  // (maqueta, sección, alto web, alto teléfono, pasos)
  final shots = <(
    String,
    RestaurantSection,
    double,
    double,
    Future<void> Function(WidgetTester, bool wide)?
  )>[
    ('J1', RestaurantSection.home, 900, 844, null),
    ('J2', RestaurantSection.home, 900, 844, null),
    ('J3', RestaurantSection.newShipment, 1900, 1900, null),
    ('J4', RestaurantSection.newShipment, 900, 844, (t, w) async {
      await fill(t);
      await settle(t);
      // Como la maqueta: el teléfono baja al resumen; en la web se ve desde arriba.
      if (!w) await t.ensureVisible(find.text('Pedir repartidor'));
      if (w) await t.drag(find.text('¿Quién lo recibe?'), const Offset(0, 2000));
      await settle(t);
    }),
    ('J5', RestaurantSection.newShipment, 1500, 1500, (t, w) async {
      await tap(t, find.text('Otra dirección'));
      await t.enterText(
          field('Dirección de recogida *'), 'Calle Nicolás Suárez 118, Trinidad');
      await settle(t);
      await tap(t,
          find.widgetWithText(ListTile, 'Calle Nicolás Suárez 118, Trinidad'));
      await t.enterText(field('Quién entrega *'), 'Roberto Áñez Justiniano');
      await t.enterText(field('Teléfono de quien entrega *'), '+591 763 20418');
      await settle(t);
    }),
    ('J6', RestaurantSection.newShipment, 2100, 2100, (t, w) async {
      await fill(t);
      await tap(t, find.text('Lo paga el destinatario'));
      await tap(t, find.byType(RSwitch));
      await t.enterText(field('Valor del paquete (Bs) *'), '180');
      await settle(t);
    }),
    ('J7', RestaurantSection.shipments, 900, 844, null),
    ('J8', RestaurantSection.shipments, 900, 844,
        (t, w) async => openCode(t, 'EN-1042')),
    ('J9', RestaurantSection.shipments, 900, 844,
        (t, w) async => openCode(t, 'EN-1041')),
    ('J10', RestaurantSection.shipments, 1900, 1900,
        (t, w) async => openCode(t, 'EN-1040')),
    ('J11', RestaurantSection.shipments, 2100, 2100,
        (t, w) async => openCode(t, 'EN-1038', 'Entregados · ')),
    ('J11-sin-foto', RestaurantSection.shipments, 2100, 2100,
        (t, w) async => openCode(t, 'EN-1037', 'Entregados · ')),
    ('J11-app-anterior', RestaurantSection.shipments, 2100, 2100,
        (t, w) async => openCode(t, 'EN-1035', 'Entregados · ')),
    ('J11-foto-grande', RestaurantSection.shipments, 900, 844, (t, w) async {
      await openCode(t, 'EN-1038', 'Entregados · ');
      await tap(
          t,
          find.descendant(
              of: find.byKey(const ValueKey('foto-Al recoger')),
              matching: find.byType(AspectRatio)));
      expect(find.byType(InteractiveViewer), findsOneWidget);
    }),
    ('J12', RestaurantSection.shipments, 900, 844, (t, w) async {
      await openCode(t, 'EN-1040');
      await tap(t, find.text('Compartir seguimiento'));
    }),
    ('J14', RestaurantSection.shipments, 900, 844, (t, w) async {
      await openCode(t, 'EN-1040');
      await tap(t, find.textContaining('Chat · '));
    }),
    ('J15', RestaurantSection.addresses, 900, 844, null),
    ('J16', RestaurantSection.addresses, 900, 844,
        (t, w) async => tap(t, find.byTooltip('Editar').last)),
    ('J17', RestaurantSection.reports, 1100, 1100, null),
    ('J18', RestaurantSection.profile, 1200, 1200, null),
    ('J19', RestaurantSection.home, 900, 844, (t, w) async {
      if (!w) await tap(t, find.byTooltip('Open navigation menu'));
    }),
    ('J20', RestaurantSection.shipments, 900, 844,
        (t, w) async => openCode(t, 'EN-1033', 'Cancelados · ')),
  ];

  for (final (name, section, webHeight, phoneHeight, steps) in shots) {
    for (final wide in [true, false]) {
      final suffix = wide ? 'web' : 'tel';
      shotWidgets('envíos · $name $suffix', (tester) async {
        final size = wide ? Size(1440, webHeight) : Size(390, phoneHeight);
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        await tester.pumpWidget(MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: RUi.theme(),
          home: RestaurantPortalShell(
            service: ExpressService(),
            access: const [
              {'merchant_id': 'm1', 'merchant_name': 'Envíos Rápidos Trinidad'}
            ],
            onLogout: () async {},
            debugState: const {
              'role': 'owner',
              'merchant': {'category_key': 'companies'},
            },
            debugProfile: fakeProfile,
            debugOrders: const [],
            debugSection: section,
            shipping: (FakeShipping()..empty = name == 'J2').deps(),
          ),
        ));
        await settle(tester);
        await steps?.call(tester, wide);
        await expectLater(find.byType(MaterialApp),
            matchesGoldenFile('goldens/envios_${name}_$suffix.png'));
        await tester.pumpWidget(const SizedBox());
        await tester.pump(const Duration(seconds: 30));
      });
    }
  }
}
