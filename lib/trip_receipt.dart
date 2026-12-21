import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'receipt_file_saver.dart';

import 'design/express_tokens.dart';
const _receiptBlue = ExpressColors.blue;
const _receiptInk = ExpressColors.text;
const _receiptMuted = ExpressColors.textSoft;
const _receiptLine = ExpressColors.border;
const _receiptSoft = ExpressColors.tile;
const _receiptTint = ExpressColors.tile;

/// Datos que se muestran en el recibo del viaje. Solo lleva lo que existe en el
/// viaje: lo que falta (distancia, duración, conductor) simplemente no se muestra.
class TripReceiptData {
  final String code;
  final String passengerName;
  final String dateText;
  final String serviceLabel;
  final String? driverName;
  final String origin;
  final String destination;
  final String? distanceText;
  final String? durationText;
  final String fareText;
  final String paymentMethod;
  final String totalText;
  final String? accountEmail;

  const TripReceiptData({
    required this.code,
    required this.passengerName,
    required this.dateText,
    required this.serviceLabel,
    required this.driverName,
    required this.origin,
    required this.destination,
    required this.distanceText,
    required this.durationText,
    required this.fareText,
    required this.paymentMethod,
    required this.totalText,
    required this.accountEmail,
  });

  /// «2,6 km · 9 min», o solo la parte que exista.
  String? get distanceAndDuration {
    final parts = [
      distanceText,
      durationText,
    ].whereType<String>().where((e) => e.isNotEmpty).toList();
    return parts.isEmpty ? null : parts.join(' · ');
  }

  String get fileName => 'Recibo-Express-$code.pdf';

  String get summaryText => [
    'Express · Recibo del viaje N.º $code',
    'Fecha: $dateText',
    'Servicio: $serviceLabel',
    if (driverName != null) 'Conductor: $driverName',
    'Recogida: $origin',
    'Dejada: $destination',
    if (distanceAndDuration != null)
      'Distancia y duración: $distanceAndDuration',
    'Método de pago: $paymentMethod',
    'Monto total: $totalText',
    '',
    'Gracias por viajar con Express',
  ].join('\n');
}

/// Arma los datos del recibo a partir del viaje. Función pura para poder probarla.
TripReceiptData buildTripReceiptData({
  required String code,
  required String? passengerName,
  required String dateText,
  required String serviceLabel,
  required String? driverName,
  required String origin,
  required String destination,
  required double? distanceKm,
  required Object? durationMinutes,
  required String fareText,
  required String paymentMethod,
  required String totalText,
  required String? accountEmail,
}) {
  final cleanName = passengerName?.trim() ?? '';
  final cleanDriver = driverName?.trim() ?? '';
  final minutes = durationMinutes is num
      ? durationMinutes.round()
      : int.tryParse(durationMinutes?.toString() ?? '');
  final email = accountEmail?.trim() ?? '';
  return TripReceiptData(
    code: code,
    passengerName: cleanName.isEmpty ? 'Pasajero Express' : cleanName,
    dateText: dateText.replaceAll(' · ', ' '),
    serviceLabel: serviceLabel,
    driverName: cleanDriver.isEmpty ? null : cleanDriver,
    origin: origin,
    destination: destination,
    distanceText: distanceKm == null || distanceKm <= 0
        ? null
        : '${distanceKm.toStringAsFixed(1).replaceAll('.', ',')} km',
    durationText: minutes == null || minutes <= 0 ? null : '$minutes min',
    fareText: fareText,
    paymentMethod: paymentMethod,
    totalText: totalText,
    accountEmail: email.contains('@') ? email : null,
  );
}

// Las fuentes estándar de PDF solo cubren Latin-1: lo demás se reemplaza.
String _pdfSafe(String value) {
  const swaps = {
    '–': '-',
    '—': '-',
    '‘': "'",
    '’': "'",
    '“': '"',
    '”': '"',
    '…': '...',
  };
  final out = StringBuffer();
  for (final rune in value.runes) {
    final ch = String.fromCharCode(rune);
    if (swaps.containsKey(ch)) {
      out.write(swaps[ch]);
    } else if (rune < 256) {
      out.write(ch);
    } else {
      out.write('?');
    }
  }
  return out.toString();
}

/// Genera el PDF A4 del recibo (en el propio dispositivo, también en la web).
Future<Uint8List> buildTripReceiptPdf(
  TripReceiptData data, {
  Uint8List? logoPng,
}) async {
  const blue = PdfColor.fromInt(0xFF0B57D0);
  const ink = PdfColor.fromInt(0xFF1B1F24);
  const muted = PdfColor.fromInt(0xFF5B6470);
  const line = PdfColor.fromInt(0xFFE3E6EB);
  const soft = PdfColor.fromInt(0xFFF6F7F9);

  final regular = pw.Font.helvetica();
  final bold = pw.Font.helveticaBold();
  final logo = logoPng == null ? null : pw.MemoryImage(logoPng);

  pw.Widget label(String text) => pw.Text(
    _pdfSafe(text),
    style: pw.TextStyle(font: regular, fontSize: 9.5, color: muted),
  );
  pw.Widget value(String text, {double size = 12}) => pw.Text(
    _pdfSafe(text),
    style: pw.TextStyle(font: bold, fontSize: size, color: ink),
  );
  pw.Widget field(String l, String v) => pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    children: [label(l), pw.SizedBox(height: 2), value(v)],
  );

  final doc = pw.Document(
    title: 'Recibo del viaje ${data.code}',
    author: 'Express',
  );
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(44, 44, 44, 36),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.center,
            children: [
              pw.Row(
                children: [
                  if (logo != null)
                    pw.ClipRRect(
                      horizontalRadius: 8,
                      verticalRadius: 8,
                      child: pw.Image(logo, width: 46, height: 46),
                    ),
                  pw.SizedBox(width: 10),
                  pw.Text(
                    'Express',
                    style: pw.TextStyle(font: bold, fontSize: 24, color: blue),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  label('Recibo del viaje'),
                  pw.SizedBox(height: 2),
                  value('N.º ${data.code}', size: 15),
                ],
              ),
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Container(height: 3, color: blue),
          pw.SizedBox(height: 20),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(child: field('Para', data.passengerName)),
              pw.Expanded(child: field('Fecha', data.dateText)),
            ],
          ),
          pw.SizedBox(height: 14),
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(child: field('Servicio', data.serviceLabel)),
              pw.Expanded(
                child: data.driverName == null
                    ? pw.SizedBox()
                    : field('Conductor', data.driverName!),
              ),
            ],
          ),
          if (data.distanceAndDuration != null) ...[
            pw.SizedBox(height: 14),
            field('Distancia · Duración', data.distanceAndDuration!),
          ],
          pw.SizedBox(height: 20),
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.all(14),
            decoration: const pw.BoxDecoration(
              color: soft,
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                field('Recogida', data.origin),
                pw.SizedBox(height: 12),
                field('Dejada', data.destination),
              ],
            ),
          ),
          pw.SizedBox(height: 24),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [label('Descripción'), label('Monto')],
          ),
          pw.SizedBox(height: 6),
          pw.Divider(color: line, height: 1),
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 10),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text(
                  'Tarifa del viaje',
                  style: pw.TextStyle(font: regular, fontSize: 12, color: ink),
                ),
                pw.Text(
                  _pdfSafe(data.fareText),
                  style: pw.TextStyle(font: regular, fontSize: 12, color: ink),
                ),
              ],
            ),
          ),
          pw.Divider(color: line, height: 1),
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 10),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [label('Método de pago'), value(data.paymentMethod)],
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 16,
            ),
            decoration: const pw.BoxDecoration(
              color: blue,
              borderRadius: pw.BorderRadius.all(pw.Radius.circular(10)),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                pw.Text(
                  'Monto total',
                  style: pw.TextStyle(
                    font: bold,
                    fontSize: 13,
                    color: PdfColors.white,
                  ),
                ),
                pw.Text(
                  _pdfSafe(data.totalText),
                  style: pw.TextStyle(
                    font: bold,
                    fontSize: 24,
                    color: PdfColors.white,
                  ),
                ),
              ],
            ),
          ),
          pw.Spacer(),
          pw.Divider(color: line, height: 1),
          pw.SizedBox(height: 12),
          pw.Center(
            child: pw.Text(
              'Gracias por viajar con Express',
              style: pw.TextStyle(font: bold, fontSize: 12, color: blue),
            ),
          ),
          pw.SizedBox(height: 4),
          pw.Center(
            child: pw.Text(
              'Código de viaje ${data.code}',
              style: pw.TextStyle(font: regular, fontSize: 9, color: muted),
            ),
          ),
        ],
      ),
    ),
  );
  return Uint8List.fromList(await doc.save());
}

Future<Uint8List?> _loadLogo() async {
  try {
    final bytes = await rootBundle.load('assets/branding/express_app_icon.png');
    return bytes.buffer.asUint8List();
  } catch (_) {
    return null;
  }
}

/// Pantalla «Recibo»: hoja del recibo y tres acciones (descargar, compartir, correo).
/// Muestra el recibo en una hoja inferior alta (con descargar, compartir y
/// correo), sin abrir una pantalla aparte.
Future<void> showTripReceiptSheet(BuildContext context, TripReceiptData data) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    clipBehavior: Clip.antiAlias,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
    ),
    builder: (_) => TripReceiptPage(data: data),
  );
}

class TripReceiptPage extends StatefulWidget {
  final TripReceiptData data;

  const TripReceiptPage({super.key, required this.data});

  @override
  State<TripReceiptPage> createState() => _TripReceiptPageState();
}

class _TripReceiptPageState extends State<TripReceiptPage> {
  Future<Uint8List>? _pdf;
  bool _busy = false;

  Future<Uint8List> _buildPdf() => _pdf ??= () async {
    final logo = await _loadLogo();
    return buildTripReceiptPdf(widget.data, logoPng: logo);
  }();

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _run(Future<void> Function() action, String failure) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      _pdf = null;
      _toast(failure);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareFile(Uint8List bytes) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(
            bytes,
            mimeType: 'application/pdf',
            name: widget.data.fileName,
          ),
        ],
        fileNameOverrides: [widget.data.fileName],
        subject: 'Recibo del viaje ${widget.data.code}',
        text: 'Recibo del viaje ${widget.data.code} - Express',
      ),
    );
  }

  Future<void> _download() => _run(() async {
    final bytes = await _buildPdf();
    final saved = await saveReceiptPdf(widget.data.fileName, bytes);
    if (saved) {
      _toast('Recibo descargado.');
    } else {
      // Android/iOS: la hoja del sistema permite guardar en Archivos.
      await _shareFile(bytes);
    }
  }, 'No se pudo descargar el recibo.');

  Future<void> _share() => _run(() async {
    final bytes = await _buildPdf();
    try {
      await _shareFile(bytes);
    } catch (_) {
      // Navegadores sin hoja de compartir con archivos: se descarga.
      final saved = await saveReceiptPdf(widget.data.fileName, bytes);
      if (!saved) rethrow;
      _toast('Recibo descargado.');
    }
  }, 'No se pudo compartir el recibo.');

  Future<void> _email() => _run(() async {
    final data = widget.data;
    final uri = Uri(
      scheme: 'mailto',
      path: data.accountEmail ?? '',
      queryParameters: {
        'subject': 'Tu recibo de Express · ${data.code}',
        'body': data.summaryText,
      },
    );
    final ok = await launchUrl(uri);
    if (!ok) throw StateError('mailto');
  }, 'No se pudo abrir el correo.');

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    return Scaffold(
      backgroundColor: _receiptSoft,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: _receiptInk,
        surfaceTintColor: Colors.white,
        leading: IconButton(
          tooltip: 'Cerrar',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: const Text(
          'Recibo',
          style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: Container(
              color: ExpressColors.border,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Container(
                    width: double.infinity,
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(6),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: ExpressOverlay.blackA1F,
                          blurRadius: 18,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: _ReceiptSheet(data: data),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Container(
              width: double.infinity,
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                boxShadow: [
                  BoxShadow(
                    color: ExpressOverlay.textA1A,
                    blurRadius: 16,
                    offset: Offset(0, -4),
                  ),
                ],
              ),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _ReceiptAction(
                    icon: Icons.file_download_outlined,
                    label: 'Descargar PDF',
                    onTap: _busy ? null : _download,
                  ),
                  _ReceiptAction(
                    icon: Icons.share_outlined,
                    label: 'Compartir PDF',
                    onTap: _busy ? null : _share,
                  ),
                  _ReceiptAction(
                    icon: Icons.mail_outline_rounded,
                    label: 'Correo',
                    onTap: _busy ? null : _email,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceiptAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback? onTap;

  const _ReceiptAction({required this.icon, required this.label, this.onTap});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 104,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            button: true,
            label: label,
            child: Material(
              color: _receiptTint,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: Icon(
                    icon,
                    size: 26,
                    color: onTap == null ? _receiptMuted : _receiptBlue,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: _receiptInk,
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceiptSheet extends StatelessWidget {
  final TripReceiptData data;

  const _ReceiptSheet({required this.data});

  Widget _pair(String label, String value, {bool end = false}) => Column(
    crossAxisAlignment: end ? CrossAxisAlignment.end : CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 12, color: _receiptMuted)),
      Text(
        value,
        textAlign: end ? TextAlign.end : TextAlign.start,
        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
      ),
    ],
  );

  Widget _place(String label, String value) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 12, color: _receiptMuted)),
      Text(
        value,
        style: const TextStyle(
          fontSize: 12,
          height: 1.35,
          fontWeight: FontWeight.w500,
        ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return DefaultTextStyle.merge(
      style: const TextStyle(color: _receiptInk, fontFamily: 'Roboto'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.asset(
                'assets/branding/express_app_icon.png',
                width: 48,
                height: 48,
                errorBuilder: (_, __, ___) =>
                    const SizedBox(width: 48, height: 48),
              ),
            ),
          ),
          const SizedBox(height: 4),
          const Center(
            child: Text(
              'Express',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: _receiptBlue,
              ),
            ),
          ),
          const SizedBox(height: 12),
          const Center(
            child: Text(
              'Recibo del viaje',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
            ),
          ),
          Center(
            child: Text(
              'N.º ${data.code}',
              style: const TextStyle(fontSize: 12, color: _receiptMuted),
            ),
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: _receiptLine),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: _pair('Para', data.passengerName)),
              const SizedBox(width: 12),
              _pair('Fecha', data.dateText, end: true),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(child: _pair('Servicio', data.serviceLabel)),
              if (data.driverName != null) ...[
                const SizedBox(width: 12),
                Flexible(
                  child: _pair('Conductor', data.driverName!, end: true),
                ),
              ],
            ],
          ),
          if (data.distanceAndDuration != null) ...[
            const SizedBox(height: 12),
            _pair('Distancia · Duración', data.distanceAndDuration!),
          ],
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: _receiptSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Column(
                    children: [
                      Icon(
                        Icons.radio_button_unchecked,
                        size: 14,
                        color: _receiptBlue,
                      ),
                      SizedBox(height: 22),
                      Icon(Icons.location_on, size: 14, color: _receiptBlue),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _place('Recogida', data.origin),
                      const SizedBox(height: 10),
                      _place('Dejada', data.destination),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Descripción',
                style: TextStyle(fontSize: 12, color: _receiptMuted),
              ),
              Text(
                'Monto',
                style: TextStyle(fontSize: 12, color: _receiptMuted),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Divider(height: 1, color: _receiptLine),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Tarifa del viaje', style: TextStyle(fontSize: 13)),
                Text(data.fareText, style: const TextStyle(fontSize: 13)),
              ],
            ),
          ),
          const Divider(height: 1, color: _receiptLine),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Método de pago',
                  style: TextStyle(fontSize: 13, color: _receiptMuted),
                ),
                Text(
                  data.paymentMethod,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: _receiptTint,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Monto total',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: _receiptBlue,
                  ),
                ),
                Text(
                  data.totalText,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: _receiptBlue,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          const Center(
            child: Text(
              'Gracias por viajar con Express',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: _receiptBlue,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
