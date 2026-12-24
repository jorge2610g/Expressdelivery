import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/runtime_channel.dart';
import 'design/express_tokens.dart';
import 'friendly_app_error.dart';
import 'local_store_link.dart';
import 'restaurant_web_tools.dart';

/// Mensaje que el local manda a sus clientes.
String storeShareText(String name, String slug) =>
    'Mira el menú de $name y haz tu pedido aquí: ${localStoreUrl(slug)}';

/// PNG del QR, con margen blanco para imprimirlo.
Future<Uint8List> storeQrPng(String url) async {
  const size = 1024.0, margin = 96.0;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawRect(const Rect.fromLTWH(0, 0, size, size), Paint()..color = Colors.white)
    ..translate(margin, margin);
  QrPainter(
    data: url,
    version: QrVersions.auto,
    errorCorrectionLevel: QrErrorCorrectLevel.M,
    gapless: true,
  ).paint(canvas, const Size.square(size - 2 * margin));
  final image = await recorder.endRecording().toImage(size.toInt(), size.toInt());
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

/// «Compartir mi menú» del Perfil: la web propia del local, solo con su menú.
class StoreShareButton extends StatefulWidget {
  const StoreShareButton({super.key, required this.merchantId, this.debugLink});
  final String merchantId;

  /// Solo para pruebas: enlace sin red.
  final Map<String, dynamic>? debugLink;

  @override
  State<StoreShareButton> createState() => _StoreShareButtonState();
}

class _StoreShareButtonState extends State<StoreShareButton> {
  bool _busy = false;

  Future<void> _open() async {
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final Object? raw = widget.debugLink ??
          await Supabase.instance.client.rpc('marketplace_merchant_store_link_v1',
              params: {
                'p_merchant_id': widget.merchantId,
                'p_channel': ExpressRuntimeChannel.name,
              });
      final link = raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{};
      final slug = link['slug']?.toString() ?? '';
      if (slug.isEmpty) throw StateError('No se pudo abrir tu enlace.');
      if (!mounted) return;
      setState(() => _busy = false);
      await showDialog<void>(
        context: context,
        builder: (_) => StoreShareDialog(
          name: link['name']?.toString() ?? 'nuestro local',
          slug: slug,
          open: link['open'] == true,
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(friendlyAppError(e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        onPressed: _busy ? null : _open,
        icon: const Icon(Icons.share_outlined),
        label: const Text('Compartir mi menú'),
      );
}

class StoreShareDialog extends StatelessWidget {
  const StoreShareDialog(
      {super.key, required this.name, required this.slug, required this.open});
  final String name;
  final String slug;

  /// El local está publicado: el enlace ya muestra el menú.
  final bool open;

  Future<void> _copy(BuildContext context, String text, String done) async {
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(SnackBar(content: Text(done)));
  }

  Future<void> _launch(BuildContext context, Uri uri) async {
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened && context.mounted) {
      await _copy(context, localStoreUrl(slug), 'Enlace copiado.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final url = localStoreUrl(slug);
    return AlertDialog(
      title: const Text('Comparte tu menú'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Quien abra este enlace ve solo tu local: tu menú, tu información y '
                'tu carrito. Tus clientes entran con su cuenta de Express y los '
                'pedidos llegan a este panel.',
                style: TextStyle(color: ExpressColors.textMuted),
              ),
              if (!open) ...[
                const SizedBox(height: 10),
                const Text(
                  'Tu local todavía no está publicado: el enlace funcionará '
                  'cuando Express lo active.',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
              const SizedBox(height: 12),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: ExpressColors.raised,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: SelectableText(
                    url.replaceFirst('https://', ''),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Center(
                child: SizedBox.square(
                  dimension: 150,
                  child: QrImageView(
                    data: url,
                    backgroundColor: Colors.white,
                    errorCorrectionLevel: QrErrorCorrectLevel.M,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              const Text('QR para tu mesa, bolsa o vitrina',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: ExpressColors.textMuted)),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () => _launch(context,
                    Uri.https('wa.me', '/', {'text': storeShareText(name, slug)})),
                icon: const Icon(Icons.send_rounded),
                label: const Text('Enviar por WhatsApp'),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                OutlinedButton.icon(
                  onPressed: () => _copy(context, url, 'Enlace copiado.'),
                  icon: const Icon(Icons.copy_rounded),
                  label: const Text('Copiar enlace'),
                ),
                if (restaurantCanDownload)
                  OutlinedButton.icon(
                    onPressed: () async => restaurantDownloadBytes(
                        'menu-$slug.png', await storeQrPng(url), 'image/png'),
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('Descargar QR'),
                  ),
              ]),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Cerrar')),
        FilledButton(
            onPressed: () => _launch(context, Uri.parse(url)),
            child: const Text('Ver mi menú')),
      ],
    );
  }
}
