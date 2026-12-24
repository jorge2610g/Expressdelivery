import 'dart:async';

import 'package:flutter/material.dart';

import 'core/runtime_channel.dart';
import 'services/express_service.dart';

/// Mensajes de texto del chat del pedido entre el local y el cliente.
List<Map<String, dynamic>> orderChatTexts(Object? messages) => [
      if (messages is List)
        for (final m in messages.whereType<Map>())
          if (m['message_type'] == 'text' && (m['body']?.toString().trim() ?? '').isNotEmpty)
            Map<String, dynamic>.from(m),
    ];

/// Chat del pedido. [asCustomer] dice de qué lado van los mensajes propios.
Future<void> showOrderChat(
  BuildContext context, {
  required ExpressService service,
  required String orderId,
  required String title,
  required bool asCustomer,
  Object? messages,
}) =>
    showDialog<void>(
      context: context,
      builder: (_) => OrderChatDialog(
        service: service,
        orderId: orderId,
        title: title,
        asCustomer: asCustomer,
        initial: orderChatTexts(messages),
      ),
    );

class OrderChatDialog extends StatefulWidget {
  const OrderChatDialog({
    super.key,
    required this.service,
    required this.orderId,
    required this.title,
    required this.asCustomer,
    this.initial = const [],
    this.live = true,
  });

  final ExpressService service;
  final String orderId;
  final String title;
  final bool asCustomer;
  final List<Map<String, dynamic>> initial;

  /// Falso solo en capturas y pruebas: sin red.
  final bool live;

  @override
  State<OrderChatDialog> createState() => _OrderChatDialogState();
}

class _OrderChatDialogState extends State<OrderChatDialog> {
  final _text = TextEditingController();
  late List<Map<String, dynamic>> _rows = widget.initial;
  Timer? _timer;
  bool _sending = false;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (!widget.live) return;
    _load();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _text.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    try {
      final d = await widget.service.marketplaceOrderDetail(widget.orderId);
      if (mounted) setState(() => _rows = orderChatTexts(d['messages']));
    } catch (_) {
      // Se queda lo que ya se ve; vuelve a leer en unos segundos.
    } finally {
      _loading = false;
    }
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await widget.service.marketplaceSendOrderMessage(orderId: widget.orderId, body: body);
      _text.clear();
      await _load();
    } catch (e) {
      _error = ExpressRuntimeChannel.userSafeError(e, fallback: 'No se pudo enviar. Intenta de nuevo.');
    }
    if (mounted) setState(() => _sending = false);
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    // El portal del local sigue su maqueta: mensajes desde arriba y ventana de 460.
    final local = !widget.asCustomer;
    return Dialog(
      clipBehavior: Clip.antiAlias,
      constraints: BoxConstraints(minWidth: 280, maxWidth: local ? 460 : 480),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: local ? 460 : 480, maxHeight: 520),
        child: Padding(
          padding: local ? const EdgeInsets.all(22) : const EdgeInsets.fromLTRB(20, 12, 12, 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(
                child: Text(widget.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: local ? 20 : 19, fontWeight: local ? FontWeight.w800 : FontWeight.w900)),
              ),
              IconButton(
                  tooltip: 'Cerrar',
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close_rounded)),
            ]),
            SizedBox(height: local ? 14 : 8),
            Flexible(
              child: Container(
                height: local ? 260 : 300,
                width: double.infinity,
                margin: EdgeInsets.only(right: local ? 0 : 8),
                decoration: BoxDecoration(
                    color: local
                        ? Theme.of(context).scaffoldBackgroundColor
                        : colors.surfaceContainerHighest.withValues(alpha: .5),
                    borderRadius: BorderRadius.circular(12)),
                child: _rows.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(
                              widget.asCustomer
                                  ? 'Escribe el primer mensaje. Le llega al local.'
                                  : 'Escribe el primer mensaje. Le llega a la app del cliente.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: colors.onSurfaceVariant)),
                        ),
                      )
                    // Invertida abre en el último mensaje; en el local, si caben
                    // todos, quedan arriba.
                    : Align(
                        alignment: local ? Alignment.topCenter : Alignment.bottomCenter,
                        child: ListView(
                          reverse: true,
                          shrinkWrap: local,
                          padding: const EdgeInsets.all(12),
                          children: [for (final m in _rows.reversed) _bubble(m, colors)],
                        ),
                      ),
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_error!, style: TextStyle(color: colors.error)),
              ),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  minLines: 1,
                  maxLines: 3,
                  maxLength: 500,
                  textInputAction: TextInputAction.send,
                  onSubmitted: (_) => _send(),
                  decoration: InputDecoration(
                      hintText: 'Escribe un mensaje',
                      counterText: '',
                      border: local ? null : const OutlineInputBorder()),
                ),
              ),
              IconButton(
                  tooltip: 'Enviar',
                  onPressed: _sending ? null : _send,
                  color: colors.primary,
                  icon: const Icon(Icons.send_rounded)),
            ]),
          ]),
        ),
      ),
    );
  }

  Widget _bubble(Map<String, dynamic> m, ColorScheme colors) {
    final mine = (m['sender_role'] == 'customer') == widget.asCustomer;
    return Align(
      alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(top: 8),
        constraints: const BoxConstraints(maxWidth: 320),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
        decoration: BoxDecoration(
            color: mine ? colors.primary : colors.surface, borderRadius: BorderRadius.circular(16)),
        child: Text(m['body'].toString().trim(),
            style: TextStyle(color: mine ? colors.onPrimary : colors.onSurface)),
      ),
    );
  }
}
