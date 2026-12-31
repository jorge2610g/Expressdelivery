import 'dart:typed_data';

/// Boleta (comanda) del restaurante: un solo contenido para el navegador (HTML)
/// y para las impresoras térmicas (ESC/POS). No depende de ninguna pantalla.
enum ReceiptKind { text, big, rule, brand }

class ReceiptLine {
  const ReceiptLine(this.left,
      {this.right, this.kind = ReceiptKind.text, this.bold = false, this.center = false, this.indent = 0});
  const ReceiptLine.rule() : this('', kind: ReceiptKind.rule);

  final String left;
  final String? right;
  final ReceiptKind kind;
  final bool bold;
  final bool center;

  /// Sangría en niveles (cada nivel son 2 letras).
  final int indent;
}

Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
String _text(Object? v) => v?.toString().trim() ?? '';
double _num(Object? v) => v is num ? v.toDouble() : double.tryParse(_text(v)) ?? 0;

String receiptPaymentLabel(Object? method) => switch (_text(method).toLowerCase()) {
      'cash' => 'Efectivo',
      'transfer' => 'Transferencia',
      'global_qr' || 'qr' => 'QR',
      'mercado_pago' => 'Mercado Pago',
      'wallet' => 'Billetera',
      'card' || 'online' => 'En línea',
      '' => 'Sin definir',
      final other => other.replaceAll('_', ' '),
    };

String _paymentState(String method, String status) {
  if (status == 'paid') return 'PAGADO';
  if (status == 'cancelled' || status == 'refunded') return 'ANULADO';
  return method == 'cash' ? 'POR COBRAR' : 'SIN PAGAR';
}

/// ¿Ya se puede preparar? En efectivo, al llegar; con los demás medios, recién con
/// el pago confirmado. Un pedido cancelado o ya entregado nunca sale solo.
bool receiptReady(Map<String, dynamic> order) {
  final status = _text(order['status']).toLowerCase();
  if (const {'cancelled', 'rejected', 'expired', 'delivered'}.contains(status)) return false;
  return _text(order['payment_method']).toLowerCase() == 'cash' ||
      _text(order['payment_status']).toLowerCase() == 'paid';
}

/// Nota que el cliente dejó para el local.
String receiptOrderNote(Map<String, dynamic> order) {
  final merchant = _text(order['merchant_note']);
  return merchant.isNotEmpty ? merchant : _text(order['customer_note']);
}

/// Opciones elegidas de un producto, agrupadas: («Salsas», [«Mayonesa», «Ají»]).
List<(String, List<String>)> receiptModifiers(Object? raw) {
  final groups = <String, List<String>>{};
  if (raw is List) {
    for (final m in raw.whereType<Map>()) {
      final name = _text(m['name']);
      if (name.isNotEmpty) (groups[_text(m['group_name'])] ??= []).add(name);
    }
  }
  return [for (final e in groups.entries) (e.key, e.value)];
}

String receiptAmount(Object? value, String currency, {bool symbol = true}) {
  final amount = _num(value);
  final clp = currency.toUpperCase() == 'CLP';
  final whole = clp || amount == amount.roundToDouble();
  final parts = amount.abs().toStringAsFixed(whole ? 0 : 2).split('.');
  final grouped = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  final shown = parts.length > 1 ? '$grouped,${parts[1]}' : grouped;
  final sign = amount < 0 ? '-' : '';
  if (!symbol) return '$sign$shown';
  final mark = switch (currency.toUpperCase()) { 'CLP' => r'$', 'BOB' => 'Bs', final c => c };
  return '$sign$mark $shown';
}

/// Arma la boleta con la respuesta de `marketplace_order_detail`. [customerName] viene
/// de la lista de pedidos, porque el detalle no lo trae.
List<ReceiptLine> buildReceipt(Map<String, dynamic> detail,
    {required String orderId, String customerName = '', String merchantName = ''}) {
  final order = _map(detail['order']);
  final merchant = _map(detail['merchant']);
  final billing = _map(order['billing_profile_snapshot']);
  final items = detail['items'] is List ? (detail['items'] as List).whereType<Map>().toList() : const <Map>[];
  final cur = _text(order['currency_code']).isEmpty ? 'CLP' : _text(order['currency_code']);
  final method = _text(order['payment_method']).toLowerCase();
  final id = orderId.toUpperCase();
  String cut(int n) => id.length > n ? id.substring(0, n) : id;
  String two(int n) => n.toString().padLeft(2, '0');
  final at = DateTime.tryParse(_text(order['created_at']))?.toLocal();
  final hour = at == null ? '' : '${two(at.hour)}:${two(at.minute)}';
  final note = receiptOrderNote(order);
  final legal = _text(billing['legal_name']);
  final tax = _text(billing['tax_id']);
  final bolivia = _text(billing['country_code']).toUpperCase() == 'BO' ||
      (_text(billing['country_code']).isEmpty && cur.toUpperCase() == 'BOB');
  final shop = _text(merchant['name']).isNotEmpty ? _text(merchant['name']) : merchantName;
  ReceiptLine money(String label, Object? v, {bool minus = false}) =>
      ReceiptLine(label, right: '${minus ? '- ' : ''}${receiptAmount(v, cur)}');
  const rule = ReceiptLine.rule();
  return [
    const ReceiptLine('* DOCUMENTO NO FISCAL *', center: true),
    rule,
    ReceiptLine('#${cut(6)}', right: hour, kind: ReceiptKind.big, bold: true),
    ReceiptLine(cut(8), right: hour.isEmpty ? null : 'Hora del pedido'),
    rule,
    if (customerName.trim().isNotEmpty) ...[
      const ReceiptLine('Cliente'),
      ReceiptLine(customerName.trim(), bold: true, indent: 1),
      rule,
    ],
    const ReceiptLine('Comentarios'),
    if (legal.isNotEmpty) ReceiptLine('Facturar a: $legal', indent: 1),
    if (tax.isNotEmpty) ReceiptLine(
        '${bolivia ? 'NIT' : _text(billing['country_code']).toUpperCase() == 'PA' ? 'RUC' : 'RUT'}: $tax',
        indent: 1),
    ReceiptLine('Medio de pago: ${receiptPaymentLabel(method)}', indent: 1),
    if (note.isNotEmpty) ReceiptLine(note, bold: true, indent: 1),
    rule,
    for (final i in items) ...[
      ReceiptLine('${_text(i['quantity']).isEmpty ? '1' : _text(i['quantity'])}x ${_text(i['product_name'])}',
          right: receiptAmount(i['line_total'], cur, symbol: false), bold: true),
      if (_text(i['customer_note']).isNotEmpty)
        ReceiptLine('**${_text(i['customer_note'])}**', bold: true, indent: 1),
      for (final (group, names) in receiptModifiers(i['selected_modifiers'])) ...[
        if (group.isNotEmpty) ReceiptLine(group, indent: 1),
        for (final n in names) ReceiptLine(n, indent: 2),
      ],
    ],
    rule,
    money('Subtotal', order['subtotal']),
    // `product_discount` ya incluye el cupón.
    if (_num(order['product_discount']) > 0) money('Descuento', order['product_discount'], minus: true),
    if (_num(order['customer_delivery_fee']) > 0) money('Envío', order['customer_delivery_fee']),
    if (_num(order['priority_fee']) > 0) money('Envío prioritario', order['priority_fee']),
    if (_num(order['customer_service_fee']) > 0) money('Tarifa de servicio', order['customer_service_fee']),
    if (_num(order['tip_amount']) > 0) money('Propina del repartidor', order['tip_amount']),
    if (_num(order['donation_amount']) > 0) money('Donación', order['donation_amount']),
    rule,
    ReceiptLine('Total', right: receiptAmount(order['total_amount'], cur), kind: ReceiptKind.big, bold: true),
    rule,
    ReceiptLine(
        '${receiptPaymentLabel(method).toUpperCase()} * ${_paymentState(method, _text(order['payment_status']).toLowerCase())}',
        center: true, bold: true),
    rule,
    const ReceiptLine('Express', kind: ReceiptKind.brand, center: true, bold: true),
    if (shop.isNotEmpty) ReceiptLine(shop, center: true),
    if (at != null) ...[
      ReceiptLine('Hora de la orden $hour', center: true),
      ReceiptLine('${two(at.day)}/${two(at.month)}/${at.year}', center: true),
    ],
  ];
}

/// Boleta corta para comprobar la impresora.
List<ReceiptLine> buildTestReceipt(String merchantName) => [
      const ReceiptLine('* PRUEBA DE IMPRESIÓN *', center: true),
      const ReceiptLine.rule(),
      const ReceiptLine('Tildes y eñes: á é í ó ú ñ', bold: true),
      const ReceiptLine('Izquierda', right: 'Derecha'),
      const ReceiptLine('Total', right: r'$ 0', kind: ReceiptKind.big, bold: true),
      const ReceiptLine.rule(),
      const ReceiptLine('Express', kind: ReceiptKind.brand, center: true, bold: true),
      if (merchantName.isNotEmpty) ReceiptLine(merchantName, center: true),
    ];

String _esc(String v) =>
    v.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

/// Documento para la impresora del navegador; cada boleta va en su propia hoja.
String receiptHtml(List<List<ReceiptLine>> receipts, {int paperMm = 80}) {
  final width = paperMm == 58 ? 48 : 72;
  final body = StringBuffer();
  for (final lines in receipts) {
    body.write('<section>');
    for (final l in lines) {
      if (l.kind == ReceiptKind.rule) {
        body.write('<hr>');
        continue;
      }
      final cls = [
        if (l.kind == ReceiptKind.big) 'big',
        if (l.kind == ReceiptKind.brand) 'brand',
        if (l.bold) 'b',
        if (l.center) 'c',
        if (l.indent > 0) 'i${l.indent}',
      ].join(' ');
      body.write('<div class="$cls"><span>${_esc(l.left)}</span>'
          '${l.right == null ? '' : '<span class="r">${_esc(l.right!)}</span>'}</div>');
    }
    body.write('</section>');
  }
  return '''<!DOCTYPE html><html lang="es"><head><meta charset="utf-8"><title>Boleta</title><style>
@page{margin:0}*{box-sizing:border-box}
body{margin:0;color:#000;background:#fff;font:500 ${paperMm == 58 ? 11 : 12.5}px/1.4 "Roboto Mono",Consolas,"Courier New",monospace}
section{width:${width}mm;margin:0 auto;padding:3mm 1mm 8mm;break-after:page}section:last-child{break-after:auto}
div{display:flex;justify-content:space-between;gap:8px;break-inside:avoid}span{overflow-wrap:anywhere;white-space:pre-wrap}.r{white-space:nowrap;text-align:right;flex:none}
hr{border:0;border-top:1px dashed #000;margin:7px 0}.b{font-weight:700}.c{justify-content:center;text-align:center}
.big{font-size:${paperMm == 58 ? 17 : 21}px;line-height:1.2}.brand{font:900 22px/1.2 Roboto,Arial,sans-serif}
.i1{padding-left:12px}.i2{padding-left:24px}
</style></head><body>$body</body></html>''';
}

/// Letras fuera de ASCII en la página de códigos 850 (la 2 de ESC/POS).
const _cp850 = <String, int>{
  'á': 0xA0, 'é': 0x82, 'í': 0xA1, 'ó': 0xA2, 'ú': 0xA3, 'ñ': 0xA4, 'ü': 0x81, 'ç': 0x87,
  'Á': 0xB5, 'É': 0x90, 'Í': 0xD6, 'Ó': 0xE0, 'Ú': 0xE9, 'Ñ': 0xA5, 'Ü': 0x9A, 'Ç': 0x80,
  'à': 0x85, 'è': 0x8A, 'ì': 0x8D, 'ò': 0x95, 'ù': 0x97, 'ã': 0xC6, 'õ': 0xE4, 'â': 0x83, 'ê': 0x88, 'ô': 0x93,
  '¿': 0xA8, '¡': 0xAD, '°': 0xF8, 'º': 0xA7, 'ª': 0xA6, '«': 0xAE, '»': 0xAF, '½': 0xAB, '¼': 0xAC, '·': 0xFA, '×': 0x9E,
};
const _plain = <String, String>{
  'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ñ': 'n', 'ü': 'u', 'ç': 'c',
  'Á': 'A', 'É': 'E', 'Í': 'I', 'Ó': 'O', 'Ú': 'U', 'Ñ': 'N', 'Ü': 'U', 'Ç': 'C',
  'à': 'a', 'è': 'e', 'ì': 'i', 'ò': 'o', 'ù': 'u', 'ã': 'a', 'õ': 'o', 'â': 'a', 'ê': 'e', 'ô': 'o',
  '¿': '', '¡': '', '°': '', 'º': 'o', 'ª': 'a', '«': '"', '»': '"', '½': '1/2', '¼': '1/4', '·': '-', '×': 'x',
};
const _typographic = <String, String>{
  '“': '"', '”': '"', '‘': "'", '’': "'", '–': '-', '—': '-', '…': '...', '\u00A0': ' ', '€': 'EUR', '\t': ' ',
};

/// Deja solo lo que la impresora sabe escribir (los emojis se quitan).
String receiptPrintable(String text, {bool accents = true}) {
  final out = StringBuffer();
  for (final rune in text.runes) {
    final c = String.fromCharCode(rune);
    final t = _typographic[c] ?? c;
    if (t.codeUnits.every((u) => u >= 0x20 && u < 0x7F)) {
      out.write(t);
    } else if (c == '\n' || c == '\r') {
      out.write(' ');
    } else if (_cp850.containsKey(c)) {
      out.write(accents ? c : _plain[c]!);
    }
  }
  return out.toString().replaceAll(RegExp(' {2,}'), ' ').trim();
}

/// Corta por palabras; una palabra más larga que la línea se parte.
List<String> receiptWrap(String text, int width) {
  final lines = <String>[];
  var line = '';
  for (var word in text.split(' ')) {
    while (word.length > width) {
      if (line.isNotEmpty) {
        lines.add(line);
        line = '';
      }
      lines.add(word.substring(0, width));
      word = word.substring(width);
    }
    if (word.isEmpty) continue;
    if (line.isEmpty) {
      line = word;
    } else if (line.length + 1 + word.length <= width) {
      line = '$line $word';
    } else {
      lines.add(line);
      line = word;
    }
  }
  if (line.isNotEmpty || lines.isEmpty) lines.add(line);
  return lines;
}

/// Líneas ya acomodadas al ancho del papel (48 letras en 80 mm, 32 en 58 mm).
List<String> receiptTextRows(ReceiptLine l, {int paperMm = 80, bool accents = true}) {
  final cols = paperMm == 58 ? 32 : 48;
  if (l.kind == ReceiptKind.rule) return [''.padRight(cols, '-')];
  final width = l.kind == ReceiptKind.text ? cols : cols ~/ 2;
  final pad = ''.padRight(l.indent * 2);
  final left = receiptPrintable(l.left, accents: accents);
  final right = l.right == null ? null : receiptPrintable(l.right!, accents: accents);
  if (right == null) return [for (final r in receiptWrap(left, width - pad.length)) '$pad$r'];
  final room = width - pad.length - right.length - 1;
  if (room < 4) return [for (final r in receiptWrap(left, width - pad.length)) '$pad$r', right.padLeft(width)];
  final rows = receiptWrap(left, room);
  return [
    '$pad${rows.first}${right.padLeft(width - pad.length - rows.first.length)}',
    for (final r in rows.skip(1)) '$pad$r',
  ];
}

/// Órdenes ESC/POS, el idioma común de las impresoras térmicas de boletas.
Uint8List receiptEscPos(List<ReceiptLine> lines, {int paperMm = 80, bool accents = true}) {
  final out = BytesBuilder();
  void cmd(List<int> b) => out.add(b);
  cmd([0x1B, 0x40]); // reiniciar
  cmd([0x1C, 0x2E]); // sin caracteres chinos
  cmd([0x1B, 0x74, 2]); // página de códigos 850
  for (final l in lines) {
    cmd([0x1B, 0x61, l.center ? 1 : 0]);
    cmd([0x1B, 0x45, l.bold ? 1 : 0]);
    cmd([0x1D, 0x21, l.kind == ReceiptKind.big || l.kind == ReceiptKind.brand ? 0x11 : 0]);
    for (final row in receiptTextRows(l, paperMm: paperMm, accents: accents)) {
      cmd([for (final r in row.runes) r < 0x80 ? r : _cp850[String.fromCharCode(r)] ?? 0x3F]);
      cmd([0x0A]);
    }
  }
  cmd([0x1B, 0x61, 0, 0x1B, 0x45, 0, 0x1D, 0x21, 0]);
  cmd([0x1B, 0x64, 4]); // avanza el papel hasta la cuchilla
  if (paperMm != 58) cmd([0x1D, 0x56, 66, 0]); // corte
  return out.toBytes();
}
