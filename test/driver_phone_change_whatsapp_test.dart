import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('el conductor cambia su número con WhatsApp igual que el pasajero', () {
    final app = File('lib/profile_phone_save.dart').readAsStringSync();
    expect(app, isNot(contains('isApprovedDriver')));
    expect(app, contains('changePhoneWithWhatsApp'));
    final edge =
        File('supabase/functions/whatsapp-verify/index.ts').readAsStringSync();
    expect(edge, isNot(contains('driver_change_requires_review')));
    expect(edge, contains("action === 'send_change'"));
    // Solo por alcance (zona): ya no lee la columna global.
    expect(edge, isNot(contains('flags?.whatsapp_verification_enabled')));
    expect(edge, contains("p_key: 'whatsapp_verification_enabled'"));
  });

  test('donde la verificación está apagada el cambio se aplica directo', () {
    final edge =
        File('supabase/functions/whatsapp-verify/index.ts').readAsStringSync();
    expect(edge, contains('applied: true'));
    final app = File('lib/whatsapp_verification_gate.dart').readAsStringSync();
    expect(app, contains("data['applied'] == true"));
  });
}
