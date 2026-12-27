import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('review notifications open document corrections even before approval', () {
    final source = File('lib/connected_experience.dart').readAsStringSync();
    final handler = source.substring(
      source.indexOf('Future<void> _handlePushEvent('),
      source.indexOf('String? targetMode = event.mode;'),
    );
    expect(handler, contains("event.type == 'driver_document_review'"));
    expect(handler, contains('DriverVehicleDocumentsPage(service: service)'));
    expect(handler, contains("event.type == 'driver_identity_review'"));
    expect(handler, contains("if (!mounted) return;"));
    expect(handler, contains('openDriverIdentity(context, service)'));
    // El carnet: Socure primero si está activo; si no, el formulario de corrección.
    final setup = File('lib/driver_setup.dart').readAsStringSync();
    final identity = setup.substring(
      setup.indexOf('Future<void> openDriverIdentity('),
      setup.indexOf('class DriverVehicleDocumentsPage extends'),
    );
    expect(identity, contains('socureFirst(context, state)'));
    expect(identity, contains('DriverSetupPage('));
    expect(identity, contains("focusSection: 'identity'"));
    expect(identity, contains('editExisting: true'));
  });
}
