import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

const MethodChannel _channel = MethodChannel('express/floating_offers');

bool get _android =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

/// Abre el pago encima de Express, en la ventana integrada del navegador.
/// Mercado Pago no admite WebView. En la web se abre en otra pestaña.
Future<bool> openPaymentTab(Uri uri) async {
  if (kIsWeb) return launchUrl(uri, mode: LaunchMode.externalApplication);
  try {
    if (await supportsLaunchMode(LaunchMode.inAppBrowserView)) {
      if (_android) {
        final ok = await _channel.invokeMethod<bool>('openPaymentTab', {
          'url': uri.toString(),
        });
        if (ok == true) return true;
      }
      return await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
    }
  } catch (_) {
    // Sin ventana integrada se usa el navegador.
  }
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Cierra la ventana del pago, si sigue abierta.
Future<void> closePaymentTab() async {
  if (!_android) return;
  try {
    await _channel.invokeMethod<void>('closePaymentTab');
  } catch (_) {}
}
