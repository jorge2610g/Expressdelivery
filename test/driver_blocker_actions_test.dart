import 'package:expressdelivery/driver_blocker_actions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('suscripción pendiente lleva a planes', () {
    expect(driverBlockerActionFor('Suscripción: activa un plan para conectarte.'),
        DriverBlockerAction.plans);
    expect(driverBlockerActionLabel(DriverBlockerAction.plans), 'Ver planes');
  });

  test('documentos, carnet, foto y vehículo llevan a documentos', () {
    for (final item in [
      'Documento de identidad: falta enviar el carnet.',
      'Carnet · frente: pendiente de aprobación.',
      'Fotografía facial: rechazado · borrosa',
      'Foto de perfil: falta cargarlo.',
      'Datos del vehículo: marca, modelo y placa son obligatorios.',
      'Licencia: falta enviarlo.',
    ]) {
      expect(driverBlockerActionFor(item), DriverBlockerAction.documents, reason: item);
    }
    expect(driverBlockerActionLabel(DriverBlockerAction.documents), 'Ir a mis documentos');
  });
  _noticeTests();
}

void _noticeTests() {
  test('suscripción tiene su propio título y no habla de registro', () {
    final n = driverBlockerNoticeFor(['Suscripción: activa un plan para conectarte.']);
    expect(n.title, 'No tienes una suscripción activa');
    expect(n.action, DriverBlockerAction.plans);
    expect(n.items, isEmpty);
  });
  test('documentos van primero y la suscripción no se mezcla', () {
    final n = driverBlockerNoticeFor([
      'Carnet · frente: pendiente de aprobación.',
      'Suscripción: activa un plan para conectarte.',
    ]);
    expect(n.title, 'Completa tu registro');
    expect(n.items, ['Carnet · frente: pendiente de aprobación.']);
  });
}
