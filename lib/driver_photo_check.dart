import 'package:supabase_flutter/supabase_flutter.dart';

/// Resultado de revisar si la foto de perfil está bien sacada (con polera, con
/// luz, nítida y de frente). No compara caras: eso lo hace la verificación.
class DriverPhotoVerdict {
  const DriverPhotoVerdict.accepted()
      : accepted = true,
        wait = false,
        message = '';
  const DriverPhotoVerdict.rejected(this.message, {this.wait = false})
      : accepted = false;

  final bool accepted;

  /// Usó sus 5 intentos: tiene que esperar unos minutos.
  final bool wait;
  final String message;

  static DriverPhotoVerdict from(Object? raw) {
    if (raw is! Map || raw['ok'] != true || raw['accepted'] != false) {
      return const DriverPhotoVerdict.accepted();
    }
    final message = raw['message']?.toString().trim() ?? '';
    return DriverPhotoVerdict.rejected(
      message.isEmpty ? 'Tómate otra foto con buena luz.' : message,
      wait: raw['wait_minutes'] is num && raw['wait_minutes'] > 0,
    );
  }
}

/// Revisa una foto ya subida por el conductor. Si no hay respuesta, la foto
/// sigue el camino de siempre.
Future<DriverPhotoVerdict> checkDriverPhoto(String path) async {
  try {
    final response = await Supabase.instance.client.functions
        .invoke('driver-photo-check', body: {'path': path})
        .timeout(const Duration(seconds: 25));
    return DriverPhotoVerdict.from(response.data);
  } catch (_) {
    return const DriverPhotoVerdict.accepted();
  }
}

/// La foto elegida no cumple: hay que tomar otra.
class DriverPhotoRejected implements Exception {
  const DriverPhotoRejected(this.message);
  final String message;
}
