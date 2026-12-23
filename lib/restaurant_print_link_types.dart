enum PrinterKind {
  bluetooth('Bluetooth'),
  network('Wi-Fi o cable de red'),
  usb('Cable USB');

  const PrinterKind(this.label);
  final String label;
}

class PrinterTarget {
  const PrinterTarget(this.kind, this.address, this.name);
  final PrinterKind kind;

  /// MAC (Bluetooth), «ip» o «ip:puerto» (red) o «fabricante:producto» (USB).
  final String address;
  final String name;

  Map<String, String> toJson() => {'kind': kind.name, 'address': address, 'name': name};
  static PrinterTarget? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final kind = PrinterKind.values.where((k) => k.name == raw['kind']).firstOrNull;
    final address = raw['address']?.toString() ?? '';
    if (kind == null || address.isEmpty) return null;
    return PrinterTarget(kind, address, raw['name']?.toString() ?? address);
  }
}

/// Fallo de impresión con un texto que se puede mostrar tal cual.
class PrinterException implements Exception {
  const PrinterException(this.message);
  final String message;
  @override
  String toString() => message;
}
