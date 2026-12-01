import 'package:expressdelivery/driver_blocker_actions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('suscripción pendiente lleva a planes', () {
    expect(driverBlockerActionFor('Suscripción: activa un plan para conectarte.'),
        DriverBlockerAction.plans);
    expect(driverBlockerActionLabel(DriverBlockerAction.plans), 'Ver planes');
  });

  test('documentos, carné, foto y vehículo llevan a documentos', () {
    for (final item in [
      'Documento de identidad: falta enviar el carné.',
      'Carné · frente: pendiente de aprobación.',
      'Fotografía facial: rechazado · borrosa',
      'Foto de perfil: falta cargarlo.',
      'Datos del vehículo: marca, modelo y placa son obligatorios.',
      'Licencia: falta enviarlo.',
    ]) {
      expect(driverBlockerActionFor(item), DriverBlockerAction.documents, reason: item);
    }
    expect(driverBlockerActionLabel(DriverBlockerAction.documents), 'Ir a mis documentos');
  });
}
