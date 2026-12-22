import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Hoja inferior rediseñada de la pantalla para fijar destino/punto. La página
/// completa no se monta en pruebas (mosaicos por red y Supabase al cerrar la
/// capa base), así que se comprueba el contrato del código.
void main() {
  final full = File('lib/location_picker.dart').readAsStringSync();
  // Solo la pantalla de elegir punto (no PickupConfirmationPage, que va después).
  final picker = full.substring(0, full.indexOf('class PickupConfirmationPage'));

  test('textos nuevos de la hoja', () {
    expect(picker, contains("'Fija tu destino'"));
    expect(picker, contains("'Fija el punto de encuentro'"));
    expect(picker, contains("'Arrastra el mapa para mover el marcador'"));
    expect(picker, contains("'Buscar destino'"));
    expect(picker, contains("'Confirmar destino'"));
    expect(picker, contains("'Confirmar punto de encuentro'"));
    expect(picker, contains("'¿A dónde vas?'"));
  });

  test('los textos suaves se leen: gris de letra, no el gris de fondo', () {
    expect(picker,
        contains('const Color(0xFFAAB0BA) : PassengerPalette.inkSoft;'));
    expect(full, isNot(contains('PassengerPalette.gray')));
  });

  test('se quitó el diseño anterior', () {
    expect(picker, isNot(contains('Elige el destino')));
    expect(picker, isNot(contains('Confirmar el destino')));
    expect(picker, isNot(contains('Mueve el mapa para ajustar')));
    expect(picker, isNot(contains("'Cambiar'")));
    expect(picker, isNot(contains('appBar: AppBar(')));
    expect(picker, isNot(contains('Icons.pan_tool_alt_outlined')));
  });

  test('botones de solo ícono con tooltip y la misma lógica de búsqueda', () {
    expect(picker, contains("label: 'Volver'"));
    expect(picker, contains("message: 'Volver'"));
    expect(picker, contains("message: 'Mi ubicación'"));
    expect(picker, contains("message: 'Buscar dirección'"));
    // El campo y «Buscar destino» reutilizan focusSearch; «Confirmar» sigue en _confirm.
    expect(picker, contains('onTap: focusSearch,'));
    expect(picker, contains('? focusSearch'));
    expect(picker, contains(': _confirm,'));
    expect(picker, contains('_useCurrentLocation()'));
  });
}
