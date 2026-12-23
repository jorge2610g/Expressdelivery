// Reproductor de la alarma de pedidos: suena en el navegador; en otras plataformas no hace
// nada. La app Android del comercio tiene el suyo propio.
export 'restaurant_alarm_player_stub.dart'
    if (dart.library.html) 'restaurant_alarm_player_web.dart';
