import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show FileOptions;

import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'design/express_tokens.dart';
import 'friendly_app_error.dart';
import 'money_format.dart';
import 'restaurant_ui.dart';

/// Balance en Bolivia: Express recibe los pagos por QR y le paga al local en cada corte; el
/// día del corte lo elige Express.
/// Aquí el local sube el QR donde quiere cobrar y ve cada pago con su comprobante.
class MarketplaceMerchantPayouts extends StatefulWidget {
  const MarketplaceMerchantPayouts({
    super.key,
    required this.merchantId,
    required this.data,
    required this.onChanged,
  });

  final String merchantId;
  final Map<String, dynamic> data;
  final VoidCallback onChanged;

  @override
  State<MarketplaceMerchantPayouts> createState() =>
      _MarketplaceMerchantPayoutsState();
}

class _MarketplaceMerchantPayoutsState
    extends State<MarketplaceMerchantPayouts> {
  static const _bucket = 'merchant-payouts';
  final _urls = <String, Future<String>>{};
  bool _busy = false;

  static List<Map<String, dynamic>> _rows(Object? value) => value is List
      ? [for (final r in value.whereType<Map>()) Map<String, dynamic>.from(r)]
      : const [];

  double _n(Object? value) => expressMoneyDouble(value) ?? 0;

  /// Día del corte según los datos (1 = lunes); lunes si no viene.
  String get _cutDay {
    final schedule = widget.data['schedule'];
    final day = schedule is Map ? schedule['weekday'] : null;
    const names = [
      'lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'
    ];
    return day is int && day >= 1 && day <= 7 ? names[day - 1] : names.first;
  }

  String _day(Object? value) {
    final d = DateTime.tryParse('$value');
    if (d == null) return '';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}';
  }

  Future<void> _uploadQr() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final image = await ImagePicker()
          .pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 90);
      if (image == null || !mounted) return;
      final bytes = await image.readAsBytes();
      if (bytes.lengthInBytes > 5 * 1024 * 1024) {
        messenger.showSnackBar(const SnackBar(
            content: Text('La imagen debe pesar menos de 5 MB.')));
        return;
      }
      if (!mounted) return;
      final yes = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('¿Este es tu QR de cobro?'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: Image.memory(bytes, fit: BoxFit.contain),
            ),
            const SizedBox(height: 12),
            const Text('Express te pagará a este QR. Revisa que sea el tuyo, '
                'que no tenga monto fijo y que no esté vencido.'),
          ]),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Sí, guardar')),
          ],
        ),
      );
      if (yes != true || !mounted) return;
      setState(() => _busy = true);
      final name = image.name.toLowerCase();
      final ext = name.endsWith('.png')
          ? 'png'
          : name.endsWith('.webp')
              ? 'webp'
              : 'jpg';
      final path =
          'qr/${widget.merchantId}/${DateTime.now().microsecondsSinceEpoch}.$ext';
      await supabase.storage.from(_bucket).uploadBinary(path, bytes,
          fileOptions: FileOptions(
              contentType: ext == 'jpg' ? 'image/jpeg' : 'image/$ext'));
      await supabase.rpc('marketplace_merchant_payout_qr_set_v1', params: {
        'p_merchant_id': widget.merchantId,
        'p_path': path,
        'p_channel': ExpressRuntimeChannel.name,
      });
      messenger.showSnackBar(
          const SnackBar(content: Text('QR guardado. Express te pagará ahí.')));
      if (mounted) widget.onChanged();
    } catch (e) {
      messenger.showSnackBar(SnackBar(
          content: Text(friendlyActionError('No se pudo guardar el QR', e))));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _open(String path, String title) => showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: SizedBox(width: 420, child: _image(path, 420)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cerrar')),
          ],
        ),
      );

  Widget _image(String path, double height) => FutureBuilder<String>(
        future: _urls[path] ??=
            supabase.storage.from(_bucket).createSignedUrl(path, 3600),
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return SizedBox(height: height);
          }
          if (!snapshot.hasData) return const Text('No se pudo abrir la imagen.');
          return ConstrainedBox(
            constraints: BoxConstraints(maxHeight: height),
            child: Image.network(snapshot.data!,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) =>
                    const Text('No se pudo abrir la imagen.')),
          );
        },
      );

  Widget _line(String label, String value, {bool strong = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
                      color: strong
                          ? ExpressColors.text
                          : ExpressColors.textMuted))),
          const SizedBox(width: 12),
          Text(value,
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: strong ? FontWeight.w900 : FontWeight.w700,
                  color: ExpressColors.text)),
        ]),
      );

  /// Cobrado por QR, menos comisión del efectivo, menos lo que quedó en contra.
  List<Widget> _breakdown(Map<String, dynamic> row, Object? currency,
      {String total = 'Recibes'}) {
    final carried = _n(row['carried_in']);
    final amount = _n(row['amount']);
    return [
      _line('Tus ventas cobradas por QR', expressMoney(row['collected'], currency)),
      _line('Comisión de pedidos en efectivo',
          '- ${expressMoney(row['commission'], currency)}'),
      if (carried < 0)
        _line('Saldo de la semana anterior',
            '- ${expressMoney(-carried, currency)}'),
      const Divider(height: 16),
      _line(amount < 0 ? 'Queda para descontar' : total,
          expressMoney(amount.abs(), currency),
          strong: true),
    ];
  }

  Widget _qrCard(Map<String, dynamic>? qr, bool canEdit) => RCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Tu QR para cobrar',
              style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w900,
                  color: ExpressColors.text)),
          const SizedBox(height: 4),
          Text(
              qr == null
                  ? 'Sube el QR de tu banco para que Express te pague. Créalo sin '
                      'monto y con la vigencia más larga.'
                  : 'Express te paga aquí. Cámbialo antes de que venza.',
              style: const TextStyle(
                  fontSize: 13, color: ExpressColors.textMuted)),
          if (qr != null) ...[
            const SizedBox(height: 12),
            Center(child: _image('${qr['path']}', 200)),
            const SizedBox(height: 6),
            Center(
              child: Text('Actualizado el ${_day(qr['updated_at'])}',
                  style: const TextStyle(
                      fontSize: 12, color: ExpressColors.textMuted)),
            ),
          ],
          if (canEdit) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: qr == null
                  ? FilledButton.icon(
                      onPressed: _busy ? null : _uploadQr,
                      icon: const Icon(Icons.qr_code_2_rounded),
                      label: Text(_busy ? 'Guardando…' : 'Subir mi QR'))
                  : OutlinedButton.icon(
                      onPressed: _busy ? null : _uploadQr,
                      icon: const Icon(Icons.qr_code_2_rounded),
                      label: Text(_busy ? 'Guardando…' : 'Cambiar QR')),
            ),
          ],
        ]),
      );

  Widget _payoutCard(Map<String, dynamic> payout, Object? currency) {
    final status = '${payout['status']}';
    final (color, label) = switch (status) {
      'paid' => (RUi.green, 'Pagado'),
      'carried' => (RUi.blue, 'Pasa a la siguiente'),
      _ => (RUi.amber, 'Por pagarte'),
    };
    final receipt = payout['receipt_path']?.toString() ?? '';
    final orders = _rows(payout['orders']);
    return RCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text(
                '${_day(payout['week_start'])} al ${_day(payout['week_end'])}',
                style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: ExpressColors.text)),
          ),
          RChip(label, color: color),
        ]),
        Text(orders.length == 1 ? '1 pedido entregado' : '${orders.length} pedidos entregados',
            style: const TextStyle(
                fontSize: 12.5, color: ExpressColors.textMuted)),
        const SizedBox(height: 10),
        ..._breakdown(payout, currency),
        if (receipt.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
                onPressed: () => _open(receipt, 'Comprobante de Express'),
                icon: const Icon(Icons.receipt_long_outlined, size: 18),
                label: const Text('Ver comprobante')),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final data = widget.data;
    final currency = data['currency'];
    final payouts = _rows(data['payouts']);
    final open = _rows(data['open']);
    final qrs = data['qr'];
    final raw = qrs is Map ? qrs[widget.merchantId] : null;
    final qr = raw is Map ? Map<String, dynamic>.from(raw) : null;
    final pending = payouts.where((p) => p['status'] == 'pending');
    final due = pending.fold<double>(0, (a, p) => a + _n(p['amount']));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      RHero(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('EXPRESS TE DEBE',
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  letterSpacing: .6,
                  color: Color(0xCCFFFFFF))),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(expressMoney(due, currency),
                style: const TextStyle(
                    fontSize: 44,
                    fontWeight: FontWeight.w900,
                    color: Colors.white)),
          ),
          const SizedBox(height: 4),
          Text(
              due > 0
                  ? (qr == null
                      ? 'Sube tu QR para que podamos pagarte.'
                      : 'Te pagamos a tu QR y verás aquí el comprobante.')
                  : 'El corte se cierra cada $_cutDay.',
              style: const TextStyle(fontSize: 15, color: Color(0xE6FFFFFF))),
        ]),
      ),
      const SizedBox(height: 16),
      _qrCard(qr, data['can_edit'] == true),
      if (open.isNotEmpty) ...[
        const SizedBox(height: 22),
        RSectionTitle('Semana en curso', sub: 'Se cierra el $_cutDay.'),
        RCard(
            child: Column(
                children: _breakdown(open.first, currency, total: 'Vas ganando'))),
      ],
      const SizedBox(height: 22),
      const RSectionTitle('Tus cortes'),
      if (payouts.isEmpty)
        REmpty(
            icon: Icons.account_balance_wallet_outlined,
            title: 'Todavía no hay cortes cerrados',
            sub: 'Aparecen el $_cutDay, con las entregas de la semana anterior.'),
      for (final payout in payouts)
        Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _payoutCard(payout, currency)),
    ]);
  }
}
