import 'package:expressdelivery/restaurant_product_editor.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Registra lo que el editor manda al servidor y puede fallar en un grupo.
class _Fake implements ExpressService {
  final calls = <String>[];
  final sentGroupIds = <String?>[];
  final sentOptionIds = <Object?>[];
  final groups = <Map<String, dynamic>>[];
  String? failGroup;

  @override
  Future<Map<String, dynamic>> marketplaceProductEditorSave({
    required String merchantId,
    String? productId,
    required String categoryId,
    required String name,
    required String description,
    required num price,
    required bool active,
    required String imageUrl,
    required bool isFeatured,
    num? promoPrice,
    DateTime? promoStart,
    DateTime? promoEnd,
    String? promoLabel,
  }) async {
    calls.add('save ${productId ?? '-'} $active');
    return {'id': 'p9'};
  }

  @override
  Future<Map<String, dynamic>> marketplaceProductEditorGroupUpsert({
    required String merchantId,
    required String productId,
    String? groupId,
    required String name,
    required bool required,
    required int min,
    required int max,
    required int free,
    required bool active,
    required List<Map<String, dynamic>> options,
  }) async {
    calls.add('grupo $name');
    sentGroupIds.add(groupId);
    sentOptionIds.addAll(options.map((o) => o['id']));
    if (failGroup == name) {
      failGroup = null;
      throw Exception('Sin conexión');
    }
    final id = groupId ?? 'g-$name';
    groups.removeWhere((g) => g['id'] == id);
    groups.add({
      'id': id,
      'name': name,
      'required': required,
      'min_select': min,
      'max_select': max,
      'free_select': free,
      'options': [
        for (var i = 0; i < options.length; i++) {...options[i], 'id': '$id-o$i'},
      ],
    });
    return {'group_id': id, 'groups': groups};
  }

  @override
  Future<void> marketplaceProductEditorSetRecommended(
      String merchantId, String productId, List<String> ids) async {
    calls.add('recomendados $productId ${ids.join(',')}');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError(invocation.memberName.toString());
}

Map<String, dynamic> _data({Map<String, dynamic>? product}) => {
      'feature_enabled': true,
      'currency': 'CLP',
      'product': product,
      'categories': [
        {'id': 'c1', 'name': 'Pizzas'}
      ],
      'groups': <Map<String, dynamic>>[
        if (product != null)
          {
            'id': 'g1',
            'name': 'Tamaño',
            'required': true,
            'min_select': 1,
            'max_select': 1,
            'free_select': 0,
            'options': [
              {'id': 'o1', 'name': 'Personal', 'price_delta': 0, 'active': true}
            ],
          },
      ],
      'recommended_ids': <String>[],
      'other_products': [
        {'id': 'x1', 'name': 'Coca-Cola'}
      ],
    };

/// Abre el editor desde otra pantalla para poder leer con qué se cierra.
Future<List<Object?>> _open(
    WidgetTester tester, _Fake fake, Map<String, dynamic> data) async {
  tester.view.physicalSize = const Size(1280, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final result = <Object?>[];
  await tester.pumpWidget(MaterialApp(
    // La letra de prueba es mucho más ancha que la real: se achica para que
    // los botones quepan como en la app.
    builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: const TextScaler.linear(.7)),
        child: child!),
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () async => result.add(await Navigator.push<bool>(
          context,
          MaterialPageRoute(
            builder: (_) => RestaurantProductEditorPage(
                merchantId: 'm1', data: data, service: fake),
          ),
        )),
        child: const Text('abrir'),
      ),
    ),
  ));
  await tester.tap(find.text('abrir'));
  await tester.pumpAndSettle();
  return result;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _fill(WidgetTester tester) async {
  await tester.enterText(find.widgetWithText(TextField, 'Nombre'), 'Pizza');
  await tester.enterText(
      find.widgetWithText(TextField, 'Precio normal CLP'), '9000');
  await tester.pump();
}

Future<void> _addGroup(WidgetTester tester, String name) async {
  await _tap(tester, find.text('Agregar grupo de opciones'));
  final fields = find.descendant(
      of: find.byType(Dialog), matching: find.byType(TextField));
  await tester.enterText(fields.first, name);
  await _tap(tester, find.text('Agregar opción'));
  // Nombre, mínimo, máximo y luego nombre y precio de la opción.
  await tester.enterText(fields.at(3), 'Opción de $name');
  await _tap(tester, find.text('Guardar grupo'));
}

void main() {
  testWidgets('crear con grupos y recomendado: inactivo primero, activo al final',
      (tester) async {
    final fake = _Fake();
    final result = await _open(tester, fake, _data());
    expect(find.text('Nuevo producto'), findsOneWidget);
    expect(find.text('Productos › Pizzas'), findsOneWidget);
    await _fill(tester);
    await _addGroup(tester, 'Tamaño');
    await _addGroup(tester, 'Masa');
    await _tap(tester, find.text('+ Agregar'));
    await _tap(tester, find.text('Coca-Cola').last);
    expect(fake.calls, isEmpty);

    await _tap(tester, find.text('Crear producto'));

    expect(fake.calls, [
      'save - false',
      'grupo Tamaño',
      'grupo Masa',
      'recomendados p9 x1',
      'save p9 true',
    ]);
    expect(fake.sentGroupIds, [null, null]);
    expect(fake.sentOptionIds, [null, null]);
    expect(result, [true]);
  });

  testWidgets('crear sin grupos ni recomendados guarda una sola vez',
      (tester) async {
    final fake = _Fake();
    final result = await _open(tester, fake, _data());
    await _fill(tester);
    await _tap(tester, find.text('Crear producto'));
    expect(fake.calls, ['save - true']);
    expect(result, [true]);
  });

  testWidgets('si falla el segundo grupo, reintentar no duplica nada',
      (tester) async {
    final fake = _Fake()..failGroup = 'Masa';
    final result = await _open(tester, fake, _data());
    await _fill(tester);
    await _addGroup(tester, 'Tamaño');
    await _addGroup(tester, 'Masa');
    await _tap(tester, find.text('Crear producto'));
    expect(fake.calls, ['save - false', 'grupo Tamaño', 'grupo Masa']);
    expect(find.textContaining('quedó guardado como no disponible'),
        findsOneWidget);
    expect(result, isEmpty);

    fake.calls.clear();
    await _tap(tester, find.text('Crear producto'));
    expect(fake.calls, ['save p9 false', 'grupo Masa', 'save p9 true']);
    expect(result, [true]);
  });

  testWidgets('salir después de un fallo refresca el catálogo', (tester) async {
    final fake = _Fake()..failGroup = 'Tamaño';
    final result = await _open(tester, fake, _data());
    await _fill(tester);
    await _addGroup(tester, 'Tamaño');
    await _tap(tester, find.text('Crear producto'));
    await _tap(tester, find.text('Cancelar'));
    expect(result, [true]);
  });

  testWidgets('al editar, el grupo se guarda en el momento', (tester) async {
    final fake = _Fake();
    await _open(
        tester,
        fake,
        _data(product: {
          'id': 'p1',
          'name': 'Pizza',
          'price': 9000,
          'category_id': 'c1',
          'active': true,
        }));
    await _tap(tester, find.text('Editar ›'));
    await _tap(tester, find.text('Guardar grupo'));
    expect(fake.calls, ['grupo Tamaño']);
    expect(fake.sentGroupIds, ['g1']);
    expect(fake.sentOptionIds, ['o1']);
  });
}
