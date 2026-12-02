import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

const driverBatteryNoticeSeenKey = 'driver_battery_notice_seen_v1';

bool get _isAndroid =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Muestra una sola vez, la primera vez que el conductor se pone En línea, cómo evitar
/// que Android congele su ubicación cuando bloquea la pantalla.
Future<void> showDriverBatteryNoticeOnce(BuildContext context) async {
  if (!_isAndroid) return;
  try {
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(driverBatteryNoticeSeenKey) == true) return;
    if (!context.mounted) return;
    await prefs.setBool(driverBatteryNoticeSeenKey, true);
    if (!context.mounted) return;
    await showDriverBatteryNoticeDialog(context);
  } catch (_) {
    // El aviso es una ayuda: nunca debe interferir con ponerse En línea.
  }
}

Future<void> showDriverBatteryNoticeDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.battery_charging_full_rounded),
      title: const Text('Que tu ubicación no se congele'),
      content: const SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Algunos teléfonos pausan Express cuando bloqueas la pantalla. '
              'Tu punto en el mapa se queda pegado y luego salta. Para evitarlo:',
            ),
            SizedBox(height: 12),
            Text('1. Toca «Abrir ajustes de Express».'),
            SizedBox(height: 6),
            Text('2. Entra en Batería y elige «Sin restricciones».'),
            SizedBox(height: 6),
            Text('3. Entra en Permisos › Ubicación y elige «Permitir siempre».'),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Más tarde'),
        ),
        FilledButton(
          onPressed: () async {
            Navigator.pop(dialogContext);
            await openAppSettings();
          },
          child: const Text('Abrir ajustes de Express'),
        ),
      ],
    ),
  );
}
