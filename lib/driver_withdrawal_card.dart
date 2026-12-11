import 'package:flutter/material.dart';

import 'friendly_app_error.dart';
import 'money_format.dart';
import 'services/express_service.dart';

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
            border: Border.all(color: const Color(0xFFDDE6F4)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Retirar saldo',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _Box(
                      label: 'Retirable',
                      value: expressMoney(s['retirable'], cur),
                      bg: const Color(0xFFDCF3EA),
                      fg: const Color(0xFF12805C),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _Box(
                      label: 'No retirable',
                      value: expressMoney(s['non_retirable'], cur),
                      bg: const Color(0xFFECEFF5),
                      fg: const Color(0xFF55627D),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Retirable es lo que Express te pagó por cupones y viajes gratis de pasajeros. Tus recargas y bonos solo se usan dentro de la app.',
                style: TextStyle(fontSize: 12, color: Color(0xFF5D6B86)),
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
                    color: Color(0xFF8A5A00),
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
                            style: const TextStyle(fontWeight: FontWeight.w600),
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
            fontWeight: FontWeight.w900,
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
      'paid' => ('Pagado', const Color(0xFFDCF3EA), const Color(0xFF12805C)),
      'rejected' => (
        'Rechazado',
        const Color(0xFFECEFF5),
        const Color(0xFF55627D),
      ),
      _ => ('Pendiente', const Color(0xFFFDECCD), const Color(0xFFA15C00)),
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

class _WithdrawalSheet extends StatefulWidget {
  final ExpressService service;
  final Map<String, dynamic> status;
  const _WithdrawalSheet({required this.service, required this.status});

  @override
  State<_WithdrawalSheet> createState() => _WithdrawalSheetState();
}

class _WithdrawalSheetState extends State<_WithdrawalSheet> {
  final _amount = TextEditingController();
  final _dest = TextEditingController();
  String _method = 'bank';
  bool _busy = false;

  @override
  void dispose() {
    _amount.dispose();
    _dest.dispose();
    super.dispose();
  }

  double get _value =>
      double.tryParse(_amount.text.trim().replaceAll(',', '.')) ?? 0;

  Future<void> _submit() async {
    final s = widget.status;
    final cur = s['currency']?.toString() ?? 'BOB';
    final v = _value;
    String? err;
    if (v <= 0) {
      err = 'Escribe el monto que quieres retirar.';
    } else if (v < _num(s['min_amount'])) {
      err = 'El monto mínimo es ${expressMoney(s['min_amount'], cur)}.';
    } else if (s['max_amount'] != null && v > _num(s['max_amount'])) {
      err =
          'El monto máximo por retiro es ${expressMoney(s['max_amount'], cur)}.';
    } else if (v > _num(s['retirable'])) {
      err = 'Solo puedes retirar hasta ${expressMoney(s['retirable'], cur)}.';
    } else if (_method != 'cash' && _dest.text.trim().isEmpty) {
      err = 'Indica la cuenta o el QR donde recibirás el dinero.';
    }
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
      return;
    }
    setState(() => _busy = true);
    try {
      await widget.service.requestDriverWithdrawal(
        amount: v,
        method: _method,
        destination: _method == 'cash' ? null : _dest.text.trim(),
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
        SnackBar(
          content: Text(friendlyActionError('No se pudo pedir el retiro', e)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.status;
    final cur = s['currency']?.toString() ?? 'BOB';
    final v = _value;
    final fee = v > 0 ? withdrawalFee(v, s) : 0.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Retirar saldo',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 4),
            Text(
              'Disponible: ${expressMoney(s['retirable'], cur)} · Mínimo ${expressMoney(s['min_amount'], cur)}',
              style: const TextStyle(color: Color(0xFF5D6B86)),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('driver-withdrawal-amount'),
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Monto a retirar',
                prefixText: '$cur ',
                border: const OutlineInputBorder(),
                suffix: TextButton(
                  onPressed: () => setState(
                    () =>
                        _amount.text = _num(s['retirable']).toStringAsFixed(2),
                  ),
                  child: const Text('Todo'),
                ),
              ),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'bank', label: Text('Cuenta')),
                ButtonSegment(value: 'qr', label: Text('QR')),
                ButtonSegment(value: 'cash', label: Text('Efectivo')),
              ],
              selected: {_method},
              onSelectionChanged: (v) => setState(() => _method = v.first),
            ),
            if (_method != 'cash') ...[
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('driver-withdrawal-destination'),
                controller: _dest,
                decoration: InputDecoration(
                  labelText: _method == 'bank'
                      ? 'Banco y número de cuenta'
                      : 'Enlace o dato de tu QR',
                  border: const OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                border: Border.all(color: const Color(0xFFDDE6F4)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                children: [
                  _line('Monto', expressMoney(v, cur)),
                  _line('Comisión', expressMoney(fee, cur)),
                  const Divider(height: 14),
                  _line(
                    'Recibirás',
                    expressMoney(v > 0 ? v - fee : 0, cur),
                    bold: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Express revisa la solicitud y te avisa cuando esté pagada. El monto queda reservado mientras tanto.',
              style: TextStyle(fontSize: 12, color: Color(0xFF5D6B86)),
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
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          a,
          style: TextStyle(
            fontWeight: bold ? FontWeight.w800 : FontWeight.w500,
          ),
        ),
        Text(
          b,
          style: TextStyle(
            fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    ),
  );
}
