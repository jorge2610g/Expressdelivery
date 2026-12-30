import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import 'platform_support.dart';

const MethodChannel _channel = MethodChannel('express/floating_offers');

bool get _android =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Abre el pago (o Socure) encima de Express, en la ventana integrada del navegador.
/// Mercado Pago no admite WebView. En la web se abre en otra pestaña.
Future<bool> openPaymentTab(Uri uri) async {
  if (kIsWeb) return launchUrl(uri, mode: LaunchMode.externalApplication);
  if (_android) {
    // Primero la ventana propia: preguntar antes si hay ventana integrada da «no» desde
    // Android 11 (la app no puede ver el navegador) y se abría fuera de Express.
    try {
      final ok = await _channel.invokeMethod<bool>('openPaymentTab', {
        'url': uri.toString(),
      });
      if (ok == true) return true;
    } catch (_) {
      // Sin ventana propia se prueba la del complemento.
    }
  }
  try {
    if (await supportsLaunchMode(LaunchMode.inAppBrowserView)) {
      return await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
    }
  } catch (_) {
    // Sin ventana integrada se usa el navegador.
  }
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Cierra la ventana del pago, si sigue abierta.
Future<void> closePaymentTab() async {
  if (expressIsIOS) {
    // La ventana integrada de Safari se cierra sola al confirmarse el pago.
    try {
      await closeInAppWebView();
    } catch (_) {}
    return;
  }
  if (!_android) return;
  try {
    await _channel.invokeMethod<void>('closePaymentTab');
  } catch (_) {}
}
