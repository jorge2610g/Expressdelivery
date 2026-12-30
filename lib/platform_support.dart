import 'package:flutter/foundation.dart';

/// La app nativa de iPhone. La web abierta desde un iPhone no cuenta.
bool get expressIsIOS => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

/// En iPhone solo se enlaza la App Store (Apple rechaza enlaces a otra tienda).
/// Devuelve la dirección si es de la App Store y `null` si no.
Uri? expressAppStoreUri(Object? url) {
  final value = url?.toString().trim() ?? '';
  return value.startsWith('https://apps.apple.com/') ? Uri.tryParse(value) : null;
}

/// Frase para invitar a descargar Express en los mensajes que se comparten. En
/// iPhone va sin enlace: todavía no hay dirección de la App Store.
String expressDownloadInvite(String lead) => expressIsIOS
    ? lead
    : '$lead Descarga la app: '
        'https://play.google.com/store/apps/details?id=com.express.usuario1';
