import 'dart:async';

import 'package:expressdelivery/design/express_skeleton.dart';
import 'package:expressdelivery/restaurant_shell.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  // Un servidor que todavía no contesta.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://localhost',
      publishableKey: 'prueba',
      httpClient: MockClient((_) => Completer<http.Response>().future),
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
        autoRefreshToken: false,
        detectSessionInUri: false,
      ),
    );
  });

  for (final size in const [
    Size(320, 480),
    Size(392, 865),
    Size(900, 700),
    Size(1440, 900)
  ]) {
    testWidgets('panel cargando a ${size.width.toInt()}: cabe y respeta la barra del teléfono',
        (t) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      t.view.padding = const FakeViewPadding(top: 40);
      addTearDown(t.view.reset);
      await t.pumpWidget(const MaterialApp(home: RestaurantPanelSkeleton()));
      await t.pump(const Duration(milliseconds: 300));
      expect(t.takeException(), isNull);
      for (final bone in find.byType(SkeletonBone).evaluate()) {
        final box = bone.renderObject! as RenderBox;
        expect(box.localToGlobal(Offset.zero).dy, greaterThanOrEqualTo(40));
      }
    });
  }

  testWidgets('mientras llegan los datos del local no queda la pantalla vacía',
      (t) async {
    await t.pumpWidget(MaterialApp(
      home: RestaurantPortalShell(
        service: ExpressService(),
        access: const [
          {'merchant_id': 'm1', 'merchant_name': 'Local de prueba'}
        ],
        onLogout: () async {},
      ),
    ));
    expect(find.byType(RestaurantPanelSkeleton), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    // La conexión en vivo reintenta sola: se cierra para no dejar relojes corriendo.
    await t.runAsync(() => Supabase.instance.dispose());
    await t.pump(const Duration(seconds: 30));
  });
}
