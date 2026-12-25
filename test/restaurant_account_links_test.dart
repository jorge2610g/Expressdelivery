import 'package:expressdelivery/restaurant_account_links.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Future<List<Uri>> pump(WidgetTester tester, {bool works = true}) async {
    final opened = <Uri>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MerchantAccountLinks(
            open: (uri) async {
              opened.add(uri);
              return works;
            },
          ),
        ),
      ),
    );
    return opened;
  }

  testWidgets('la política abre su página', (tester) async {
    final opened = await pump(tester);
    await tester.tap(find.text('Política de privacidad'));
    await tester.pumpAndSettle();
    expect(opened, [kMerchantPrivacyUrl]);
  });

  testWidgets('eliminar la cuenta explica antes y cancelar no abre nada', (
    tester,
  ) async {
    final opened = await pump(tester);
    await tester.tap(find.text('Eliminar mi cuenta'));
    await tester.pumpAndSettle();
    expect(find.textContaining('máximo de 30 días'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(opened, isEmpty);

    await tester.tap(find.text('Eliminar mi cuenta'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Pedir eliminación'));
    await tester.pumpAndSettle();
    expect(opened, [kMerchantDeleteAccountUrl]);
  });

  testWidgets('si no se puede abrir, dice la dirección', (tester) async {
    await pump(tester, works: false);
    await tester.tap(find.text('Política de privacidad'));
    await tester.pumpAndSettle();
    expect(
      find.textContaining('expressviajes.online/aliados/privacidad/'),
      findsOneWidget,
    );
  });
}
