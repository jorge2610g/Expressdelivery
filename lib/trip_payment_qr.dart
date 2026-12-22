import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import 'driver_payment_qr.dart';
import 'trip_qr_image_saver.dart';

const _qrBlue = Color(0xFF0B57D0);
const _qrInk = Color(0xFF111827);
const _qrMuted = Color(0xFF4B5563);

/// Extensión y tipo del archivo según sus primeros bytes.
({String ext, String mime}) tripQrFileType(Uint8List bytes) {
  if (bytes.length > 3 && bytes[0] == 0x89 && bytes[1] == 0x50) {
    return (ext: 'png', mime: 'image/png');
  }
  if (bytes.length > 2 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
    return (ext: 'jpg', mime: 'image/jpeg');
  }
  return (ext: 'webp', mime: 'image/webp');
}

/// Descarga la imagen del QR al teléfono: en Android e iPhone queda en la
/// galería de fotos; en la web el navegador baja el archivo.
Future<void> downloadTripPaymentQr(
  BuildContext context,
  Uint8List bytes,
) async {
  final type = tripQrFileType(bytes);
  final name = 'qr_pago_express_${DateTime.now().millisecondsSinceEpoch}.${type.ext}';
  final saved = await saveTripQrImage(name, bytes);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(
        saved
            ? (kIsWeb ? 'QR descargado.' : 'QR guardado en tu galería.')
            : 'No se pudo guardar el QR. Revisa el permiso de fotos.',
      ),
    ),
  );
}

/// Botón redondo «QR de pago» del viaje. Solo aparece si el conductor tiene
/// su QR habilitado; si no, no ocupa lugar.
class TripPaymentQrButton extends StatefulWidget {
  final String tripId;
  final String driverName;
  final String vehicleLine;
  final String? amountText;

  const TripPaymentQrButton({
    super.key,
    required this.tripId,
    required this.driverName,
    required this.vehicleLine,
    this.amountText,
  });

  @override
  State<TripPaymentQrButton> createState() => _TripPaymentQrButtonState();
}

class _TripPaymentQrButtonState extends State<TripPaymentQrButton> {
  Uint8List? _bytes;
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    _load();
    // Si el conductor sube su QR con el viaje en curso, aparece solo.
    _retry = Timer.periodic(const Duration(seconds: 45), (_) {
      if (_bytes == null) _load();
    });
  }

  @override
  void didUpdateWidget(covariant TripPaymentQrButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tripId != widget.tripId) {
      _bytes = null;
      _load();
    }
  }

  @override
  void dispose() {
    _retry?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final id = widget.tripId;
    final bytes = await loadPassengerDriverPaymentQr(id);
    if (!mounted || id != widget.tripId) return;
    if (bytes != null && bytes.isNotEmpty) setState(() => _bytes = bytes);
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes == null) return const SizedBox.shrink();
    return Semantics(
      button: true,
      label: 'QR de pago',
      child: GestureDetector(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            fullscreenDialog: true,
            builder: (_) => TripPaymentQrScreen(
              bytes: bytes,
              driverName: widget.driverName,
              vehicleLine: widget.vehicleLine,
              amountText: widget.amountText,
            ),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    blurRadius: 12,
                    color: Color(0x40000000),
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              child: const Icon(
                Icons.qr_code_2_rounded,
                size: 36,
                color: _qrInk,
              ),
            ),
            const SizedBox(height: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(99),
                boxShadow: const [
                  BoxShadow(blurRadius: 6, color: Color(0x33000000)),
                ],
              ),
              child: const Text(
                'QR de pago',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: _qrInk,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// QR a pantalla completa, con «Ampliar» y «Descargar».
class TripPaymentQrScreen extends StatefulWidget {
  final Uint8List bytes;
  final String driverName;
  final String vehicleLine;
  final String? amountText;
  final Future<void> Function(BuildContext context, Uint8List bytes)?
  onDownload;

  const TripPaymentQrScreen({
    super.key,
    required this.bytes,
    required this.driverName,
    required this.vehicleLine,
    this.amountText,
    this.onDownload,
  });

  @override
  State<TripPaymentQrScreen> createState() => _TripPaymentQrScreenState();
}

class _TripPaymentQrScreenState extends State<TripPaymentQrScreen> {
  bool _enlarged = false;

  Widget _qr(double size) => Container(
    width: size,
    height: size,
    padding: EdgeInsets.all(size * .05),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: const Color(0xFFD1D5DB), width: 1.5),
    ),
    child: Image.memory(widget.bytes, fit: BoxFit.contain),
  );

  Widget _button({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool filled = false,
  }) => Expanded(
    child: SizedBox(
      height: 50,
      child: filled
          ? FilledButton.icon(
              onPressed: onTap,
              icon: Icon(icon, size: 20),
              label: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
              style: FilledButton.styleFrom(
                backgroundColor: _qrBlue,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                textStyle: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            )
          : OutlinedButton.icon(
              onPressed: onTap,
              icon: Icon(icon, size: 20, color: _qrInk),
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, style: const TextStyle(color: _qrInk)),
              ),
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: Color(0xFFD1D5DB)),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                textStyle: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final download = widget.onDownload ?? downloadTripPaymentQr;
    final amount = widget.amountText;
    final name = widget.driverName.trim().isEmpty
        ? 'Conductor'
        : widget.driverName.trim();
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.of(context).pop(),
                    constraints:
                        const BoxConstraints(minWidth: 48, minHeight: 48),
                    icon: const Icon(Icons.close_rounded, size: 28, color: _qrInk),
                  ),
                  const SizedBox(width: 4),
                  const Text(
                    'QR de pago',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                      color: _qrInk,
                    ),
                  ),
                ],
              ),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    children: [
                      SizedBox(height: _enlarged ? 8 : 20),
                      if (!_enlarged) ...[
                        const Text(
                          'Pagar a',
                          style: TextStyle(
                            fontSize: 13,
                            color: _qrMuted,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: _qrInk,
                          ),
                        ),
                        if (widget.vehicleLine.trim().isNotEmpty)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              widget.vehicleLine,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13,
                                color: _qrMuted,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        const SizedBox(height: 20),
                      ],
                      Center(
                        child: _qr(
                          _enlarged
                              ? width - 32
                              : 220,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (_enlarged)
                        Text(
                          name,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            color: _qrInk,
                          ),
                        ),
                      if (amount != null && amount.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(top: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 9,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE6EEFC),
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            'Tarifa del viaje · $amount',
                            style: const TextStyle(
                              color: _qrBlue,
                              fontWeight: FontWeight.w900,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                      if (!_enlarged)
                        const Padding(
                          padding: EdgeInsets.fromLTRB(8, 12, 8, 0),
                          child: Text(
                            'Puedes pagar antes de subir o al llegar. '
                            'Escanea este código con la app de tu banco.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: _qrMuted,
                              height: 1.4,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Row(
                children: [
                  _button(
                    icon: _enlarged
                        ? Icons.zoom_in_map_rounded
                        : Icons.zoom_out_map_rounded,
                    label: _enlarged ? 'Reducir' : 'Ampliar QR',
                    onTap: () => setState(() => _enlarged = !_enlarged),
                  ),
                  const SizedBox(width: 10),
                  _button(
                    icon: Icons.download_rounded,
                    label: 'Descargar',
                    filled: true,
                    onTap: () => download(context, widget.bytes),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
