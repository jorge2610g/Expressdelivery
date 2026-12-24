import 'package:expressdelivery/edit_profile_dialog.dart';
import 'package:expressdelivery/edit_profile_flow.dart';
import 'package:expressdelivery/passenger_support_pages.dart';
import 'package:expressdelivery/saved_addresses_page.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class _Fake implements ExpressService {
  _Fake({
    this.avisos = const [],
    this.unread = 0,
    this.failAvisos = false,
    this.places = const [],
    this.phoneTaken = false,
  });
  List<Map<String, dynamic>> avisos;
  int unread;
  bool failAvisos;
  List<Map<String, dynamic>> places;
  bool phoneTaken;
  final read = <String>[];
  final profileCalls = <Map<String, String?>>[];
  final ratings = <int>[];

  @override
  String get userId => 'u1';
  @override
  String get runtimeChannel => 'preview';
  @override
  Future<List<Map<String, dynamic>>> myAnnouncements() async {
    if (failAvisos) throw StateError('x');
    return avisos;
  }

  @override
  Future<int> unreadAnnouncementsCount() async => unread;
  @override
  Future<void> markAnnouncementRead(String id) async => read.add(id);
  @override
  Future<List<Map<String, dynamic>>> savedAddresses() async => places;
  List<Map<String, dynamic>> contacts = [
    {'id': 'c1', 'name': 'Ana', 'phone': '+56911112222'},
  ];
  @override
  Future<List<Map<String, dynamic>>> trustedContacts() async => contacts;
  @override
  Future<Map<String, dynamic>?> myUser({bool forceRefresh = false}) async =>
      {'phone': '+56900000000'};
  @override
  Future<void> updateTrustedContact({
    required String id,
    required String name,
    required String phone,
  }) async => contacts = [
    {'id': id, 'name': name, 'phone': phone},
  ];
  @override
  Future<void> deleteTrustedContact(String id) async => contacts = [];
  @override
  Future<bool> phoneIsRegistered(String phone) async => phoneTaken;
  @override
  Future<bool> updateProfile({
    String? fullName,
    String? phone,
    String? avatarUrl,
  }) async {
    profileCalls.add({'name': fullName, 'phone': phone});
    return true;
  }

  @override
  Future<void> submitRating({
    String? tripId,
    String? deliveryId,
    required String toUserId,
    required int score,
    String? comment,
  }) async => ratings.add(score);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Map<String, dynamic> _aviso(String id, String cat, {bool read = false}) => {
  'id': id,
  'category': cat,
  'title': 'Titulo $id',
  'body': 'Cuerpo $id',
  'is_read': read,
  'publish_at': '2026-12-21T10:00:00Z',
};

Future<void> _pump(
  WidgetTester t,
  Widget child, {
  Size size = const Size(390, 844),
  double scale = 1,
}) async {
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(
    MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
        child: child,
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(
      url: 'https://example.supabase.co',
      publishableKey: 'anon',
      authOptions: const FlutterAuthClientOptions(
        localStorage: EmptyLocalStorage(),
      ),
    );
  });

  testWidgets('campana: contador rojo y onTap propio', (t) async {
    var taps = 0;
    await _pump(
      t,
      Scaffold(
        body: Center(
          child: PassengerBellButton(
            service: _Fake(unread: 3),
            onTap: () => taps++,
          ),
        ),
      ),
    );
    expect(find.text('3'), findsOneWidget);
    expect(t.getSize(find.byType(PassengerBellButton)), const Size(44, 44));
    await t.tap(find.byType(PassengerBellButton));
    expect(taps, 1);
  });

  testWidgets('campana sin avisos no muestra contador y abre Avisos', (
    t,
  ) async {
    await _pump(
      t,
      Scaffold(
        body: Center(child: PassengerBellButton(service: _Fake())),
      ),
    );
    expect(find.text('0'), findsNothing);
    await t.tap(find.byType(PassengerBellButton));
    await t.pumpAndSettle();
    expect(find.text('No tienes avisos'), findsOneWidget);
  });

  testWidgets('Avisos: lista, filtro por hoja y abrir marca como leído', (
    t,
  ) async {
    final svc = _Fake(
      avisos: [
        _aviso('a', 'importante'),
        _aviso('b', 'promo', read: true),
        _aviso('c', 'cupon'),
      ],
    );
    await _pump(t, PassengerAvisosPage(service: svc));
    expect(find.text('Titulo a'), findsOneWidget);
    expect(find.text('Importante'), findsOneWidget);
    expect(find.text('Promoción'), findsOneWidget);
    expect(find.text('Cupón'), findsOneWidget);
    // Los seis botones de filtro ya no están sueltos: van en la hoja.
    expect(find.text('Sin leer'), findsNothing);
    await t.tap(find.byTooltip('Elegir qué avisos ver'));
    await t.pumpAndSettle();
    expect(find.text('¿Qué avisos quieres ver?'), findsOneWidget);
    await t.tap(find.text('Promociones'));
    await t.pumpAndSettle();
    expect(find.text('Titulo b'), findsOneWidget);
    expect(find.text('Titulo a'), findsNothing);
    await t.tap(find.byTooltip('Elegir qué avisos ver'));
    await t.pumpAndSettle();
    await t.tap(find.text('Todos'));
    await t.pumpAndSettle();
    await t.tap(find.text('Titulo c'));
    await t.pumpAndSettle();
    expect(svc.read, ['c']);
    expect(find.text('Cuerpo c'), findsOneWidget);
  });

  testWidgets('Avisos: vacío, filtro vacío y error con Reintentar', (t) async {
    final svc = _Fake(failAvisos: true);
    await _pump(t, PassengerAvisosPage(service: svc));
    expect(find.text('No se pudieron cargar los avisos.'), findsOneWidget);
    svc.failAvisos = false;
    await t.tap(find.text('Reintentar'));
    await t.pumpAndSettle();
    expect(find.text('No tienes avisos'), findsOneWidget);
    expect(
      find.text(
        'Aquí verás promociones, cupones, eventos y novedades de Express.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Avisos: abre el aviso pedido o dice que ya no está', (t) async {
    final svc = _Fake(avisos: [_aviso('z', 'evento')]);
    await _pump(t, PassengerAvisosPage(service: svc, openAvisoId: 'z'));
    expect(find.text('Cuerpo z'), findsOneWidget);
    await _pump(
      t,
      PassengerAvisosPage(key: UniqueKey(), service: svc, openAvisoId: 'no'),
    );
    expect(find.text('Este aviso ya no está disponible.'), findsOneWidget);
  });

  testWidgets('Avisos y Ayuda no se desbordan en 320 px con texto a 1.3', (
    t,
  ) async {
    final svc = _Fake(avisos: [_aviso('a', 'importante')]);
    await _pump(
      t,
      PassengerAvisosPage(service: svc),
      size: const Size(320, 640),
      scale: 1.3,
    );
    expect(t.takeException(), isNull);
    await _pump(
      t,
      PassengerSupportPage(service: svc),
      size: const Size(320, 640),
      scale: 1.3,
    );
    await t.tap(find.text('¿Cómo pido un viaje?'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('Ayuda y soporte: preguntas, última respuesta y Legal', (
    t,
  ) async {
    await _pump(t, PassengerSupportPage(service: _Fake()));
    expect(find.text('¿Necesitas ayuda?'), findsOneWidget);
    expect(find.text('Contactar soporte'), findsOneWidget);
    await t.tap(find.text('¿Dónde veo mis viajes anteriores?'));
    await t.pumpAndSettle();
    expect(
      find.textContaining('Abre Perfil → Historial o la pestaña'),
      findsOneWidget,
    );
    await t.drag(find.byType(ListView), const Offset(0, -400));
    await t.pumpAndSettle();
    await t.tap(find.text('Privacidad'));
    await t.pumpAndSettle();
    expect(find.text('Cerrar'), findsOneWidget);
  });

  testWidgets('Calificar: 5 estrellas marcadas y se envía la nota', (t) async {
    final svc = _Fake();
    await _pump(
      t,
      Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () => showDialog<bool>(
              context: c,
              builder: (_) => PassengerRateDialog(
                service: svc,
                tripId: 't1',
                toUserId: 'd1',
              ),
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    expect(find.text('Califica al conductor'), findsOneWidget);
    expect(find.byIcon(Icons.star), findsNWidgets(5));
    await t.tap(find.byTooltip('3 estrellas'));
    await t.pump();
    expect(find.byIcon(Icons.star), findsNWidgets(3));
    await t.tap(find.text('Enviar'));
    await t.pumpAndSettle();
    expect(svc.ratings, [3]);
  });

  test('rangos de calificación', () {
    expect(passengerRatingRange(0, 0), 'Sin rango todavía');
    expect(passengerRatingRange(3, 4.8), 'Excelente');
    expect(passengerRatingRange(3, 4.5), 'Muy buena');
    expect(passengerRatingRange(3, 4.0), 'Buena');
    expect(passengerRatingRange(3, 3.0), 'En desarrollo');
    expect(passengerRatingRange(3, 2.9), 'Necesita mejorar');
  });

  testWidgets('Lugares: Casa y Trabajo arriba con Agregar y otros debajo', (
    t,
  ) async {
    final svc = _Fake(
      places: [
        {
          'id': '3',
          'label': 'Casa de mamá',
          'address': 'Vivar 830',
          'latitude': 1.0,
          'longitude': 2.0,
        },
        {
          'id': '1',
          'label': 'Casa',
          'address': 'Bolívar 471',
          'latitude': 1.0,
          'longitude': 2.0,
        },
      ],
    );
    await _pump(t, SavedAddressesPage(service: svc));
    expect(find.text('Lugares guardados'), findsOneWidget);
    expect(find.text('Bolívar 471'), findsOneWidget);
    expect(find.text('Trabajo'), findsOneWidget);
    expect(find.text('Agregar'), findsOneWidget);
    expect(find.text('Otros lugares'), findsOneWidget);
    expect(find.text('Casa de mamá'), findsOneWidget);
    expect(find.text('Agregar lugar'), findsOneWidget);
  });

  testWidgets('Lugares: opciones, Casa no cambia de nombre y onGo', (t) async {
    Map<String, dynamic>? went;
    final svc = _Fake(
      places: [
        {
          'id': '1',
          'label': 'Casa',
          'address': 'Bolívar 471',
          'latitude': 1.0,
          'longitude': 2.0,
        },
        {
          'id': '3',
          'label': 'Gimnasio',
          'address': 'Vivar 830',
          'latitude': 1.0,
          'longitude': 2.0,
        },
      ],
    );
    await _pump(t, SavedAddressesPage(service: svc, onGo: (p) => went = p));
    await t.tap(find.byTooltip('Opciones de Casa'));
    await t.pumpAndSettle();
    expect(find.text('Ir a este lugar'), findsOneWidget);
    expect(find.text('Cambiar nombre'), findsNothing);
    expect(find.text('Cambiar ubicación'), findsOneWidget);
    await t.tap(find.text('Ir a este lugar'));
    await t.pumpAndSettle();
    expect(went?['label'], 'Casa');
    await t.tap(find.byTooltip('Opciones de Gimnasio'));
    await t.pumpAndSettle();
    expect(find.text('Cambiar nombre'), findsOneWidget);
    expect(find.text('Eliminar'), findsOneWidget);
  });

  testWidgets('Lugares: seleccionable devuelve la fila', (t) async {
    final row = {
      'id': '1',
      'label': 'Casa',
      'address': 'Bolívar 471',
      'latitude': 1.0,
      'longitude': 2.0,
    };
    Object? popped;
    await t.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () async => popped = await Navigator.push<Object>(
              c,
              MaterialPageRoute(
                builder: (_) => SavedAddressesPage(
                  service: _Fake(places: [row]),
                  selectable: true,
                ),
              ),
            ),
            child: const Text('ir'),
          ),
        ),
      ),
    );
    await t.tap(find.text('ir'));
    await t.pumpAndSettle();
    expect(find.text('Elige tu destino'), findsOneWidget);
    await t.tap(find.text('Bolívar 471'));
    await t.pumpAndSettle();
    expect(popped, row);
  });

  testWidgets('Editar perfil: el error queda dentro de la ventana', (t) async {
    ExpressProfileEdit? result;
    await _pump(
      t,
      Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () async => result = await showExpressEditProfileDialog(
              c,
              initialName: 'Juan Soto',
              initialPhone: '12345678',
              initialDial: '+591',
              passenger: true,
              onSubmit: (e) async =>
                  e.phone == '12345678' ? 'Este número ya está.' : null,
            ),
            child: const Text('abrir'),
          ),
        ),
      ),
    );
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(find.text('Este número ya está.'), findsOneWidget);
    expect(find.text('Editar perfil'), findsOneWidget);
    expect(find.text('Juan Soto'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('edit-profile-phone')), '999');
    await t.pump();
    expect(find.text('Este número ya está.'), findsNothing);
    await t.enterText(
      find.byKey(const ValueKey('edit-profile-phone')),
      '87654321',
    );
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(find.text('Editar perfil'), findsNothing);
    expect(result?.phone, '87654321');
  });

  group('saveProfileEdit', () {
    Future<ProfileSaveOutcome> run(
      WidgetTester t,
      _Fake svc,
      ExpressProfileEdit edit,
      Map<String, dynamic> user, {
      bool verified = true,
    }) async {
      late ProfileSaveOutcome out;
      await t.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (c) => TextButton(
              onPressed: () async => out = await saveProfileEdit(
                c,
                svc,
                edit,
                user: user,
                verifier: (_, _) async => verified,
              ),
              child: const Text('go'),
            ),
          ),
        ),
      );
      await t.tap(find.text('go'));
      await t.pumpAndSettle();
      return out;
    }

    const user = {'full_name': 'Juan', 'phone': '+59111111111'};

    testWidgets('datos inválidos', (t) async {
      final out = await run(
        t,
        _Fake(),
        const ExpressProfileEdit(name: '', dial: '+591', phone: '12'),
        user,
      );
      expect(out.error, 'Escribe un nombre y un teléfono válidos.');
    });

    testWidgets('sin cambios solo se cierra', (t) async {
      final svc = _Fake();
      final out = await run(
        t,
        svc,
        const ExpressProfileEdit(name: 'Juan', dial: '+591', phone: '11111111'),
        user,
      );
      expect(out.error, isNull);
      expect(out.notice, isNull);
      expect(svc.profileCalls, isEmpty);
    });

    testWidgets('solo nombre: Perfil actualizado.', (t) async {
      final svc = _Fake();
      final out = await run(
        t,
        svc,
        const ExpressProfileEdit(
          name: 'Pedro',
          dial: '+591',
          phone: '11111111',
        ),
        user,
      );
      expect(out.notice, 'Perfil actualizado.');
    });

    testWidgets('número en uso: error y no se guarda nada', (t) async {
      final svc = _Fake(phoneTaken: true);
      final out = await run(
        t,
        svc,
        const ExpressProfileEdit(
          name: 'Pedro',
          dial: '+591',
          phone: '22222222',
        ),
        user,
      );
      expect(out.error, contains('ya está registrado en otra cuenta'));
      expect(svc.profileCalls, isEmpty);
    });

    testWidgets('cerrar la verificación conserva el nombre', (t) async {
      final svc = _Fake();
      final out = await run(
        t,
        svc,
        const ExpressProfileEdit(
          name: 'Pedro',
          dial: '+591',
          phone: '22222222',
        ),
        user,
        verified: false,
      );
      expect(
        out.notice,
        'Nombre actualizado. Tu número sigue siendo el mismo.',
      );
      expect(svc.profileCalls.single['name'], 'Pedro');
      expect(svc.profileCalls.single['phone'], isNull);
    });

    testWidgets('cerrar la verificación sin cambiar el nombre', (t) async {
      final out = await run(
        t,
        _Fake(),
        const ExpressProfileEdit(name: 'Juan', dial: '+591', phone: '22222222'),
        user,
        verified: false,
      );
      expect(out.notice, 'Tu número sigue siendo el mismo.');
    });
  });

  testWidgets('Contactos de confianza: cambiar y borrar', (t) async {
    final svc = _Fake();
    await _pump(t, PassengerContactsPage(service: svc));
    await t.tap(find.byTooltip('Cambiar contacto'));
    await t.pumpAndSettle();
    expect(find.text('Ana'), findsNWidgets(2));
    await t.enterText(find.byType(TextField).first, 'Ana María');
    await t.tap(find.text('Guardar'));
    await t.pumpAndSettle();
    expect(svc.contacts.single['name'], 'Ana María');
    expect(svc.contacts.single['phone'], '+56911112222');

    await t.tap(find.byTooltip('Borrar contacto'));
    await t.pumpAndSettle();
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(svc.contacts, hasLength(1));
    await t.tap(find.byTooltip('Borrar contacto'));
    await t.pumpAndSettle();
    await t.tap(find.text('Borrar'));
    await t.pumpAndSettle();
    expect(svc.contacts, isEmpty);
    expect(find.text('Todavía no tienes contactos guardados.'), findsOneWidget);
  });
}
