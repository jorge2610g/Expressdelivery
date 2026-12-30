import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'restaurant_print_link_types.dart';

/// Conexión directa con impresoras térmicas en la app: red (Wi-Fi o cable) por el
/// puerto 9100, solo con Dart; en Android, además Bluetooth y USB por el canal
/// nativo. iPhone no tiene ese canal: ahí solo se ofrece la de red.
class RestaurantPrintLink {
  static bool direct = Platform.isAndroid || Platform.isIOS;
  static List<PrinterKind> kinds =
      Platform.isIOS ? const [PrinterKind.network] : PrinterKind.values;
  static const _channel = MethodChannel('express/printer');
  static const port = 9100;

  static Future<List<PrinterTarget>> _native(String method, PrinterKind kind) async {
    if (!kinds.contains(kind)) return const [];
    try {
      final rows = await _channel.invokeListMethod<Map>(method) ?? const [];
      return [
        for (final r in rows) PrinterTarget(kind, r['address'].toString(), r['name'].toString()),
      ];
    } on PlatformException catch (e) {
      throw PrinterException(e.message ?? 'No se pudo buscar la impresora.');
    } on MissingPluginException {
      throw const PrinterException('Esta versión de la app todavía no imprime directo.');
    }
  }

  static Future<List<PrinterTarget>> bluetooth() => _native('bluetooth', PrinterKind.bluetooth);
  static Future<List<PrinterTarget>> usb() => _native('usb', PrinterKind.usb);

  static Future<void> openBluetoothSettings() async {
    if (!kinds.contains(PrinterKind.bluetooth)) return;
    try {
      await _channel.invokeMethod<void>('bluetoothSettings');
    } catch (_) {}
  }

  /// Busca impresoras en la misma red del teléfono (las que atienden el puerto 9100).
  static Future<List<PrinterTarget>> network() async {
    final interfaces = await NetworkInterface.list(type: InternetAddressType.IPv4);
    final prefixes = {
      for (final i in interfaces)
        for (final a in i.addresses)
          if (RegExp(r'^(192\.168|10\.|172\.(1[6-9]|2\d|3[01]))').hasMatch(a.address))
            a.address.substring(0, a.address.lastIndexOf('.')),
    };
    final found = <PrinterTarget>[];
    for (final p in prefixes) {
      for (var from = 1; from < 255; from += 64) {
        await Future.wait([
          for (var n = from; n < from + 64 && n < 255; n++)
            Socket.connect('$p.$n', port, timeout: const Duration(milliseconds: 700)).then((s) {
              s.destroy();
              found.add(PrinterTarget(PrinterKind.network, '$p.$n', 'Impresora $p.$n'));
            }, onError: (_) {}),
        ]);
      }
    }
    return found;
  }

  static Future<void> send(PrinterTarget target, Uint8List bytes) async {
    if (!kinds.contains(target.kind)) {
      throw const PrinterException('Elige una impresora de red (Wi-Fi o cable).');
    }
    if (target.kind != PrinterKind.network) {
      try {
        await _channel.invokeMethod<void>(
            target.kind == PrinterKind.usb ? 'printUsb' : 'printBluetooth',
            {'address': target.address, 'bytes': bytes}).timeout(const Duration(seconds: 40));
        return;
      } on PlatformException catch (e) {
        throw PrinterException(e.message ?? 'La impresora no respondió.');
      } on MissingPluginException {
        throw const PrinterException('Esta versión de la app todavía no imprime directo.');
      } on TimeoutException {
        throw const PrinterException('La impresora no respondió.');
      }
    }
    final parts = target.address.split(':');
    try {
      final socket = await Socket.connect(
          parts.first, parts.length > 1 ? int.tryParse(parts[1]) ?? port : port,
          timeout: const Duration(seconds: 6));
      try {
        socket.add(bytes);
        await socket.flush().timeout(const Duration(seconds: 15));
        await socket.close().timeout(const Duration(seconds: 5), onTimeout: () => socket);
      } finally {
        socket.destroy();
      }
    } catch (_) {
      throw const PrinterException(
          'No se encontró la impresora en la red. Revisa que esté encendida y en el mismo Wi-Fi.');
    }
  }
}
