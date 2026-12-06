import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expressdelivery/driver_document_preview.dart';

void main() {
  test('solo las imágenes se previsualizan', () {
    expect(isDriverDocumentImagePath('u/documents/a/front-1.jpg'), isTrue);
    expect(isDriverDocumentImagePath('u/x/front-1.PNG'), isTrue);
    expect(isDriverDocumentImagePath('u/x/front-1.webp'), isTrue);
    expect(isDriverDocumentImagePath('u/x/licencia.pdf'), isFalse);
    expect(isDriverDocumentImagePath(null), isFalse);
  });

  testWidgets('barra de resumen muestra aprobados y total', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: DriverDocumentsSummaryBar(approved: 1, total: 7)),
    ));
    expect(find.text('1 de 7 documentos aprobados'), findsOneWidget);
    final bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator));
    expect(bar.value, closeTo(1 / 7, 0.001));
  });

  testWidgets('miniatura de PDF muestra ícono de archivo', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: DriverDocumentThumbnail(
          path: 'u/x/licencia.pdf',
          emptyIcon: Icons.badge_outlined,
        ),
      ),
    ));
    expect(find.byIcon(Icons.insert_drive_file_outlined), findsOneWidget);
  });

  testWidgets('visor: tira de miniaturas, zoom y reemplazar', (tester) async {
    var replaced = 0;
    String? last;
    final items = [
      DriverDocumentPreviewItem(
        title: 'Cédula de identidad · Frente',
        path: 'u/a/front-1.jpg',
        statusLabel: 'Aprobado',
        statusColor: Colors.green,
      ),
      DriverDocumentPreviewItem(
        title: 'Foto de perfil',
        path: 'u/b/selfie-1.jpg',
        statusLabel: 'Rechazado',
        statusColor: Colors.red,
        rejectionReason: 'la foto salió borrosa',
        onReplace: () => replaced++,
      ),
    ];
    await tester.pumpWidget(MaterialApp(
      home: DriverDocumentPreviewPage(
        items: items,
        resolver: (p) async {
          last = p;
          return 'https://example.invalid/$p';
        },
      ),
    ));
    await tester.pump();
    expect(find.text('Cédula de identidad · Frente'), findsOneWidget);
    expect(find.text('100%'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    // Reemplazar está desactivado en el primero.
    expect(
      tester.widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Reemplazar foto')).onPressed,
      isNull,
    );
    await tester.tap(find.bySemanticsLabel('Foto de perfil'));
    await tester.pump();
    await tester.pump();
    expect(last, 'u/b/selfie-1.jpg');
    expect(find.text('Motivo: la foto salió borrosa'), findsOneWidget);
    await tester.tap(find.byTooltip('Acercar'));
    await tester.pump();
    expect(find.text('150%'), findsOneWidget);
    await tester.tap(find.text('Reemplazar foto'));
    await tester.pumpAndSettle();
    expect(replaced, 1);
  });

  testWidgets('fila de documento: aprobado deshabilita Reemplazar', (tester) async {
    var views = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DriverDocumentSlotRow(
          label: 'Frente del carné',
          path: 'u/x/front.pdf',
          emptyIcon: Icons.credit_card_rounded,
          statusLabel: 'Aprobado',
          statusColor: Colors.green,
          actionLabel: 'Reemplazar',
          primaryAction: false,
          onAction: null,
          onView: () => views++,
        ),
      ),
    ));
    expect(find.text('Frente del carné'), findsOneWidget);
    expect(find.text('Aprobado'), findsOneWidget);
    expect(
        tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed,
        isNull);
    await tester.tap(find.text('Ver'));
    expect(views, 1);
  });

  testWidgets('la miniatura muestra un marcador neutro mientras carga',
      (tester) async {
    final completer = Completer<String>();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DriverDocumentThumbnail(
          path: 'u/x/front-1.jpg',
          emptyIcon: Icons.credit_card_rounded,
          resolver: (_) => completer.future,
        ),
      ),
    ));
    expect(find.byIcon(Icons.credit_card_rounded), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('miniatura y visor decodifican con límite de memoria',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DriverDocumentThumbnail(
          path: 'u/x/front-1.jpg',
          emptyIcon: Icons.credit_card_rounded,
          resolver: (p) async => 'https://example.invalid/$p',
        ),
      ),
    ));
    await tester.pump();
    await tester.pump();
    final thumb = tester.widget<Image>(find.byType(Image));
    final resize = thumb.image as ResizeImage;
    expect(resize.width, 112);
    expect(resize.height, 112);
    // «fit» conserva la proporción de la foto (no la deforma).
    expect(resize.policy, ResizeImagePolicy.fit);

    await tester.pumpWidget(MaterialApp(
      home: DriverDocumentPreviewPage(
        items: [
          DriverDocumentPreviewItem(
            title: 'Frente',
            path: 'u/a/front-1.jpg',
            statusLabel: 'Aprobado',
            statusColor: Colors.green,
          ),
        ],
        resolver: (p) async => 'https://example.invalid/$p',
      ),
    ));
    await tester.pump();
    await tester.pump();
    final big = tester.widget<Image>(find.byType(Image));
    expect((big.image as ResizeImage).width, 1800);
  });
}
