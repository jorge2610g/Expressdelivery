import 'dart:typed_data';

import 'restaurant_print_link_types.dart';

/// En la web imprime el navegador; no hay conexión directa con la impresora.
class RestaurantPrintLink {
  static bool direct = false;
  static List<PrinterKind> kinds = PrinterKind.values;
  static Future<List<PrinterTarget>> bluetooth() async => const [];
  static Future<List<PrinterTarget>> usb() async => const [];
  static Future<List<PrinterTarget>> network() async => const [];
  static Future<void> openBluetoothSettings() async {}
  static Future<void> send(PrinterTarget target, Uint8List bytes) async =>
      throw const PrinterException('La web imprime con el navegador.');
}
