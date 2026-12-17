import 'package:expressdelivery/restaurant_shell.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('no se dibuja el panel sin estado o sin perfil', () {
    expect(restaurantShellReady(state: {}, profile: {}), isFalse);
    expect(restaurantShellReady(state: {'a': 1}, profile: {}), isFalse);
    expect(restaurantShellReady(state: {}, profile: {'courier_mode': 'courier'}),
        isFalse);
    expect(
        restaurantShellReady(
            state: {'a': 1}, profile: {'courier_mode': 'courier'}),
        isTrue);
  });

  test('perfil válido se usa; sin perfil previo y sin mapa falla', () {
    expect(
        restaurantProfileFrom({'courier_mode': 'courier'}, current: {}),
        {'courier_mode': 'courier'});
    expect(() => restaurantProfileFrom(null, current: {}),
        throwsA(isA<FormatException>()));
    expect(() => restaurantProfileFrom('x', current: {}),
        throwsA(isA<FormatException>()));
    expect(() => restaurantProfileFrom({}, current: {}),
        throwsA(isA<FormatException>()));
  });

  test('con perfil ya cargado, una recarga sin perfil lo conserva', () {
    final current = {'courier_mode': 'courier'};
    expect(restaurantProfileFrom(null, current: current), current);
  });

  test('pedidos: lista segura aunque llegue otro tipo', () {
    expect(restaurantOrdersFrom(null), isEmpty);
    expect(restaurantOrdersFrom('x'), isEmpty);
    expect(
        restaurantOrdersFrom([
          {'id': 1},
          'basura'
        ]),
        [
          {'id': 1}
        ]);
  });
}
