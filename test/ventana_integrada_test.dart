import 'package:expressdelivery/payment_tab.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('express/floating_offers');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('en Android abre la ventana propia sin preguntar por el navegador', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final opened = <Object?>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'openPaymentTab') {
        opened.add((call.arguments as Map)['url']);
      }
      return true;
    });
    // Sin el complemento del navegador: si se le preguntara antes, no llegaría aquí.
    expect(await openPaymentTab(Uri.parse('https://verify.example/x')), isTrue);
    expect(opened, ['https://verify.example/x']);
  });
}
