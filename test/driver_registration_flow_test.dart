import 'dart:convert';
import 'dart:io';

import 'package:expressdelivery/core/account_device_cache.dart';
import 'package:expressdelivery/driver_guided_capture.dart';
import 'package:expressdelivery/driver_registration_kit.dart';
import 'package:expressdelivery/driver_setup.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'design/restaurant_shot_fonts.dart';

const _uid = '11111111-1111-4111-8111-111111111111';
const _draftKey = 'driver_form_draft_v1_$_uid';
final bool _shots = Platform.environment['EXPRESS_GOLDEN'] == '1';

Map<String, dynamic> _service(String key, String name, String type) =>
    {'service_key': key, 'name': name, 'vehicle_type': type};

final _moto = [
  _service('motorcycle', 'Moto Express', 'motorcycle'),
  _service('motorcycle_comfort', 'Moto Plus', 'motorcycle'),
];

/// Servidor de mentira: país, zona, requisitos y lo que se envía.
class _Server {
  String country = 'BO';
  List<Map<String, dynamic>> services = _moto;
  Map<String, dynamic>? socure;
  Map<String, dynamic>? sent;
  List<String> work = ['ride'];
  final List<String> requested = [];
  List<Map<String, dynamic>> photoRequests = [];
  bool photoSaved = false;
  List<Map<String, dynamic>> documents = [];
  String? savedPhoto;
  Map<String, dynamic>? identityParts;

  Map<String, dynamic> _doc(String id, String code, String label, bool selfie) => {
        'id': id,
        'code': code,
        'label': label,
        'country_code': country,
        'required': true,
        'require_number': true,
        'require_front': true,
        'require_back': true,
        'require_selfie': selfie,
        'active': true,
      };

  Object? _answer(http.Request request) {
    final path = request.url.path;
    if (path.contains('/object/list/')) return <Object>[];
    switch (path.split('/').last) {
      case 'driver_kyc_bolivia_review_state':
        return {'review_parts': identityParts};
      case 'my_driver_onboarding_state':
        return {
          'profile': {
            'country_code': country,
            'zone_id': 'z1',
            'profile_photo_path': savedPhoto,
          },
          'documents': documents,
        };
      case 'driver_onboarding_catalog':
        return {
          'registration_allowed': true,
          'countries': [
            {'code': 'BO', 'name': 'Bolivia'},
            {'code': 'CL', 'name': 'Chile'},
          ],
          'zones': [
            {'id': 'z1', 'city': country == 'CL' ? 'Iquique' : 'Trinidad', 'country_code': country},
          ],
          'selected_zone': {'id': 'z1', 'country_code': country},
          'services': services,
          'work_services': work,
          'document_requirements': [
            _doc('id1', 'identity_card', country == 'CL' ? 'Cédula de identidad' : 'Carné de identidad', true),
            if (country == 'CL') _doc('lic1', 'driver_license', 'Licencia de conducir', false),
          ],
        };
      case 'my_driver_work_permissions':
        return [
          for (final key in ['ride', 'parcel', 'market'])
            {
              'service_key': key,
              'status': key == 'ride' ? 'approved' : 'not_requested',
              'enabled': work.contains(key),
              'city': 'Trinidad',
            },
        ];
      case 'request_driver_work_permission':
        requested.add((jsonDecode(request.body) as Map)['p_service_key'] as String);
        return {'status': 'pending'};
      case 'my_socure_docv_state_v1':
        return socure ?? {'available': false};
      case 'my_pending_photo_requests_v1':
        return photoRequests;
      case 'update_my_driver_profile_photo_for_review':
        photoSaved = true;
        return {'ok': true};
      case 'submit_driver_onboarding_v2':
        sent = Map<String, dynamic>.from(jsonDecode(request.body) as Map);
        return {'ok': true};
    }
    return request.method == 'GET' ? <Object>[] : null;
  }

  Future<http.Response> handle(http.Request request) async => http.Response(
        jsonEncode(_answer(request)),
        200,
        headers: {'content-type': 'application/json; charset=utf-8'},
        request: request,
      );
}

var _server = _Server();

String _path(String name) => '$_uid/$name.jpg';

/// Lo que el conductor ya había llenado en este teléfono.
Map<String, dynamic> _draft({bool license = false, bool vehicle = true}) => {
      'saved_at': DateTime.now().millisecondsSinceEpoch,
      'profile_photo_path': _path('documents/id1/selfie-1'),
      'docs': {
        'id1': {
          'number': '7654321',
          'front': _path('documents/id1/front-1'),
          'back': _path('documents/id1/back-1'),
          'selfie': _path('documents/id1/selfie-1'),
        },
        if (license)
          'lic1': {
            'number': '12345678-5',
            'front': _path('documents/lic1/front-1'),
            'back': _path('documents/lic1/back-1'),
            'expiry': '2031-01-03',
          },
      },
      if (vehicle)
        'vehicle': {
          'brand': 'Honda',
          'model': 'CB 125',
          'plate': '1234ABC',
          'year': '2022',
          'color': 'Azul',
          'photos': [_path('vehicle/vehicle-0-1')],
          'services': ['motorcycle'],
        },
    };

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // La cola de caché es global: si nace dentro de una prueba, las demás se quedan esperando.
    await awaitAccountDeviceCacheReady();
    if (_shots) await loadPortalShotFonts();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'http://127.0.0.1:1',
      publishableKey: 'x',
      httpClient: MockClient((request) => _server.handle(request)),
      authOptions: const FlutterAuthClientOptions(
          detectSessionInUri: false, autoRefreshToken: false),
    );
    final claims = base64Url
        .encode(utf8.encode(jsonEncode({'sub': _uid, 'exp': 4102444800})))
        .replaceAll('=', '');
    await Supabase.instance.client.auth.recoverSession(jsonEncode({
      'access_token': 'eyJhbGciOiJIUzI1NiJ9.$claims.x',
      'token_type': 'bearer',
      'refresh_token': 'r',
      'expires_in': 999999,
      'expires_at': 4102444800,
      'user': {
        'id': _uid,
        'aud': 'authenticated',
        'created_at': '2026-01-01T00:00:00Z',
        'app_metadata': <String, dynamic>{},
        'user_metadata': <String, dynamic>{},
      },
    }));
  });

  final results = <Object?>[];

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pump(const Duration(milliseconds: 200));
    }
  }

  Future<void> open(WidgetTester tester,
      {Map<String, dynamic>? draft,
      String? focus,
      Widget? page,
      Size size = const Size(390, 844)}) async {
    results.clear();
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues(
        {if (draft != null) _draftKey: jsonEncode(draft)});
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Center(
          child: TextButton(
            onPressed: () async => results.add(await Navigator.of(context).push<Object?>(
                MaterialPageRoute(
                    builder: (_) => page ?? DriverSetupPage(
                        service: ExpressService(),
                        editExisting: focus != null,
                        focusSection: focus)))),
            child: const Text('abrir'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('abrir'));
    await settle(tester);
  }

  Future<void> close(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 60));
  }

  Future<void> press(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await settle(tester);
  }

  Future<void> next(WidgetTester tester, [String label = 'Continuar']) =>
      press(tester, find.text(label));

  setUp(() {
    _server = _Server();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter.baseflow.com/geolocator'),
            (call) async => switch (call.method) {
                  'checkPermission' => 0,
                  'isLocationServiceEnabled' => false,
                  _ => null,
                });
  });

  test('solo los servicios activos en la zona, sin tarifas ni sombrilla', () {
    List<String> titles(List<String> active) =>
        [for (final o in driverServiceOptions(active)) o.title];
    expect(titles(['ride', 'parcel']), ['Taxi y pasajeros', 'Paquetería y documentos']);
    expect(titles(['market', 'ride', 'parcel']).last, 'Pedidos de restaurantes');
    expect(titles([]), isEmpty);
    final all = [..._moto, _service('delivery', 'Delivery', 'motorcycle'), _service('economy', 'Express', 'car')];
    expect(driverServiceTariffs(['ride'], all, 'motorcycle'), ['motorcycle']);
    expect(driverServiceTariffs(['ride', 'parcel', 'market'], all, 'motorcycle'), ['motorcycle', 'delivery']);
    expect(driverServiceTariffs(['parcel'], all, 'car'), ['economy']);
    expect(driverServiceTariffs([], all, 'car'), isEmpty);
    expect(driverWorkFromTariffs(['motorcycle_comfort', 'delivery']), {'ride', 'parcel'});
  });

  testWidgets('Bolivia: de «Antes de empezar» a «Registro enviado»', (tester) async {
    await open(tester, draft: _draft());
    expect(find.text('Conduce con Express'), findsOneWidget);
    await next(tester, 'Empezar');
    expect(find.text('Paso 1 de 4'), findsOneWidget);
    expect(find.text('¿Dónde vas a conducir?'), findsOneWidget);
    expect(find.text('Taxi y pasajeros'), findsOneWidget);
    expect(find.text('Paquetería y documentos'), findsNothing);
    expect(find.text('Moto Plus'), findsNothing);
    await next(tester);
    expect(find.text('Confirma quién eres'), findsOneWidget);
    await next(tester);
    expect(find.text('Tu vehículo'), findsOneWidget);
    expect(find.text('Azul'), findsOneWidget);
    await next(tester);
    expect(find.text('Revisa antes de enviar'), findsOneWidget);
    expect(find.text('Honda CB 125 2022'), findsOneWidget);
    expect(find.text('3 de 3'), findsOneWidget);

    // Sin marcar la casilla no se envía.
    await next(tester, 'Enviar para aprobación');
    expect(find.text('Confirma que la información es correcta.'), findsOneWidget);
    expect(_server.sent, isNull);

    await press(tester, find.byKey(const Key('driver-confirm')));
    await next(tester, 'Enviar para aprobación');
    expect(find.text('Registro enviado'), findsOneWidget);
    final sent = _server.sent!;
    expect(sent['p_service_keys'], ['motorcycle']);
    expect(sent['p_vehicle_type'], 'motorcycle');
    expect(sent['p_vehicle_year'], 2022);
    expect(sent['p_vehicle_color'], 'Azul');
    expect(sent['p_zone_id'], 'z1');
    expect(sent['p_profile_photo_path'], _path('documents/id1/selfie-1'));
    expect((sent['p_documents'] as List).single['selfie_object_path'],
        sent['p_profile_photo_path']);
    await next(tester, 'Entendido');
    expect(results.single, {'ok': true});
    await close(tester);
  });

  testWidgets('Chile sin Socure: la licencia va aparte y el carné no se repite', (tester) async {
    _server.country = 'CL';
    await open(tester, draft: _draft(license: true));
    await next(tester, 'Empezar');
    expect(find.text('Paso 1 de 5'), findsOneWidget);
    await next(tester);
    await next(tester);
    await next(tester);
    expect(find.text('Tus documentos'), findsOneWidget);
    expect(find.text('Ya la cargaste'), findsOneWidget);
    expect(find.text('Número de la licencia (RUT)'), findsOneWidget);
    expect(find.text('03/01/2031'), findsOneWidget);
    await next(tester);
    await press(tester, find.byKey(const Key('driver-confirm')));
    await next(tester, 'Enviar para aprobación');
    expect(_server.sent!['p_license_number'], '12345678-5');
    expect(_server.sent!['p_documents'], hasLength(2));
    await close(tester);
  });

  testWidgets('Chile con Socure: primero se verifica y las fotos a mano no salen', (tester) async {
    _server
      ..country = 'CL'
      ..socure = {'available': true};
    await open(tester);
    await next(tester, 'Empezar');
    await next(tester);
    expect(find.byKey(const Key('socure-entry')), findsOneWidget);
    expect(find.text('Frente'), findsNothing);
    await next(tester);
    expect(find.text('Primero verifica tu identidad.'), findsOneWidget);
    expect(find.text('Paso 2 de 5'), findsOneWidget);
    await close(tester);
  });

  testWidgets('Socure aprobado: llegan las fotos y el RUT sin escribirlo', (tester) async {
    _server
      ..country = 'CL'
      ..socure = {
        'available': true,
        'status': 'accepted',
        'photos': {
          'front': _path('documents/id1/front-s'),
          'back': _path('documents/id1/back-s'),
          'selfie': _path('documents/id1/selfie-s'),
        },
      };
    await open(tester);
    _server.documents = [
      {'requirement_id': 'id1', 'document_number': '12345678-5'},
    ];
    await next(tester, 'Empezar');
    await next(tester);
    expect(find.text('Identidad verificada'), findsOneWidget);
    expect(find.text('12345678-5'), findsOneWidget);
    await next(tester);
    expect(find.text('Tu vehículo'), findsOneWidget);
    await close(tester);
  });

  testWidgets('«Editar» vuelve a Revisión y la flecha va paso por paso', (tester) async {
    await open(tester, draft: _draft());
    await next(tester, 'Empezar');
    for (var i = 0; i < 3; i++) {
      await next(tester);
    }
    await press(tester, find.byKey(const ValueKey('driver-review-edit-Vehículo')));
    await tester.enterText(find.widgetWithText(TextField, 'Placa'), '');
    await next(tester, 'Guardar');
    expect(find.text('Completa marca, modelo y placa.'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Placa'), '9999XYZ');
    await next(tester, 'Guardar');
    expect(find.text('9999XYZ'), findsOneWidget);

    for (final title in ['Tu vehículo', 'Confirma quién eres', '¿Dónde vas a conducir?', 'Conduce con Express']) {
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(find.text(title), findsOneWidget, reason: title);
    }
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('abrir'), findsOneWidget);
    // Lo escrito queda guardado en el teléfono.
    final saved = (await SharedPreferences.getInstance()).getString(_draftKey)!;
    expect(jsonDecode(saved)['vehicle']['plate'], '9999XYZ');
    await close(tester);
  });

  testWidgets('foto de perfil rechazada: la vieja no sale lista ni se reenvía', (tester) async {
    _server
      ..savedPhoto = _path('profile/profile-1')
      ..photoRequests = [
        {'kind': 'profile', 'label': 'Foto de perfil', 'reason': 'Ponte una polera o camisa.'},
      ];
    await open(tester, focus: 'profile');
    expect(find.text('Ponte una polera o camisa.'), findsOneWidget);
    expect(find.text('Guardar foto de perfil'), findsNothing);
    expect(find.byIcon(Icons.check_rounded), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Tomar otra foto'));
    await settle(tester);
    expect(find.byType(DriverGuidedCapturePage), findsOneWidget);
    expect(_server.photoSaved, isFalse);
    await close(tester);
  });

  group('carnet boliviano y foto de perfil por separado', () {
    const why = 'Sales con audífonos. Quítatelos y toma otra foto.';
    const notDoc = 'La foto no muestra este documento. Toma una del original.';

    void identity({required String sides, required String face}) {
      Map<String, dynamic> part(String slot, String status) => {
            'path': _path('documents/id1/$slot-1'),
            'status': status,
            if (status == 'rejected') 'reason': notDoc,
          };
      final parts = {
        'front': part('front', sides),
        'back': part('back', sides),
        'selfie': part('selfie', 'approved'),
        'profile': {
          'path': _path('profile/profile-1'),
          'status': face,
          if (face == 'rejected') 'reason': why,
        },
      };
      _server
        ..savedPhoto = _path('profile/profile-1')
        ..identityParts = parts
        ..documents = [
          {
            'id': 'd1',
            'requirement_id': 'id1',
            'document_type': 'identity_card',
            'document_number': '7654321',
            'verification_method': 'manual',
            'status': sides == 'rejected' ? 'rejected' : 'verified',
            'front_object_path': _path('documents/id1/front-1'),
            'back_object_path': _path('documents/id1/back-1'),
            'selfie_object_path': _path('documents/id1/selfie-1'),
            'review_parts': parts,
          },
        ];
      if (face == 'rejected') {
        _server.photoRequests = [
          {'kind': 'profile', 'label': 'Foto de perfil', 'reason': why},
        ];
      }
    }

    testWidgets('solo la foto rechazada: el carnet sigue aprobado y la foto tiene su fila',
        (tester) async {
      identity(sides: 'approved', face: 'rejected');
      await open(tester, page: DriverVehicleDocumentsPage(service: ExpressService()));
      await tester.tap(find.text('Ahora no'));
      await settle(tester);
      expect(find.byKey(const ValueKey('photo-request-profile')), findsOneWidget);
      expect(find.text('Tienes 1 cosa por corregir'), findsOneWidget);
      expect(find.text('Tomar otra foto'), findsOneWidget);
      expect(find.text('Frente y reverso'), findsOneWidget);
      expect(find.text('Aprobado'), findsOneWidget);
      expect(find.text('Corregir'), findsNothing);
      await close(tester);
    });

    testWidgets('desde el carnet aprobado, «Tomar otra foto» abre la pantalla que guarda la foto',
        (tester) async {
      identity(sides: 'approved', face: 'rejected');
      await open(tester, focus: 'identity');
      expect(find.text(why), findsOneWidget);
      expect(find.text('Rechazado'), findsNothing); // solo la foto, no el carnet
      await press(tester, find.text('Tomar otra foto'));
      expect(find.textContaining('Se revisa aparte'), findsOneWidget);
      expect(find.widgetWithText(FilledButton, 'Tomar otra foto'), findsOneWidget);
      await close(tester);
    });

    testWidgets('carnet rechazado: en pantalla angosta el motivo ocupa el ancho y los botones van debajo', (tester) async {
      identity(sides: 'rejected', face: 'pending');
      await open(tester, focus: 'identity', size: const Size(320, 1200));
      final reason = find.text(notDoc).first;
      expect(tester.getSize(reason).width, greaterThan(150));
      expect(tester.getTopLeft(find.text('Tomar otra foto').first).dy,
          greaterThan(tester.getBottomLeft(reason).dy));
      expect(find.text('Vencimiento (opcional)'), findsOneWidget);
      expect(find.text('Guardar documentos'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await close(tester);
    });
  });

  testWidgets('registro: la misma lista de la zona; lo elegido se solicita', (tester) async {
    _server.services = [..._moto, _service('delivery', 'Delivery', 'motorcycle')];
    _server.work = ['ride', 'parcel'];
    await open(tester);
    await next(tester, 'Empezar');
    expect(find.byType(DriverOptionCard), findsNWidgets(2));
    expect(find.textContaining('restaurantes'), findsNothing);
    expect(find.text('¿Qué vehículo usas?'), findsNothing);
    await next(tester);
    expect(find.text('Selecciona al menos un servicio activo de la ciudad.'), findsOneWidget);
    await close(tester);
    await open(tester, draft: _draft());
    await next(tester, 'Empezar');
    await press(tester, find.text('Paquetería y documentos'));
    await next(tester);
    await next(tester);
    expect(find.text('Taxi y pasajeros, Paquetería y documentos'), findsOneWidget);
    await next(tester);
    await press(tester, find.byKey(const Key('driver-confirm')));
    await next(tester, 'Enviar para aprobación');
    expect(_server.sent?['p_service_keys'], ['motorcycle', 'delivery']);
    expect(_server.requested, ['parcel']);
    await close(tester);
  });

  testWidgets('con moto y auto en la zona se elige el vehículo', (tester) async {
    _server.services = [..._moto, _service('economy', 'Express', 'car')];
    await open(tester);
    await next(tester, 'Empezar');
    await next(tester);
    expect(find.text('Selecciona el tipo de vehículo que vas a utilizar.'), findsOneWidget);
    await press(tester, find.widgetWithText(ChoiceChip, 'Automóvil'));
    expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Automóvil')).selected, isTrue);
    await close(tester);
  });

  testWidgets('editar el vehículo: solo muestra los servicios aprobados', (tester) async {
    _server.services = [..._moto, _service('delivery', 'Delivery', 'motorcycle')];
    _server.work = ['ride', 'parcel'];
    await open(tester, focus: 'vehicle', size: const Size(320, 1200));
    expect(find.text('Taxi y pasajeros'), findsOneWidget);
    expect(find.text('Aprobado'), findsOneWidget);
    expect(find.byType(Switch), findsNothing);
    expect(find.textContaining('restaurantes'), findsNothing);
    expect(find.textContaining('Moto Express'), findsNothing);
    expect(find.textContaining('Moto Plus'), findsNothing);
    expect(find.text('Paquetería y documentos'), findsNothing);
    expect(find.text('Solicitar'), findsNothing);
    expect(tester.takeException(), isNull);
    await close(tester);
  });

  testWidgets('foto rechazada, color «Otro» y letra grande no se desbordan', (tester) async {
    tester.view.physicalSize = const Size(320, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final color = TextEditingController(text: 'Turquesa');
    addTearDown(color.dispose);
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      home: MediaQuery(
        data: const MediaQueryData(size: Size(320, 1400), textScaler: TextScaler.linear(1.6)),
        child: DriverRegistrationFrame(
          title: 'Perfil',
          index: 1,
          total: 5,
          button: 'Continuar',
          onNext: () {},
          onBack: () {},
          child: Column(children: [
            DriverPair(
              DriverPhotoTile(
                label: 'Foto de perfil',
                icon: Icons.face_rounded,
                path: null,
                problem: 'Sales con camiseta interior o sin mangas. Ponte una polera o camisa.',
                onTap: () => taps++,
              ),
              const DriverPhotoTile(
                  label: 'Reverso', icon: Icons.flip_rounded, path: null, onTap: null),
            ),
            DriverColorPicker(controller: color, onChanged: () {}),
          ]),
        ),
      ),
    ));
    await tester.tap(find.text('Tomar otra foto'));
    expect(taps, 1);
    expect(find.text('¿Qué color?'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('driver-color-Rojo')));
    await tester.pump();
    expect(color.text, 'Rojo');
    expect(tester.takeException(), isNull);
  });

  for (final (name, country, taps) in [
    ('inicio', 'BO', 0),
    ('zona', 'BO', 1),
    ('perfil', 'BO', 2),
    ('vehiculo', 'BO', 3),
    ('documentos', 'CL', 4),
    ('revision', 'CL', 5),
    ('socure', 'CLS', 2),
  ]) {
    testWidgets('captura $name', (tester) async {
      _server.country = country.substring(0, 2);
      if (country == 'CLS') _server.socure = {'available': true};
      await open(tester, draft: _draft(license: true));
      await tester.runAsync(() async {
        for (final image in tester.widgetList<Image>(find.byType(Image))) {
          if (image.image is AssetImage) {
            await precacheImage(image.image, tester.element(find.byType(Scaffold).last));
          }
        }
      });
      for (var i = 0; i < taps; i++) {
        await next(tester, i == 0 ? 'Empezar' : 'Continuar');
      }
      await settle(tester);
      await expectLater(find.byType(MaterialApp),
          matchesGoldenFile('design/goldens/registro_conductor_$name.png'));
      await close(tester);
    }, skip: !_shots);
  }
}
