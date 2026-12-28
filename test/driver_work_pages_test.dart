import 'package:expressdelivery/driver_championship_page.dart';
import 'package:expressdelivery/driver_documents_view.dart';
import 'package:expressdelivery/driver_photo_reupload_banner.dart';
import 'package:expressdelivery/driver_page_kit.dart';
import 'package:expressdelivery/driver_subscription_page.dart';
import 'package:expressdelivery/driver_work_permissions_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide LocalStorage;

Map<String, dynamic> _championship({bool accepted = true}) => {
      'available': true,
      'rules_accepted': accepted,
      'title': 'Campeonato de diciembre',
      'zone_name': 'Iquique',
      'service_key': '*',
      'currency': 'CLP',
      'first_prize': '100000',
      'goals': {'first': 200, 'second': 160, 'third': 120},
      'my_position': 4,
      'my_rides': 98,
      'my_notices': 142,
      'my_viewed': 120,
      'ends_at': DateTime.now().add(const Duration(days: 8)).toIso8601String(),
      'top_ten': [
        {'position': 1, 'name': 'Mario Q.', 'rides': 141},
        {'position': 4, 'name': 'Pedro', 'rides': 98, 'is_me': true},
      ],
    };

(Map<String, dynamic>, List<Map<String, dynamic>>) _subscription({
  bool enabled = true,
  bool usable = false,
  String currency = 'CLP',
}) =>
    (
      {
        'ok': true,
        'feature_enabled': enabled,
        'provider_enabled': true,
        'payment_provider_key': 'mercado_pago',
        'zone': {'currency_code': currency},
        'state': {
          'usable': usable,
          'plan_name': 'Mensual',
          'expires_at': usable
              ? DateTime.now().add(const Duration(days: 3)).toIso8601String()
              : null,
        },
        'plans': [
          {
            'id': 1,
            'name': 'Semanal',
            'days': 7,
            'amount': 5000,
            'currency_code': currency,
            'benefits': ['Soporte prioritario'],
          },
        ],
      },
      const <Map<String, dynamic>>[],
    );

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      anonKey: 'anon',
      authOptions:
          const FlutterAuthClientOptions(localStorage: EmptyLocalStorage()),
    );
  });

  Future<void> show(WidgetTester tester, Widget page) async {
    tester.view.physicalSize = const Size(400, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: page));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  group('Vehículo y documentos', () {
    Map<String, dynamic> data({
      String license = 'verified',
      List<Map<String, dynamic>> notices = const [],
      Map<String, dynamic> parts = const {},
    }) =>
        {
          'state': {
            'profile': {'city': 'Iquique', 'country_code': 'CL'},
            'vehicle': {'brand': 'Honda', 'model': 'CB', 'plate': 'AB-12'},
            'documents': [
              {
                'document_type': 'identity',
                'verification_method': 'manual',
                'status': 'verified',
              },
              {
                'requirement_id': 'lic',
                'status': license,
                'rejection_reason': 'está borrosa',
              },
            ],
          },
          'catalog': {
            'document_requirements': [
              {'id': 'ci', 'code': 'identity_card', 'label': 'Carnet'},
              {'id': 'lic', 'label': 'Licencia de conducir'},
            ],
          },
          'manual_kyc': {'review_parts': parts},
          'expiry_notices': notices,
        };

    testWidgets('cada fila abre su formulario', (tester) async {
      final opened = <String>[];
      await show(
        tester,
        DriverPage(
          title: 'x',
          tabBar: false,
          children: driverDocumentsContent(
            data(),
            onOpen: (section, {step = 0, requirementId}) =>
                opened.add('$section:$step:${requirementId ?? ''}'),
          ),
        ),
      );
      // El carnet solo sale en su propia fila.
      expect(find.text('Carnet'), findsNothing);
      for (final row in [
        'Documento de identidad',
        'Datos del vehículo',
        'Licencia de conducir',
        'País y zona',
      ]) {
        await tester.tap(find.text(row));
      }
      expect(opened,
          ['identity:1:', 'vehicle:2:', 'documents:3:lic', 'location:0:']);
    });

    testWidgets('con una foto pedida otra vez, dice cuál y no «en revisión»', (tester) async {
      final opened = <String>[];
      Future<void> page(List<DriverPhotoRequest> photos, {String license = 'verified'}) => show(
            tester,
            DriverPage(
              title: 'x',
              tabBar: false,
              children: driverDocumentsContent(
                {
                  ...data(license: license),
                  'state': {
                    ...data(license: license)['state'] as Map,
                    'profile': {
                      ...(data()['state'] as Map)['profile'] as Map,
                      'approval_status': 'pending',
                      'onboarding_completed_at': '2026-09-30T00:00:00Z',
                    },
                  },
                  'photo_requests': photos,
                },
                onOpen: (_, {step = 0, requirementId}) {},
                onPhoto: (photo) => opened.add(photo.kind),
              ),
            ),
          );
      await page(const []);
      expect(find.text('Tus documentos siguen en revisión'), findsOneWidget);
      await page(const [
        DriverPhotoRequest(kind: 'profile', label: 'Foto de perfil', reason: 'Ponte una polera o camisa.'),
      ]);
      expect(find.text('Tus documentos siguen en revisión'), findsNothing);
      expect(find.text('Ponte una polera o camisa.'), findsOneWidget);
      expect(find.text('Frente y reverso'), findsOneWidget);
      await tester.tap(find.text('Tomar otra foto'));
      expect(opened, ['profile']);
      await page(const [], license: 'rejected');
      expect(find.text('Tus documentos siguen en revisión'), findsNothing);
    });

    testWidgets('dice qué se rechazó y qué está vencido', (tester) async {
      await show(
        tester,
        DriverPage(
          title: 'x',
          tabBar: false,
          children: driverDocumentsContent(
            data(
              license: 'rejected',
              parts: {
                'front': {'status': 'approved'},
                'back': {'status': 'rejected'},
                'selfie': {'status': 'approved'},
              },
              notices: [
                {
                  'requirement_id': 'otro',
                  'label': 'SOA',
                  'expired': true,
                  'days_left': -2,
                },
              ],
            ),
            onOpen: (_, {step = 0, requirementId}) {},
          ),
        ),
      );
      expect(find.text('Rechazado: reverso'), findsOneWidget);
      expect(find.text('está borrosa'), findsOneWidget);
      expect(find.text('Tienes 2 cosas por corregir'), findsOneWidget);
      expect(find.text('Subir de nuevo'), findsOneWidget);
      expect(find.text('Documento vencido'), findsOneWidget);
    });
  });

  testWidgets('servicios: solo se piden los que faltan', (tester) async {
    await show(
      tester,
      DriverWorkPermissionsPage(
        loader: () async => [
          {
            'service_key': 'ride',
            'city': 'Trinidad',
            'status': 'approved',
            'enabled': true,
          },
          {
            'service_key': 'parcel',
            'city': 'Trinidad',
            'status': 'not_requested',
            'enabled': true,
          },
          {
            'service_key': 'market',
            'city': 'Trinidad',
            'status': 'approved',
            'enabled': false,
          },
        ],
      ),
    );
    // Es el único aprobado: no se puede apagar.
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(find.textContaining('Deja al menos un servicio encendido'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    expect(find.text('Pedidos de restaurantes'), findsNothing);
    expect(find.text('Enviar solicitud'), findsNothing);
    await tester.tap(find.text('Solicitar'));
    await tester.pumpAndSettle();
    expect(find.text('Solicitar Paquetería y documentos'), findsOneWidget);
    expect(find.text('Enviar solicitud'), findsOneWidget);
  });

  testWidgets('servicios: con dos aprobados se apaga uno; si falla, vuelve',
      (tester) async {
    await show(
      tester,
      DriverWorkPermissionsPage(
        loader: () async => [
          for (final key in ['ride', 'parcel'])
            {
              'service_key': key,
              'city': 'Trinidad',
              'status': 'approved',
              'enabled': true,
              'on': key == 'ride',
            },
        ],
      ),
    );
    final parcel = find.byKey(const ValueKey('driver-work-parcel'));
    expect(find.text('Apagado'), findsOneWidget);
    await tester.tap(parcel);
    await tester.pumpAndSettle();
    // Sin servidor en la prueba: el interruptor vuelve a como estaba.
    expect(find.text('Apagado'), findsOneWidget);
    expect(find.textContaining('No se pudo cambiar este servicio'), findsOneWidget);
  });

  testWidgets('campeonato: hay que aceptar las reglas antes de participar',
      (tester) async {
    var accepted = false;
    await show(
      tester,
      DriverChampionshipPage(
        loader: () async => _championship(accepted: accepted),
        accept: () async => accepted = true,
      ),
    );
    await tester.tap(find.text('Aceptar y participar'));
    await tester.pumpAndSettle();
    expect(accepted, isFalse);
    await tester
        .tap(find.text('He leído y acepto las reglas del campeonato.'));
    await tester.pump();
    await tester.tap(find.text('Aceptar y participar'));
    await tester.pumpAndSettle();
    expect(accepted, isTrue);
    expect(find.text('Vas en el puesto 4'), findsOneWidget);
    expect(find.text('4. Tú'), findsOneWidget);
    await tester.tap(find.text('Premios y reglas'));
    await tester.pumpAndSettle();
    expect(find.text('Premio por anunciar'), findsNWidgets(2));
  });

  testWidgets('suscripción: comprar abre el pago con sus dos medios',
      (tester) async {
    await show(tester,
        DriverSubscriptionPage(loader: () async => _subscription()));
    expect(find.text('Sin suscripción activa'), findsOneWidget);
    expect(find.text('Soporte prioritario'), findsOneWidget);
    await tester.tap(find.text('Comprar Semanal'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Pagar suscripción'), findsOneWidget);
    expect(find.text('Billetera Express'), findsOneWidget);
    expect(find.text('Mercado Pago'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('en Bolivia se llama plan y activo muestra la cuenta atrás',
      (tester) async {
    await show(
        tester,
        DriverSubscriptionPage(
            loader: () async =>
                _subscription(usable: true, currency: 'BOB')));
    expect(find.text('Activo'), findsOneWidget);
    expect(find.text('Elige tu plan'), findsOneWidget);
    expect(find.text('Seg'), findsOneWidget);
    expect(find.textContaining('uscripci'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sin suscripciones en la ciudad no se ofrece ningún plan',
      (tester) async {
    await show(tester,
        DriverSubscriptionPage(loader: () async => _subscription(enabled: false)));
    expect(find.text('No hay suscripciones por ahora'), findsOneWidget);
    expect(find.textContaining('Comprar'), findsNothing);
    expect(find.text('Historial de pagos'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
