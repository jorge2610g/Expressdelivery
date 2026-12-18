import 'package:expressdelivery/driver_profile_complete.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Omite vehículos si el perfil ya decide el registro', () async {
    Future<List<Map<String, dynamic>>> neverLoad() async =>
        fail('Consulta innecesaria');
    expect(await driverProfileComplete(null, neverLoad), isFalse);
    expect(
      await driverProfileComplete({'approval_status': 'approved'}, neverLoad),
      isTrue,
    );
    expect(
      await driverProfileComplete({
        'approval_status': 'pending',
        'onboarding_completed_at': ' ',
      }, neverLoad),
      isFalse,
    );
  });

  test(
    'Un registro enviado requiere vehículo activo con datos completos',
    () async {
      final profile = {
        'approval_status': 'pending',
        'onboarding_completed_at': '2026-01-01',
      };
      final vehicle = {
        'brand': 'A',
        'model': 'B',
        'plate': 'ABC',
        'is_active': true,
      };
      var reads = 0;
      Future<bool> check(Map<String, dynamic> row) =>
          driverProfileComplete(profile, () async {
            reads++;
            return [row];
          });
      expect(await check({...vehicle, 'is_active': false}), isFalse);
      expect(await check({...vehicle, 'plate': ' '}), isFalse);
      expect(await check(vehicle), isTrue);
      expect(reads, 3);
    },
  );
}
