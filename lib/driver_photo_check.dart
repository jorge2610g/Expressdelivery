import 'package:supabase_flutter/supabase_flutter.dart';

/// Resultado de revisar si la foto de perfil está bien sacada (con polera, con
/// luz, nítida y de frente). No compara caras: eso lo hace la verificación.
class DriverPhotoVerdict {
  const DriverPhotoVerdict.accepted()
      : accepted = true,
        last = false,
        message = '';
  const DriverPhotoVerdict.rejected(this.message, {this.last = false})
      : accepted = false;

  final bool accepted;

  /// Tercera foto que no cumple: sigue y la mira una persona.
  final bool last;
  final String message;

  /// ¿Se puede usar esta foto?
  bool get usable => accepted || last;

  static DriverPhotoVerdict from(Object? raw) {
    if (raw is! Map || raw['ok'] != true || raw['accepted'] != false) {
      return const DriverPhotoVerdict.accepted();
    }
    final message = raw['message']?.toString().trim() ?? '';
    return DriverPhotoVerdict.rejected(
      message.isEmpty ? 'Tómate otra foto con buena luz.' : message,
      last: raw['last'] == true,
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
