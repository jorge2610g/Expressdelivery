import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'friendly_app_error.dart';
import 'money_format.dart';
import 'services/express_service.dart';

import 'design/express_tokens.dart';
double _num(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;

/// Retiro de saldo del conductor. Solo es retirable lo que Express carga por
/// beneficios dados a pasajeros (cupones y viajes gratis). Se oculta cuando el
/// interruptor `driver_withdrawals_enabled` está apagado para la cuenta.
class DriverWithdrawalCard extends StatefulWidget {
  final ExpressService service;
  final VoidCallback? onChanged;

  const DriverWithdrawalCard({
    super.key,
    required this.service,
    this.onChanged,
  });

  @override
  State<DriverWithdrawalCard> createState() => _DriverWithdrawalCardState();
}

class _DriverWithdrawalCardState extends State<DriverWithdrawalCard> {
  late Future<Map<String, dynamic>> _future = _load();

  Future<Map<String, dynamic>> _load() => widget.service
      .driverWithdrawalStatus()
      .catchError((_) => <String, dynamic>{'enabled': false});

  void _reload() => setState(() => _future = _load());

  Future<void> _open(Map<String, dynamic> status) async {
    final done = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _WithdrawalSheet(service: widget.service, status: status),
    );
    if (done == true) {
      _reload();
      widget.onChanged?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snap) {
        final s = snap.data;
        if (s == null || s['enabled'] != true) return const SizedBox.shrink();
        final cur = s['currency']?.toString() ?? 'BOB';
        final canRequest = s['can_request'] == true;
        final reason = s['blocked_reason']?.toString();
        final history = (s['history'] is List)
            ? (s['history'] as List)
                  .whereType<Map>()
                  .map((e) => Map<String, dynamic>.from(e))
                  .toList()
            : <Map<String, dynamic>>[];
        return Container(
          key: const ValueKey('driver-withdrawal-card'),
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: ExpressColors.tile),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Retirar saldo',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _Box(
                      label: 'Retirable',
                      value: expressMoney(s['retirable'], cur),
                      bg: ExpressColors.tile,
                      fg: ExpressColors.text,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Box(
                      label: 'No retirable',
                      value: expressMoney(s['non_retirable'], cur),
                      bg: ExpressColors.tile,
                      fg: ExpressColors.textSoft,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Retirable es lo que Express te pagó por cupones y viajes gratis de pasajeros. Tus recargas y bonos solo se usan dentro de la app.',
                style: TextStyle(fontSize: 12, color: ExpressColors.textSoft),
              ),
              if (_num(s['pending_amount']) > 0) ...[
                const SizedBox(height: 6),
                Text(
                  'En revisión: ${expressMoney(s['pending_amount'], cur)}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  key: const ValueKey('driver-withdrawal-open'),
                  onPressed: canRequest ? () => _open(s) : null,
                  child: const Text('Retirar saldo'),
                ),
              ),
              if (!canRequest && reason != null) ...[
                const SizedBox(height: 6),
                Text(
                  reason,
                  style: const TextStyle(
                    fontSize: 12,
                    color: ExpressColors.text,
                  ),
                ),
              ],
              if (history.isNotEmpty) ...[
                const SizedBox(height: 10),
                for (final h in history.take(5))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Retiro ${expressMoney(h['amount'], cur)}',
                            style: const TextStyle(fontWeight: FontWeight.w500),
                          ),
                        ),
                        _Chip(status: h['status']?.toString() ?? ''),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _Box extends StatelessWidget {
  final String label;
  final String value;
  final Color bg;
  final Color fg;
  const _Box({
    required this.label,
    required this.value,
    required this.bg,
    required this.fg,
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 19,
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
      ],
    ),
  );
}

class _Chip extends StatelessWidget {
  final String status;
  const _Chip({required this.status});

  @override
  Widget build(BuildContext context) {
    final (label, bg, fg) = switch (status) {
      'paid' => ('Pagado', ExpressColors.tile, ExpressColors.text),
      'rejected' => (
        'Rechazado',
        ExpressColors.tile,
        ExpressColors.textSoft,
      ),
      _ => ('Pendiente', ExpressColors.tile, ExpressColors.text),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: fg),
      ),
    );
  }
}

/// Comisión que se descontará al pagar, igual que la calcula el servidor.
double withdrawalFee(double amount, Map<String, dynamic> s) {
  if (s['fee_enabled'] != true) return 0;
  final value = _num(s['fee_value']);
  if (value <= 0) return 0;
  final raw = s['fee_type'] == 'percent'
      ? (amount * value / 100 * 100).round() / 100
      : value;
  final cap = amount - 0.01;
  return raw > cap ? (cap < 0 ? 0 : cap) : raw;
}

/// Bancos de Bolivia que se ofrecen en el formulario. «Otro banco» deja escribir el nombre.
const List<String> boliviaBanks = <String>[
  'Banco Unión',
  'Banco Nacional de Bolivia (BNB)',
  'Banco Mercantil Santa Cruz',
  'Banco BISA',
  'Banco de Crédito (BCP)',
  'Banco Económico',
  'Banco Ganadero',
  'Banco Fassil',
  'Banco FIE',
  'Banco Fortaleza',
  'Banco Solidario (BancoSol)',
  'Banco Prodem',
  'Banco Ecofuturo',
  'Banco Comunidad',
];
const String otherBank = 'Otro banco';

/// Deja solo dígitos (se aceptan espacios y guiones al escribir).
String? cleanAccountNumber(String raw) {
  final digits = raw.replaceAll(RegExp(r'[\s-]'), '');
  return RegExp(r'^[0-9]{5,20}$').hasMatch(digits) ? digits : null;
}

class _WithdrawalSheet extends StatefulWidget {
  final ExpressService service;
  final Map<String, dynamic> status;
  const _WithdrawalSheet({required this.service, required this.status});

  @override
  State<_WithdrawalSheet> createState() => _WithdrawalSheetState();
}

class _WithdrawalSheetState extends State<_WithdrawalSheet> {
  final _amount = TextEditingController();
  final _account = TextEditingController();
  final _holder = TextEditingController();
  final _doc = TextEditingController();
  final _otherBank = TextEditingController();
  String _method = 'bank';
  String? _bank;
  String _accountType = 'ahorro';
  Uint8List? _qrBytes;
  String _qrExt = 'jpg';
  String _qrType = 'image/jpeg';
  bool _busy = false;

  bool get _bolivia =>
      (widget.status['currency']?.toString() ?? '').toUpperCase() == 'BOB';

  @override
  void dispose() {
    for (final c in [_amount, _account, _holder, _doc, _otherBank]) {
      c.dispose();
    }
    super.dispose();
  }

  double get _value =>
      double.tryParse(_amount.text.trim().replaceAll(',', '.')) ?? 0;

  Future<void> _pickQr() async {
    final file = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: 1600,
      imageQuality: 90,
    );
    if (file == null || !mounted) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    if (bytes.lengthInBytes > 5 * 1024 * 1024) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('La imagen debe pesar menos de 5 MB.')),
      );
      return;
    }
    final name = file.name.toLowerCase();
    final ext = name.endsWith('.png')
        ? 'png'
        : name.endsWith('.webp')
            ? 'webp'
            : 'jpg';
    setState(() {
      _qrBytes = bytes;
      _qrExt = ext;
      _qrType = ext == 'png'
          ? 'image/png'
          : ext == 'webp'
              ? 'image/webp'
              : 'image/jpeg';
    });
  }

  String? _validate() {
    final s = widget.status;
    final cur = s['currency']?.toString() ?? 'BOB';
    final v = _value;
    if (v <= 0) return 'Escribe el monto que quieres retirar.';
    if (v < _num(s['min_amount'])) {
      return 'El monto mínimo es ${expressMoney(s['min_amount'], cur)}.';
    }
    if (s['max_amount'] != null && v > _num(s['max_amount'])) {
      return 'El monto máximo por retiro es ${expressMoney(s['max_amount'], cur)}.';
    }
    if (v > _num(s['retirable'])) {
      return 'Solo puedes retirar hasta ${expressMoney(s['retirable'], cur)}.';
    }
    if (_method == 'qr') {
      if (_qrBytes == null) return 'Sube la imagen de tu QR.';
      return null;
    }
    final bank = _bank == otherBank ? _otherBank.text.trim() : (_bank ?? '');
    if (bank.length < 2) return 'Elige el banco.';
    if (cleanAccountNumber(_account.text) == null) {
      return 'El número de cuenta debe tener solo dígitos (entre 5 y 20).';
    }
    if (_holder.text.trim().length < 3) {
      return 'Escribe el nombre del titular de la cuenta.';
    }
    if (_doc.text.trim().length < 5) return 'Escribe el CI del titular.';
    return null;
  }

  Future<void> _submit() async {
    final err = _validate();
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    setState(() => _busy = true);
    try {
      final Map<String, dynamic> details;
      if (_method == 'qr') {
        final path =
            await widget.service.uploadWithdrawalQr(_qrBytes!, _qrExt, _qrType);
        details = {
          'qr_path': path,
          if (_holder.text.trim().isNotEmpty) 'holder_name': _holder.text.trim(),
        };
      } else {
        details = {
          'bank': _bank == otherBank ? _otherBank.text.trim() : _bank,
          'account_type': _accountType,
          'account_number': cleanAccountNumber(_account.text),
          'holder_name': _holder.text.trim(),
          'document_id': _doc.text.trim(),
        };
      }
      await widget.service.requestDriverWithdrawal(
        amount: _value,
        method: _method,
        details: details,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Solicitud enviada. Te avisaremos cuando esté pagada.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyActionError('No se pudo pedir el retiro', e))),
      );
    }
  }

  InputDecoration _dec(String label, {String? hint}) => InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(),
      );

  Widget _bankForm() {
    final banks = _bolivia ? <String>[...boliviaBanks, otherBank] : <String>[otherBank];
    _bank ??= banks.first == otherBank ? otherBank : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (_bolivia)
        DropdownButtonFormField<String>(
          key: const ValueKey('driver-withdrawal-bank'),
          initialValue: _bank,
          isExpanded: true,
          decoration: _dec('Banco'),
          items: [
            for (final b in banks) DropdownMenuItem(value: b, child: Text(b)),
          ],
          onChanged: (v) => setState(() => _bank = v),
        ),
      if (_bank == otherBank) ...[
        if (_bolivia) const SizedBox(height: 12),
        TextField(controller: _otherBank, decoration: _dec('Nombre del banco')),
      ],
      const SizedBox(height: 12),
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'ahorro', label: Text('Caja de ahorro')),
          ButtonSegment(value: 'corriente', label: Text('Cta. corriente')),
        ],
        selected: {_accountType},
        onSelectionChanged: (v) => setState(() => _accountType = v.first),
      ),
      const SizedBox(height: 12),
      TextField(
        key: const ValueKey('driver-withdrawal-account'),
        controller: _account,
        keyboardType: TextInputType.number,
        decoration: _dec('Número de cuenta', hint: 'Solo números'),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _holder,
        textCapitalization: TextCapitalization.words,
        decoration: _dec('Nombre del titular'),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _doc,
        decoration: _dec('CI del titular'),
      ),
    ]);
  }

  Widget _qrForm() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        OutlinedButton.icon(
          key: const ValueKey('driver-withdrawal-qr-pick'),
          onPressed: _pickQr,
          icon: const Icon(Icons.qr_code_2_rounded),
          label: Text(_qrBytes == null ? 'Subir imagen del QR' : 'Cambiar imagen'),
        ),
        if (_qrBytes != null) ...[
          const SizedBox(height: 10),
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.memory(_qrBytes!, height: 180, fit: BoxFit.contain),
            ),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: _holder,
          textCapitalization: TextCapitalization.words,
          decoration: _dec('Nombre del titular (opcional)'),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final s = widget.status;
    final cur = s['currency']?.toString() ?? 'BOB';
    final v = _value;
    final fee = v > 0 ? withdrawalFee(v, s) : 0.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Retirar saldo',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text(
              'Disponible: ${expressMoney(s['retirable'], cur)} · Mínimo ${expressMoney(s['min_amount'], cur)}',
              style: const TextStyle(color: ExpressColors.textSoft),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('driver-withdrawal-amount'),
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Monto a retirar',
                prefixText: '$cur ',
                border: const OutlineInputBorder(),
                suffix: TextButton(
                  onPressed: () => setState(
                      () => _amount.text = _num(s['retirable']).toStringAsFixed(2)),
                  child: const Text('Todo'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'bank', label: Text('Cuenta')),
                ButtonSegment(value: 'qr', label: Text('QR')),
                // Se deja visible pero apagado: el servidor también lo rechaza.
                ButtonSegment(value: 'cash', label: Text('Efectivo'), enabled: false),
              ],
              selected: {_method},
              onSelectionChanged: (v) => setState(() => _method = v.first),
            ),
            const SizedBox(height: 4),
            const Text('Efectivo: no disponible por ahora.',
                style: TextStyle(fontSize: 11, color: ExpressColors.textSoft)),
            const SizedBox(height: 12),
            if (_method == 'qr') _qrForm() else _bankForm(),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: ExpressColors.tile),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(children: [
                _line('Monto', expressMoney(v, cur)),
                _line('Comisión', expressMoney(fee, cur)),
                const Divider(height: 14),
                _line('Recibirás', expressMoney(v > 0 ? v - fee : 0, cur), bold: true),
              ]),
            ),
            const SizedBox(height: 8),
            const Text(
              'Express revisa la solicitud y te avisa cuando esté pagada. El monto queda reservado mientras tanto.',
              style: TextStyle(fontSize: 12, color: ExpressColors.textSoft),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                key: const ValueKey('driver-withdrawal-submit'),
                onPressed: _busy ? null : _submit,
                child: Text(_busy ? 'Enviando…' : 'Solicitar retiro'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _line(String a, String b, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(a, style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
          Text(b, style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w500)),
        ]),
      );
}
