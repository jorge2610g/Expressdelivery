import 'package:flutter/foundation.dart';

/// Verdadero cuando el navegador no deja sonar hasta que alguien toque la página.
final ValueNotifier<bool> restaurantAlarmBlocked = ValueNotifier(false);

/// Toca `assets/sounds/pedido_[sound].mp3`; con [loop] se repite hasta [restaurantAlarmStop].
void restaurantAlarmPlay(String sound, {bool loop = false}) {}

void restaurantAlarmStop() {}
