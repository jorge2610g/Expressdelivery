import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'design/passenger_palette.dart';
import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';
import 'friendly_app_error.dart';
import 'services/express_service.dart';

double _num(Object? v) => v is num ? v.toDouble() : double.tryParse('$v') ?? 0;

/// Hoja «Retirar saldo». Solo es retirable lo que Express carga por beneficios
/// dados a pasajeros (cupones y viajes gratis). `true` si se envió la solicitud.
Future<bool> openDriverWithdrawal(
  BuildContext context,
  ExpressService service,
  Map<String, dynamic> status,
) async =>
    await showDriverSheet<bool>(
      context,
      builder: (_) => [_WithdrawalSheet(service: service, status: status)],
    ) ??
    false;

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
  String? _error;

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
      setState(() => _error = 'La imagen debe pesar menos de 5 MB.');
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

  /// Error del monto mientras se escribe; null si vale o está vacío.
  String? _amountError() {
    if (_amount.text.trim().isEmpty) return null;
    return _validateAmount();
  }

  String? _validate() => _validateAmount() ?? _validateDetails();

  String? _validateAmount() {
    final s = widget.status;
    final cur = s['currency']?.toString() ?? 'BOB';
    final v = _value;
    if (v <= 0) return 'Escribe el monto que quieres retirar.';
    if (v < _num(s['min_amount'])) {
      return 'El monto mínimo es ${driverMoney(s['min_amount'], cur)}.';
    }
    if (s['max_amount'] != null && v > _num(s['max_amount'])) {
      return 'El monto máximo por retiro es ${driverMoney(s['max_amount'], cur)}.';
    }
    if (v > _num(s['retirable'])) {
      return 'Solo puedes retirar hasta ${driverMoney(s['retirable'], cur)}.';
    }
    return null;
  }

  String? _validateDetails() {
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
      setState(() => _error = err);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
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
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context, true);
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Solicitud enviada. Te avisaremos cuando esté pagada.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = friendlyActionError('No se pudo pedir el retiro', e);
      });
    }
  }

  static const _gap = SizedBox(height: 12);

  Widget _bankForm() {
    final banks =
        _bolivia ? <String>[...boliviaBanks, otherBank] : <String>[otherBank];
    _bank ??= banks.first == otherBank ? otherBank : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_bolivia)
          DropdownButtonFormField<String>(
            key: const ValueKey('driver-withdrawal-bank'),
            initialValue: _bank,
            isExpanded: true,
            borderRadius: BorderRadius.circular(18),
            style: TextStyle(
              color: PassengerPalette.text(context),
              fontSize: 16.5,
              fontWeight: FontWeight.w800,
            ),
            decoration:
                driverFieldDecoration(context, 'Banco', hint: 'Elige el banco'),
            items: [
              for (final b in banks)
                DropdownMenuItem(value: b, child: Text(b)),
            ],
            onChanged: (v) => setState(() => _bank = v),
          ),
        if (_bank == otherBank) ...[
          if (_bolivia) _gap,
          DriverField(controller: _otherBank, label: 'Nombre del banco'),
        ],
        _gap,
        DriverSegments<String>(
          options: const [
            ('ahorro', 'Caja de ahorro'),
            ('corriente', 'Cta. corriente'),
          ],
          value: _accountType,
          onChanged: (v) => setState(() => _accountType = v),
        ),
        _gap,
        DriverField(
          key: const ValueKey('driver-withdrawal-account'),
          controller: _account,
          label: 'Número de cuenta',
          hint: 'Solo números',
          keyboardType: TextInputType.number,
        ),
        _gap,
        DriverField(
          controller: _holder,
          label: 'Nombre del titular',
          capitalization: TextCapitalization.words,
        ),
        _gap,
        DriverField(controller: _doc, label: 'CI del titular'),
      ],
    );
  }

  Widget _qrForm() => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          DriverSheetButton(
            key: const ValueKey('driver-withdrawal-qr-pick'),
            label: _qrBytes == null
                ? 'Subir imagen del QR'
                : 'Cambiar imagen del QR',
            icon: Icons.qr_code_2_rounded,
            outlined: true,
            onPressed: _pickQr,
          ),
          if (_qrBytes != null) ...[
            const SizedBox(height: 10),
            Center(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child:
                    Image.memory(_qrBytes!, height: 200, fit: BoxFit.contain),
              ),
            ),
          ],
          _gap,
          DriverField(
            controller: _holder,
            label: 'Nombre del titular (opcional)',
            capitalization: TextCapitalization.words,
          ),
        ],
      );

  void _setAmount(double value) => setState(() =>
      _amount.text = value == value.roundToDouble()
          ? value.toStringAsFixed(0)
          : value.toStringAsFixed(2));

  @override
  Widget build(BuildContext context) {
    final s = widget.status;
    final cur = s['currency']?.toString() ?? 'BOB';
    final v = _value;
    final fee = v > 0 ? withdrawalFee(v, s) : 0.0;
    final least = _num(s['min_amount']);
    final all = _num(s['retirable']);
    final amountError = _amountError();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DriverSheetTitle('Retirar saldo'),
        DriverField(
          key: const ValueKey('driver-withdrawal-amount'),
          controller: _amount,
          label: 'Monto a retirar',
          amount: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() => _error = null),
        ),
        _gap,
        DriverSegments<double>(
          options: [
            (least, 'Mínimo ${driverMoney(least, cur)}'),
            if (all > least) (all, 'Todo ${driverMoney(all, cur)}'),
          ],
          value: v,
          onChanged: _setAmount,
        ),
        if (amountError != null) ...[
          _gap,
          DriverBanner(
            tone: DriverTone.bad,
            icon: Icons.error_outline_rounded,
            title: amountError,
          ),
        ],
        _gap,
        DriverSegments<String>(
          options: const [('bank', 'Cuenta'), ('qr', 'QR')],
          value: _method,
          onChanged: (m) => setState(() => _method = m),
        ),
        _gap,
        if (_method == 'qr') _qrForm() else _bankForm(),
        _gap,
        DriverValues([
          ('Monto', driverMoney(v, cur), DriverValue.normal),
          ('Comisión', driverMoney(fee, cur), DriverValue.normal),
          (
            'Recibirás',
            driverMoney(v > 0 ? v - fee : 0, cur),
            DriverValue.total
          ),
        ]),
        _gap,
        const DriverText(
          'Express revisa la solicitud y te avisa cuando esté pagada. El monto '
          'queda reservado mientras tanto.',
        ),
        if (_error != null) ...[
          _gap,
          DriverBanner(
            tone: DriverTone.bad,
            icon: Icons.error_outline_rounded,
            title: _error!,
          ),
        ],
        const SizedBox(height: 14),
        DriverSheetButton(
          key: const ValueKey('driver-withdrawal-submit'),
          label: _busy ? 'Enviando…' : 'Solicitar retiro',
          onPressed: _busy || v <= 0 || amountError != null ? null : _submit,
        ),
      ],
    );
  }
}
