import 'package:flutter/material.dart';

/// Número corto del pedido de restaurante, el mismo que muestra la tarjeta del
/// repartidor: `#` y los 6 primeros caracteres del pedido en mayúsculas.
String restaurantOrderLabel(Map<String, dynamic> delivery) {
  final raw = (delivery['marketplace_order_id'] ?? delivery['id'] ?? '')
      .toString()
      .trim();
  if (raw.isEmpty) return '';
  final short = raw.length > 6 ? raw.substring(0, 6) : raw;
  return '#${short.toUpperCase()}';
}

/// Pregunta antes de retirar o entregar un pedido de restaurante, para que el
/// repartidor no lo haga por error. Devuelve `true` solo si confirma.
Future<bool> confirmRestaurantOrderStep(
  BuildContext context, {
  required String orderLabel,
  required bool pickup,
}) async {
  final pedido = orderLabel.isEmpty ? 'el pedido' : 'el pedido $orderLabel';
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(pickup ? 'Retirar pedido' : 'Entregar pedido'),
      content: Text(pickup
          ? '¿Estás seguro de retirar $pedido?'
          : '¿Estás seguro de entregar $pedido?'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Volver'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(pickup ? 'Sí, retirar' : 'Sí, entregar'),
        ),
      ],
    ),
  );
  return confirmed == true;
}

/// Mensaje para el repartidor según la respuesta del servidor al código.
/// `null` significa que el pedido quedó entregado.
String? marketDeliveryCodeMessage(Map<String, dynamic> result) {
  if (result['ok'] == true) return null;
  return switch (result['reason']?.toString()) {
    'no_code' =>
      'El cliente todavía no tiene su código. Pídele que abra «Código de entrega» en su app.',
    'too_many' =>
      'Demasiados códigos incorrectos. Espera unos minutos y vuelve a intentarlo.',
    _ => 'El código no coincide. Pídeselo nuevamente al cliente.',
  };
}

/// Pide el código de entrega de 6 dígitos que ve el cliente. [submit] envía el
/// código y devuelve `null` si el pedido quedó entregado o el mensaje de error
/// para mostrar. Devuelve `true` solo cuando el pedido quedó entregado.
Future<bool> showMarketDeliveryCodeDialog(
  BuildContext context, {
  required String orderLabel,
  required Future<String?> Function(String code) submit,
}) async {
  final delivered = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) => MarketDeliveryCodeDialog(
      orderLabel: orderLabel,
      submit: submit,
    ),
  );
  return delivered == true;
}

class MarketDeliveryCodeDialog extends StatefulWidget {
  const MarketDeliveryCodeDialog({
    super.key,
    required this.orderLabel,
    required this.submit,
  });

  final String orderLabel;
  final Future<String?> Function(String code) submit;

  @override
  State<MarketDeliveryCodeDialog> createState() =>
      _MarketDeliveryCodeDialogState();
}

class _MarketDeliveryCodeDialogState extends State<MarketDeliveryCodeDialog> {
  static final RegExp _codePattern = RegExp(r'^\d{6}$');

  final TextEditingController _controller = TextEditingController();
  String? _error;
  bool _busy = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_busy) return;
    final code = _controller.text.trim();
    if (!_codePattern.hasMatch(code)) {
      setState(() => _error = 'El código tiene 6 dígitos.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    String? error;
    try {
      error = await widget.submit(code);
    } catch (e) {
      error = 'No se pudo entregar. Revisa tu conexión e inténtalo de nuevo.';
    }
    if (!mounted) return;
    if (error == null) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final pedido = widget.orderLabel.isEmpty
        ? 'Pide al cliente el código de 6 dígitos que ve en su app.'
        : 'Pide al cliente el código de 6 dígitos del pedido ${widget.orderLabel}.';
    return AlertDialog(
      title: const Text('Código de entrega'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        enabled: !_busy,
        maxLength: 6,
        keyboardType: TextInputType.number,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w900,
          letterSpacing: 6,
        ),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
        onSubmitted: (_) => _send(),
        decoration: InputDecoration(
          hintText: '· · · · · ·',
          helperText: pedido,
          helperMaxLines: 3,
          errorText: _error,
          errorMaxLines: 3,
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _busy ? null : _send,
          child: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('Entregar'),
        ),
      ],
    );
  }
}
