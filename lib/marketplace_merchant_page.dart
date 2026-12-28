import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException, PostgresChangeEvent, PostgresChangeFilter, PostgresChangeFilterType, RealtimeChannel;
import 'package:url_launcher/url_launcher.dart';

import 'design/express_skeleton.dart';
import 'core/runtime_channel.dart';
import 'core/supabase_client.dart' show supabase;
import 'design/express_tokens.dart';
import 'marketplace_chat_attachments.dart';
import 'marketplace_merchant_settlements.dart';
import 'marketplace_merchant_catalogue.dart';
import 'marketplace_order_chat.dart';
import 'marketplace_settlement_cards.dart';
import 'merchant_order_courier.dart';
import 'restaurant_courier_page.dart' show DeliveryProof, courierLocalTime;
import 'shipping_data.dart' show ShippingDeps;
import 'restaurant_order_alarm.dart';
import 'restaurant_printer.dart';
import 'restaurant_receipt.dart';
import 'restaurant_ui.dart';
import 'services/express_service.dart';

double _merchantNumber(Object? value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

String _merchantMoney(Object? value, String currency) {
  final amount = _merchantNumber(value);
  final code = currency.toUpperCase();
  if (code == 'CLP') {
    final raw = amount.round().toString();
    final grouped = raw.replaceAllMapped(
      RegExp(r'\B(?=(\d{3})+(?!\d))'),
      (_) => '.',
    );
    return 'CLP ' + grouped;
  }
  if (code == 'BOB') {
    final shown = amount == amount.roundToDouble()
        ? amount.toStringAsFixed(0)
        : amount.toStringAsFixed(2);
    return 'Bs ' + shown;
  }
  return code + ' ' + amount.toStringAsFixed(2);
}

/// Todos los valores que admite la base: ninguno debe llegar en inglés al local.
String marketplacePaymentStatusLabel(String value) => switch (value.toLowerCase()) {
  'pending' => 'Pendiente',
  'awaiting_merchant' => 'Por aceptar',
  'qr_pending' => 'Esperando pago',
  'paid' => 'Pagado',
  'refunded' => 'Reembolsado',
  'disabled' => 'Pago deshabilitado',
  'cancelled' => 'Cancelado',
  'expired' => 'Vencido',
  'awaiting_receipt' => 'Esperando comprobante',
  'under_review' => 'En revisión',
  'rejected' => 'Rechazado',
  _ => value.replaceAll('_', ' '),
};


String _orderStatusLabel(String status) => switch (status) {
  'awaiting_payment' => 'Esperando pago',
  'pending' || 'awaiting_merchant' => 'Nuevo',
  'awaiting_transfer' || 'payment_review' => 'Pago por revisar',
  'confirmed' => 'Confirmado',
  'preparing' => 'En preparación',
  'ready' => 'Listo para recoger',
  'searching_driver' => 'Buscando repartidor',
  'driver_assigned' => 'Repartidor asignado',
  'picked_up' => 'Pedido recogido',
  'delivering' => 'En camino',
  'delivered' => 'Entregado',
  'cancelled' => 'Cancelado',
  _ => status.replaceAll('_', ' '),
};

/// Etapa del pedido para filtros y colores: new, preparing, ready, delivery,
/// done, cancelled u other.
String _orderGroup(String status) => switch (status) {
  'pending' ||
  'awaiting_payment' ||
  'awaiting_merchant' ||
  'awaiting_transfer' ||
  'payment_review' => 'new',
  'confirmed' || 'preparing' => 'preparing',
  'ready' => 'ready',
  'searching_driver' ||
  'driver_assigned' ||
  'picked_up' ||
  'delivering' => 'delivery',
  'delivered' => 'done',
  'cancelled' => 'cancelled',
  _ => 'other',
};

Color _groupColor(String group) => switch (group) {
  'new' => RUi.amber,
  'preparing' => RUi.blue,
  'ready' => RUi.green,
  'delivery' => RUi.purple,
  'done' => ExpressColors.textMuted,
  'cancelled' => RUi.red,
  _ => ExpressColors.textSoft,
};

String _orderPayShort(String value) =>
    value.isEmpty ? 'Pago pendiente' : receiptPaymentLabel(value);

/// Código corto del pedido: el mismo en la lista, en el pedido y en la boleta.
String restaurantOrderCode(String id) =>
    id.length > 6 ? id.substring(0, 6).toUpperCase() : id.toUpperCase();

String _orderAgo(Object? value) {
  final t = DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  if (t == null) return '';
  final m = DateTime.now().difference(t).inMinutes;
  if (m < 1) return 'recién';
  if (m < 60) return 'hace $m min';
  final h = m ~/ 60;
  if (h < 24) return 'hace $h h';
  return 'hace ${h ~/ 24} d';
}

/// Posición del pedido en la barra de avance (0 a 5).
int _orderStageIndex(String status) => switch (status) {
  'confirmed' => 1,
  'preparing' => 2,
  'ready' || 'searching_driver' || 'driver_assigned' => 3,
  'picked_up' || 'delivering' => 4,
  'delivered' => 5,
  _ => 0,
};

class MarketplaceMerchantPanelPage extends StatefulWidget {
  final ExpressService service;
  final List<Map<String, dynamic>> access;

  /// Dentro del menú lateral del portal: sin barra superior ni cabecera propias.
  final bool embedded;

  /// Solo para capturas sin red: lista de pedidos y detalles por id.
  final List<Map<String, dynamic>>? debugOrders;
  final Map<String, Map<String, dynamic>>? debugOrderDetails;

  const MarketplaceMerchantPanelPage({
    super.key,
    required this.service,
    required this.access,
    this.embedded = false,
    this.debugOrders,
    this.debugOrderDetails,
  });

  @override
  State<MarketplaceMerchantPanelPage> createState() =>
      _MarketplaceMerchantPanelPageState();
}

class _MarketplaceMerchantPanelPageState
    extends State<MarketplaceMerchantPanelPage> {
  static const _ink = ExpressColors.text;
  static const _muted = ExpressColors.textMuted;

  String? merchantId;
  String _filter = 'active';
  String? _selectedId;
  late Future<List<Map<String, dynamic>>> future;
  RealtimeChannel? _liveChannel;
  bool _reloading = false;
  bool _reloadPending = false;

  @override
  void initState() {
    super.initState();
    merchantId = widget.access.isEmpty
        ? null
        : widget.access.first['merchant_id']?.toString();
    future = _load();
    _subscribeLive();
  }

  /// Recarga la lista al instante cuando cambia cualquier pedido del local.
  void _subscribeLive() {
    final id = merchantId;
    if (widget.debugOrders != null || id == null) return;
    _liveChannel = supabase
        .channel('market-merchant-$id')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'marketplace_order_live',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'merchant_id',
            value: id,
          ),
          callback: (_) {
            if (!mounted) return;
            if (_reloading) {
              _reloadPending = true; // se vuelve a recargar al terminar la actual
              return;
            }
            unawaited(_refresh());
          },
        )
        .subscribe();
  }

  @override
  void dispose() {
    final channel = _liveChannel;
    if (channel != null) unawaited(supabase.removeChannel(channel));
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final debug = widget.debugOrders;
    if (debug != null) return debug;
    final id = merchantId;
    if (id == null) return const [];
    return widget.service.marketplaceMerchantOrders(id);
  }

  Future<void> _refresh() async {
    if (_reloading) return;
    _reloading = true;
    try {
      setState(() => future = _load());
      await future;
    } catch (_) {
      // El FutureBuilder ya muestra el error; no se propaga desde el aviso en vivo.
    } finally {
      _reloading = false;
      if (_reloadPending && mounted) {
        _reloadPending = false;
        unawaited(_refresh());
      }
    }
  }

  Map<String, dynamic>? get currentMerchant {
    for (final row in widget.access) {
      if (row['merchant_id']?.toString() == merchantId) return row;
    }
    return null;
  }

  String _restaurantName() =>
      currentMerchant?['merchant_name']?.toString().trim().isNotEmpty == true
          ? currentMerchant!['merchant_name'].toString()
          : 'Restaurante';

  String _status(Map<String, dynamic> row) =>
      (row['status']?.toString() ?? 'pending').toLowerCase();

  bool _matches(Map<String, dynamic> row, String key) {
    final group = _orderGroup(_status(row));
    switch (key) {
      case 'all':
        return true;
      case 'active':
        return group != 'done' && group != 'cancelled';
      default:
        return group == key;
    }
  }

  String get _merchantName =>
      widget.access.isEmpty
          ? ''
          : widget.access.first['merchant_name']?.toString() ?? '';

  Future<void> _openOrder(Map<String, dynamic> row) async {
    final orderId = row['id']?.toString() ?? '';
    if (orderId.isEmpty) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RUi.themed(MarketplaceMerchantOrderPage(
          service: widget.service,
          orderId: orderId,
          summary: row,
          merchantName: _merchantName,
          debugDetail: widget.debugOrderDetails?[orderId],
        )),
      ),
    );
    if (mounted) _refresh();
  }

  Future<void> _openCatalogue() async {
    final id = merchantId;
    if (id == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RUi.themed(MarketplaceMerchantCataloguePage(
          merchantId: id,
          merchantName: _restaurantName(),
        )),
      ),
    );
    if (mounted) _refresh();
  }

  Future<void> _openSettlements() async {
    final id = merchantId;
    if (id == null) return;
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => RUi.themed(MarketplaceMerchantSettlementsPage(
          merchantId: id,
          merchantName: _restaurantName(),
        )),
      ),
    );
    if (mounted) _refresh();
  }

  Widget _header() => RCard(
    margin: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Pedidos recientes',
                    style: TextStyle(
                      color: _ink,
                      fontSize: 20,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _restaurantName(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _muted, fontSize: 13),
                  ),
                ],
              ),
            ),
            const RChip('Panel activo', color: RUi.green, icon: Icons.circle),
          ],
        ),
        if (widget.access.length > 1) ...[
          const SizedBox(height: 14),
          DropdownButtonFormField<String>(
            initialValue: merchantId,
            decoration: const InputDecoration(
              labelText: 'Restaurante',
              prefixIcon: Icon(Icons.storefront_outlined),
              border: OutlineInputBorder(),
            ),
            items: widget.access
                .map(
                  (row) => DropdownMenuItem<String>(
                    value: row['merchant_id']?.toString(),
                    child: Text(
                      row['merchant_name']?.toString() ?? 'Restaurante',
                    ),
                  ),
                )
                .toList(),
            onChanged: (value) {
              if (value == null) return;
              setState(() {
                merchantId = value;
                _filter = 'active';
                _selectedId = null;
                future = _load();
              });
            },
          ),
        ],
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: _openCatalogue,
              icon: const Icon(Icons.restaurant_menu_rounded),
              label: const Text('Menú y productos'),
            ),
            OutlinedButton.icon(
              onPressed: _openSettlements,
              icon: const Icon(Icons.account_balance_wallet_outlined),
              label: const Text('Pagos y liquidaciones'),
            ),
          ],
        ),
      ],
    ),
  );

  List<(String, String, int)> _tabs(List<Map<String, dynamic>> rows) {
    int count(String key) => rows.where((r) => _matches(r, key)).length;
    return [
      ('active', 'Activos', count('active')),
      ('new', 'Nuevos', count('new')),
      ('preparing', 'Preparando', count('preparing')),
      ('ready', 'Listos', count('ready')),
      ('delivery', 'En camino', count('delivery')),
      ('done', 'Entregados', count('done')),
      ('cancelled', 'Cancelados', count('cancelled')),
      ('all', 'Todos', rows.length),
    ];
  }

  Widget _pills(List<Map<String, dynamic>> rows, {required bool wide}) {
    final pills = [
      for (final (key, label, count) in _tabs(rows))
        RFilterPill(
          '$label · $count',
          selected: _filter == key,
          onTap: () => setState(() {
            _filter = key;
            _selectedId = null;
          }),
        ),
    ];
    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Wrap(spacing: 8, runSpacing: 8, children: pills),
          ),
          IconButton(
            tooltip: 'Actualizar pedidos',
            onPressed: _refresh,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      );
    }
    return RPills(children: pills);
  }

  Widget _orderCard(Map<String, dynamic> row, {bool selected = false}) {
    final status = _status(row);
    final group = _orderGroup(status);
    final color = _groupColor(group);
    final currency = row['currency_code']?.toString() ?? 'CLP';
    final id = row['id']?.toString() ?? '';
    final customer = row['customer_name']?.toString().trim() ?? '';
    final ago = _orderAgo(row['created_at']);
    final radius = BorderRadius.circular(14);
    return Material(
      color: ExpressColors.surface,
      shape: RoundedRectangleBorder(
        side: BorderSide(
          color: selected ? RUi.blue : ExpressColors.border,
          width: selected ? 2 : 1,
        ),
        borderRadius: radius,
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: id.isEmpty ? null : () => _onTapCard(row),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(width: 5, color: color),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            id.isEmpty ? 'Pedido' : '#${restaurantOrderCode(id)}',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: _ink,
                            ),
                          ),
                          if (row['is_priority'] == true) ...[
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.bolt_rounded,
                              size: 17,
                              color: RUi.amber,
                            ),
                          ],
                          const Spacer(),
                          Text(
                            _merchantMoney(row['total_amount'], currency),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w900,
                              color: _ink,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              customer.isEmpty ? 'Cliente Express' : customer,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                color: ExpressColors.textSoft,
                              ),
                            ),
                          ),
                          if (ago.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(left: 8),
                              child: Text(
                                ago,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: ExpressColors.textFaint,
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          RChip(_orderStatusLabel(status), color: color),
                          RChip(
                            _orderPayShort(
                              row['payment_method']?.toString() ?? '',
                            ),
                          ),
                          if (row['chat_waiting'] == true)
                            const RChip('Mensaje nuevo',
                                color: RUi.blue, icon: Icons.forum_outlined),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  bool _wide = false;

  void _onTapCard(Map<String, dynamic> row) {
    if (_wide) {
      setState(() => _selectedId = row['id']?.toString());
    } else {
      _openOrder(row);
    }
  }

  Widget _emptyState({required bool filtered}) => REmpty(
    icon: Icons.restaurant_menu_rounded,
    title: filtered ? 'No hay pedidos en esta sección' : 'Aún no hay pedidos',
    sub: 'Los nuevos pedidos aparecerán aquí para que puedas aceptarlos y prepararlos.',
    action: FilledButton.icon(
      onPressed: _refresh,
      icon: const Icon(Icons.refresh_rounded),
      label: const Text('Actualizar pedidos'),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (widget.access.isEmpty) {
      return const Scaffold(
        backgroundColor: ExpressColors.ground,
        body: Center(
          child: Text(
            'No tienes restaurantes vinculados a esta cuenta.',
            style: TextStyle(color: _muted),
          ),
        ),
      );
    }
    return Scaffold(
      backgroundColor: ExpressColors.ground,
      appBar: widget.embedded
          ? null
          : AppBar(
              backgroundColor: Colors.white,
              foregroundColor: _ink,
              surfaceTintColor: Colors.white,
              elevation: 0,
              title: const Text(
                'Panel del restaurante',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
              ),
              actions: [
                IconButton(
                  tooltip: 'Actualizar pedidos',
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: future,
        builder: (context, snapshot) {
          if (!snapshot.hasData &&
              snapshot.connectionState == ConnectionState.waiting) {
            return const ExpressSkeleton(ExpressSkeletonKind.list);
          }
          if (snapshot.hasError) {
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                _emptyState(filtered: false),
                const SizedBox(height: 12),
                Center(
                  child: Text(
                    ExpressRuntimeChannel.userSafeError(
                      snapshot.error,
                      fallback: 'No se pudieron cargar los pedidos.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: _muted),
                  ),
                ),
              ],
            );
          }

          final rows = snapshot.data ?? const <Map<String, dynamic>>[];
          final filtered = rows.where((r) => _matches(r, _filter)).toList();
          return LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 900;
              _wide = wide;
              if (!wide) return _narrow(rows, filtered);
              return _wideLayout(rows, filtered);
            },
          );
        },
      ),
    );
  }

  Widget _narrow(
    List<Map<String, dynamic>> rows,
    List<Map<String, dynamic>> filtered,
  ) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
        children: [
          if (!widget.embedded) _header(),
          _pills(rows, wide: false),
          const SizedBox(height: 14),
          if (filtered.isEmpty)
            _emptyState(filtered: _filter != 'all')
          else
            for (final row in filtered) ...[
              _orderCard(row),
              const SizedBox(height: 10),
            ],
        ],
      ),
    );
  }

  Widget _wideLayout(
    List<Map<String, dynamic>> rows,
    List<Map<String, dynamic>> filtered,
  ) {
    Map<String, dynamic>? selected;
    for (final r in filtered) {
      if (r['id']?.toString() == _selectedId) selected = r;
    }
    selected ??= filtered.isEmpty ? null : filtered.first;
    final selectedId = selected?['id']?.toString();
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (!widget.embedded) _header(),
          _pills(rows, wide: true),
          const SizedBox(height: 14),
          Expanded(
            child: filtered.isEmpty || selectedId == null
                ? SingleChildScrollView(
                    child: _emptyState(filtered: _filter != 'all'),
                  )
                : Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SizedBox(
                        width: 400,
                        child: ListView.separated(
                          padding: const EdgeInsets.only(bottom: 4),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, i) => _orderCard(
                            filtered[i],
                            selected: filtered[i]['id']?.toString() ==
                                selectedId,
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: MarketplaceMerchantOrderPage(
                          key: ValueKey('detail-$selectedId'),
                          service: widget.service,
                          orderId: selectedId,
                          summary: selected,
                          merchantName: _merchantName,
                          embedded: true,
                          onChanged: _refresh,
                          debugDetail: widget.debugOrderDetails?[selectedId],
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class MarketplaceMerchantOrderPage extends StatefulWidget {
  final ExpressService service;
  final String orderId;

  /// Fila del pedido en la lista (nombre del cliente, etc.), si ya se tiene.
  final Map<String, dynamic>? summary;

  /// Nombre del local para la boleta.
  final String merchantName;

  /// Dentro del panel de pedidos (pantalla ancha): sin barra superior propia.
  final bool embedded;

  /// Se llama tras una acción correcta para que la lista se actualice.
  final VoidCallback? onChanged;

  /// Solo para capturas sin red: respuesta de `marketplace_order_detail`.
  final Map<String, dynamic>? debugDetail;

  /// Solo para capturas/pruebas: respuesta de `marketplace_merchant_payments_get`.
  final Map<String, dynamic>? debugPayments;

  /// Solo para capturas/pruebas: respuesta de `marketplace_order_settlement_view`.
  final Map<String, dynamic>? debugSettlement;

  /// Solo para capturas/pruebas: respuesta de `marketplace_order_release_state_v1`.
  final Map<String, dynamic>? debugRelease;

  /// Solo para capturas/pruebas: respuesta de `marketplace_order_delivery_photo_v1` y
  /// enlace temporal de la foto.
  final Map<String, dynamic>? debugPhoto;
  final Future<String?> Function(String path)? proofUrl;

  /// Solo para capturas/pruebas: de dónde sale el repartidor
  /// (`marketplace_order_courier_v1`), sus rutas y el mapa sin fondo.
  final ShippingDeps? debugCourierDeps;

  /// Solo pruebas: devolución del pedido cancelado.
  final Map<String, dynamic>? debugRefund;

  const MarketplaceMerchantOrderPage({
    super.key,
    required this.service,
    required this.orderId,
    this.summary,
    this.merchantName = '',
    this.embedded = false,
    this.onChanged,
    this.debugDetail,
    this.debugPayments,
    this.debugSettlement,
    this.debugRelease,
    this.debugPhoto,
    this.proofUrl,
    this.debugCourierDeps,
    this.debugRefund,
  });

  @override
  State<MarketplaceMerchantOrderPage> createState() =>
      _MarketplaceMerchantOrderPageState();
}

class _MarketplaceMerchantOrderPageState
    extends State<MarketplaceMerchantOrderPage> {
  late Future<Map<String, dynamic>> future;
  bool busy = false;

  /// Nulo en capturas sin red: sin repartidor.
  late final ShippingDeps? _courierDeps =
      widget.debugCourierDeps ?? (widget.debugDetail == null ? ShippingDeps() : null);

  /// Pagos del local (cuentas, mensajes rápidos). Vacío o sin interruptor = chat como siempre.
  Map<String, dynamic> _pay = const {};
  bool _payRequested = false;

  /// Cuenta con el local (comisión Express). Vacío = pedido con las reglas anteriores.
  Map<String, dynamic> _settlement = const {};

  /// ¿Se puede cambiar la forma de pago? Vacío = no.
  Map<String, dynamic> _release = const {};

  /// Foto de la entrega (o el motivo de que no haya) de un pedido entregado.
  Map<String, dynamic> _photo = const {};

  Future<void> _fetchPhoto() async {
    if (widget.debugPhoto != null) {
      _photo = widget.debugPhoto!;
    } else if (widget.debugDetail == null) {
      try {
        final raw = await supabase.rpc('marketplace_order_delivery_photo_v1',
            params: {'p_order_id': widget.orderId});
        if (raw is Map) _photo = Map<String, dynamic>.from(raw);
      } catch (_) {} // Sin foto el pedido se ve igual.
    }
  }

  /// Devolución de un pedido cancelado y pagado. Vacío = como siempre.
  Map<String, dynamic> _refund = const {};

  Future<void> _fetchRefund() async {
    if (widget.debugRefund != null) {
      _refund = widget.debugRefund!;
    } else if (widget.debugDetail == null) {
      try {
        _refund = await widget.service.marketplaceOrderRefundView(widget.orderId);
      } catch (e) {
        // Servidor sin esta función (PGRST202): como siempre. Con otro fallo no se pide devolver a
        // mano: la devolución automática puede estar en curso.
        _refund = e is PostgrestException && e.code == 'PGRST202' || _refund['status'] != null
            ? _refund
            : const {'status': 'unknown'};
      }
    }
  }

  bool get _payOn => _pay['feature_enabled'] == true;
  List<Map<String, dynamic>> _payList(String key) => _pay[key] is List
      ? (_pay[key] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList()
      : <Map<String, dynamic>>[];

  Future<Map<String, dynamic>> _fetch() async {
    final detail = widget.debugDetail ??
        await widget.service.marketplaceOrderDetail(widget.orderId);
    if (widget.debugPayments != null) {
      _pay = widget.debugPayments!;
    } else if (!_payRequested && widget.debugDetail == null) {
      _payRequested = true;
      final order = detail['order'];
      final mid = order is Map ? order['merchant_id']?.toString() : null;
      if (mid != null && mid.isNotEmpty) {
        final p = await widget.service.marketplaceMerchantPaymentsGet(mid);
        if (mounted) _pay = p;
      }
    }
    if (widget.debugSettlement != null) {
      _settlement = widget.debugSettlement!;
    } else if (widget.debugDetail == null) {
      _settlement =
          await widget.service.marketplaceOrderSettlementView(widget.orderId);
    }
    if (widget.debugRelease != null) {
      _release = widget.debugRelease!;
    } else if (widget.debugDetail == null) {
      _release =
          await widget.service.marketplaceOrderReleaseState(widget.orderId);
    }
    final order = detail['order'];
    if (order is Map && order['status'] == 'delivered') await _fetchPhoto();
    if (order is Map &&
        order['status'] == 'cancelled' &&
        (order['payment_status'] == 'paid' || order['payment_status'] == 'refunded')) {
      await _fetchRefund();
    }
    return detail;
  }

  /// Cuenta guardada elegida para enviar (índice dentro de las activas).
  int _accIdx = 0;
  final _manualBank = TextEditingController();
  RealtimeChannel? _liveChannel;
  bool _loading = false;
  bool _refreshPending = false;

  @override
  void initState() {
    super.initState();
    future = _fetch();
    if (widget.debugDetail == null) {
      _liveChannel = supabase
          .channel('market-order-${widget.orderId}')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'marketplace_order_live',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'order_id',
              value: widget.orderId,
            ),
            callback: (_) {
              if (mounted) _refresh();
            },
          )
          .subscribe();
    }
  }

  @override
  void dispose() {
    final channel = _liveChannel;
    if (channel != null) unawaited(supabase.removeChannel(channel));
    _manualBank.dispose();
    super.dispose();
  }

  void _refresh() {
    // Una recarga en curso no se pisa con otra.
    if (_loading) {
      _refreshPending = true; // se vuelve a recargar al terminar la actual
      return;
    }
    _loading = true;
    final next = _fetch();
    setState(() {
      future = next;
    });
    unawaited(next.then<void>((_) {}, onError: (_) {}).whenComplete(() {
      _loading = false;
      if (_refreshPending && mounted) {
        _refreshPending = false;
        _refresh();
      }
    }));
  }

  Future<void> _action(Future<void> Function() task) async {
    if (busy) return;
    setState(() => busy = true);
    try {
      await task();
      if (mounted) {
        _refresh();
        widget.onChanged?.call();
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            ExpressRuntimeChannel.userSafeError(
              e,
              fallback: 'No se pudo completar la acción. Intenta nuevamente.',
            ),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _sendBankAccount(String accountId) async {
    await _action(() async {
      await widget.service.marketplaceMerchantSendBankAccount(
        orderId: widget.orderId,
        accountId: accountId,
      );
    });
  }

  /// Respaldo sin cuenta guardada: acepta el pedido y envía los datos escritos.
  Future<void> _sendManualBank() async {
    final text = _manualBank.text.trim();
    if (text.isEmpty) return;
    await _action(() async {
      await widget.service.marketplaceAcceptTransferOrder(widget.orderId);
      await widget.service.marketplaceSendOrderMessage(
        orderId: widget.orderId,
        body: text,
        messageType: 'bank_details',
      );
      _manualBank.clear();
    });
  }

  String _autoSearchTitle(Object? preparingAt) {
    final at = DateTime.tryParse(preparingAt?.toString() ?? '');
    final left = at == null ? 15 : 15 - DateTime.now().difference(at).inMinutes;
    return left > 0 ? 'Se busca repartidor en $left min' : 'Se busca repartidor ahora';
  }

  /// Datos del pedido abierto, para cancelar y escribir al cliente.
  Map<String, dynamic> _data = const {};
  Map<String, dynamic> get _order => _data['order'] is Map
      ? Map<String, dynamic>.from(_data['order'] as Map)
      : const <String, dynamic>{};
  String get _customerName {
    final c = _data['customer'];
    final name = c is Map ? c['name']?.toString().trim() ?? '' : '';
    return name.isNotEmpty ? name : widget.summary?['customer_name']?.toString().trim() ?? '';
  }

  Future<void> _cancel() async {
    if (busy || _dialogOpen) return;
    _dialogOpen = true;
    try {
      final done = await cancelRestaurantOrder(
        context,
        service: widget.service,
        order: {..._order, 'id': widget.orderId},
        code: restaurantOrderCode(widget.orderId),
        customer: _customerName,
      );
      if (done && mounted) {
        _refresh();
        widget.onChanged?.call();
      }
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _openChat() async {
    await showOrderChat(
      context,
      service: widget.service,
      orderId: widget.orderId,
      title: 'Chat con ${_customerName.isEmpty ? 'el cliente' : _customerName}',
      asCustomer: false,
      messages: _data['messages'],
    );
    if (mounted) {
      _refresh();
      widget.onChanged?.call();
    }
  }

  Future<void> _open(Uri uri) async {
    var ok = false;
    try {
      ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir en este equipo.')));
    }
  }

  /// Nombre, teléfono y correo del cliente, con las formas de hablarle.
  Widget _customerCard(Map<String, dynamic> contact, int chats) {
    final phone = contact['phone']?.toString().trim() ?? '';
    final email = contact['email']?.toString().trim() ?? '';
    final name = _customerName.isEmpty ? 'Cliente Express' : _customerName;
    final initials = name
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w.characters.first.toUpperCase())
        .join();
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    Widget button(String label, IconData icon, VoidCallback onTap) => OutlinedButton.icon(
          style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
          onPressed: onTap,
          icon: Icon(icon, size: 18),
          label: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
        );
    final buttons = [
      if (digits.isNotEmpty) ...[
        button('Llamar', Icons.call_rounded, () => _open(Uri(scheme: 'tel', path: phone.replaceAll(' ', '')))),
        button('WhatsApp', Icons.chat_rounded, () => _open(Uri.https('wa.me', '/$digits'))),
      ],
      button(chats > 0 ? 'Chat · $chats' : 'Chat', Icons.forum_outlined, _openChat),
      if (email.isNotEmpty)
        button('Correo', Icons.mail_outline, () => _open(Uri(scheme: 'mailto', path: email))),
    ];
    return _section(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _caption('Cliente'),
        Row(children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: ExpressColors.blueInk,
            child: Text(initials,
                style: const TextStyle(color: ExpressColors.blue, fontWeight: FontWeight.w900)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              if (phone.isNotEmpty)
                SelectableText(phone,
                    style: const TextStyle(fontSize: 13, color: ExpressColors.textMuted)),
              if (email.isNotEmpty)
                SelectableText(email,
                    style: const TextStyle(fontSize: 13, color: ExpressColors.textMuted)),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        LayoutBuilder(builder: (context, c) {
          final cols = (c.maxWidth >= 520 ? 4 : 2).clamp(1, buttons.length);
          final w = (c.maxWidth - 8 * (cols - 1)) / cols;
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (final b in buttons) SizedBox(width: w, child: b),
          ]);
        }),
      ]),
    );
  }

  Widget _preparingCard(bool auto, Object? preparingAt) => _section(
        child: Row(children: [
          const Icon(Icons.schedule_rounded, color: RUi.blue),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(auto ? _autoSearchTitle(preparingAt) : 'Tú decides cuándo buscar repartidor',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(
                  auto
                      ? 'Asignación automática: 15 min desde que empezó a prepararse. Si terminas antes, toca «Pedido listo».'
                      : 'Asignación manual: toca «Pedido listo» cuando esté terminado.',
                  style: const TextStyle(fontSize: 13, color: ExpressColors.textMuted)),
            ]),
          ),
        ]),
      );

  /// Motivo de la cancelación y qué hacer con el dinero si ya estaba pagado.
  Widget _cancelledCard(Map<String, dynamic> order) {
    final currency = order['currency_code']?.toString() ?? 'CLP';
    final who = _customerName.isEmpty ? 'al cliente' : 'a $_customerName';
    final amount = _merchantMoney(order['total_amount'], currency);
    final refund = order['payment_status'] == 'refunded'
        ? 'refunded'
        : _refund['status']?.toString();
    final error = (_refund['error']?.toString() ?? '').replaceFirst(RegExp(r'\.$'), '');
    final (String?, Color, Color) state = switch (refund) {
      'processing' => ('La devolución está en proceso', const Color(0xFFE8EEFB), const Color(0xFF0F2F7A)),
      'refunded' => ('Devuelto', const Color(0xFFE6F4EA), const Color(0xFF14532D)),
      'failed' => (
          'No se pudo devolver: ${error.isEmpty ? 'Mercado Pago no respondió' : error}. Express lo revisa',
          const Color(0xFFFEE2E2),
          const Color(0xFF991B1B)
        ),
      'none' => ('Se eligió no reembolsar', const Color(0xFFFEF0C7), const Color(0xFF93370D)),
      'pending' => ('Express decide la devolución', const Color(0xFFFEF0C7), const Color(0xFF93370D)),
      'unknown' => (
          'No pudimos comprobar la devolución. Vuelve a abrir el pedido antes de devolver dinero',
          const Color(0xFFFEF0C7),
          const Color(0xFF93370D)
        ),
      _ => (null, Colors.transparent, Colors.transparent),
    };
    return _section(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Cancelado por el local',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        const SizedBox(height: 4),
        Text('Motivo: ${order['cancel_reason'] ?? 'Sin motivo'}'),
        if (state.$1 != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(color: state.$2, borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              Icon(Icons.payments_outlined, size: 20, color: state.$3),
              const SizedBox(width: 8),
              Expanded(
                child: Text(state.$1!,
                    style: TextStyle(fontWeight: FontWeight.w800, color: state.$3)),
              ),
            ]),
          )
        else if (order['payment_status'] == 'paid')
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
                color: const Color(0xFFFEF0C7), borderRadius: BorderRadius.circular(12)),
            child: Row(children: [
              const Icon(Icons.payments_outlined, size: 20, color: RUi.amber),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                    order['collector'] == 'merchant'
                        ? 'Devuelve $amount $who: el dinero está en tu cuenta.'
                        : 'Hay que devolver $amount $who. ${restaurantRefundText(order)}',
                    style: const TextStyle(
                        fontWeight: FontWeight.w800, color: Color(0xFF93370D))),
              ),
            ]),
          ),
      ]),
    );
  }

  /// Frases claras del sistema según el estado (sin mensajes crudos).
  List<(bool, String)> _orderStatusLines({
    required String status,
    required String paymentStatus,
    required String paymentMethod,
    required bool hasBank,
    required bool hasReceipt,
  }) {
    final transfer = paymentMethod == 'transfer';
    final lines = <(bool, String)>[(true, 'Pedido recibido')];
    if (transfer) {
      lines.add((hasBank, hasBank
          ? 'Datos bancarios enviados al cliente'
          : 'Datos bancarios pendientes de enviar'));
      lines.add((
        hasReceipt,
        hasReceipt
            ? (paymentStatus == 'paid'
                ? 'Comprobante recibido y aprobado'
                : 'Comprobante recibido · revísalo arriba')
            : 'Esperando el comprobante del cliente'
      ));
    }
    final paid = paymentStatus == 'paid' || (!transfer && status != 'pending');
    final prep = {'preparing', 'ready', 'searching_driver', 'driver_assigned',
      'picked_up', 'delivering', 'delivered'}.contains(status);
    if (transfer) lines.add((paid, paid ? 'Pago aprobado' : 'Pago por aprobar'));
    lines.add((prep, prep ? 'Preparando el pedido' : 'Por preparar'));
    if (status == 'ready' || status == 'searching_driver') {
      lines.add((false, 'Buscando repartidor'));
    } else if (status == 'driver_assigned') {
      lines.add((true, 'Repartidor asignado · va camino al local'));
    } else if (status == 'picked_up' || status == 'delivering') {
      lines.add((true, 'Pedido en camino al cliente'));
    } else if (status == 'delivered') {
      lines.add((true, 'Pedido entregado'));
    } else if (status == 'cancelled' || status == 'rejected') {
      lines.add((true, 'Pedido cancelado'));
    }
    return lines;
  }

  /// Tarjeta por pasos del pago con transferencia.
  Widget _transferStepCard({
    required String status,
    required String paymentStatus,
    required String receiptPath,
    required Object? total,
    required String currency,
    required List<Map<String, dynamic>> messages,
  }) {
    Widget banner(String text, Color bg, Color fg) => Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            text,
            style: TextStyle(
                color: fg, fontWeight: FontWeight.w900, fontSize: 14),
          ),
        );
    String? lastBank;
    for (final m in messages) {
      if (m['message_type'] == 'bank_details' &&
          (m['body']?.toString() ?? '').trim().isNotEmpty) {
        lastBank = m['body'].toString();
      }
    }
    final totalRow = Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        const Expanded(
          child: Text('Total del pedido',
              style: TextStyle(color: ExpressColors.textMuted)),
        ),
        Text(_merchantMoney(total, currency),
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 22)),
      ]),
    );
    final children = <Widget>[];
    Color border = ExpressColors.border;

    if (status == 'awaiting_merchant') {
      border = const Color(0xFFF59E0B);
      final accounts = _payOn
          ? _payList('bank_accounts').where((a) => a['active'] != false).toList()
          : <Map<String, dynamic>>[];
      children.add(banner(
          'Paso 1 de 3 · Envía tus datos para que el cliente te pague',
          const Color(0xFFFEF0C7),
          const Color(0xFF93370D)));
      children.add(const SizedBox(height: 10));
      if (accounts.isNotEmpty) {
        final a = accounts[_accIdx % accounts.length];
        String line(String label, String key) {
          final v = a[key]?.toString().trim() ?? '';
          return v.isEmpty ? '' : '$label: $v\n';
        }
        final detail = (line('Banco', 'bank_name') +
                line('Tipo de cuenta', 'account_type') +
                line('N.º de cuenta', 'account_number') +
                line('Titular', 'holder_name') +
                line('RUT / documento', 'holder_tax_id') +
                line('Correo', 'email'))
            .trim();
        children.addAll([
          Text(a['label']?.toString() ?? 'Cuenta guardada',
              style: const TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: ExpressColors.ground,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(detail, style: const TextStyle(height: 1.4)),
          ),
          const SizedBox(height: 10),
          _actionButton(
            label: 'Enviar estos datos al cliente',
            icon: Icons.send_rounded,
            primary: true,
            onPressed: busy ? null : () => _sendBankAccount(a['id'].toString()),
          ),
          const SizedBox(height: 6),
          const Text('Al enviarlos aceptas el pedido.',
              style: TextStyle(color: ExpressColors.textMuted, fontSize: 12)),
          if (accounts.length > 1)
            TextButton(
              onPressed: busy ? null : () => setState(() => _accIdx++),
              child: const Text('Usar otra cuenta guardada'),
            ),
        ]);
      } else {
        children.addAll([
          Text(
            _payOn
                ? 'No tienes cuentas guardadas. Guárdalas en Pagos o escribe tus datos aquí.'
                : 'Escribe tus datos bancarios para enviarlos al cliente.',
            style: const TextStyle(color: ExpressColors.textMuted),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _manualBank,
            minLines: 3,
            maxLines: 6,
            decoration: const InputDecoration(
              hintText: 'Banco, tipo de cuenta, número, titular, RUT…',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 10),
          _actionButton(
            label: 'Enviar estos datos al cliente',
            icon: Icons.send_rounded,
            primary: true,
            onPressed: busy ? null : _sendManualBank,
          ),
          const SizedBox(height: 6),
          const Text('Al enviarlos aceptas el pedido.',
              style: TextStyle(color: ExpressColors.textMuted, fontSize: 12)),
        ]);
      }
      children.addAll([
        const SizedBox(height: 6),
        _actionButton(
          label: 'No puedo atender · cancelar',
          icon: Icons.cancel_outlined,
          danger: true,
          onPressed: busy ? null : _cancel,
        ),
      ]);
    } else if (paymentStatus == 'under_review') {
      border = const Color(0xFFEA580C);
      children.addAll([
        banner('Paso 3 de 3 · Revisa en tu banco que llegó el dinero',
            const Color(0xFFFFEDD5), const Color(0xFF9A3412)),
        const SizedBox(height: 10),
        if (receiptPath.isNotEmpty)
          Center(
            child: MarketplaceChatAttachment(
              objectPath: receiptPath,
              maxWidth: 520,
              maxHeight: 420,
              zoomable: true,
            ),
          ),
        const SizedBox(height: 8),
        totalRow,
        const SizedBox(height: 8),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: const Color(0xFF16A34A),
            minimumSize: const Size(0, 52),
          ),
          onPressed: busy ? null : () => _review(true),
          icon: const Icon(Icons.check_rounded),
          label: const Text('Sí, recibí el pago',
              style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: const Color(0xFFDC2626),
            side: const BorderSide(color: Color(0xFFDC2626), width: 2),
            minimumSize: const Size(0, 52),
          ),
          onPressed: busy ? null : () => _review(false),
          icon: const Icon(Icons.close_rounded),
          label: const Text('No llegó · pedir otro comprobante',
              style: TextStyle(fontWeight: FontWeight.w800)),
        ),
      ]);
    } else if (status == 'awaiting_transfer') {
      border = ExpressColors.blue;
      children.addAll([
        banner('Paso 2 de 3 · El cliente está transfiriendo',
            const Color(0xFFDBEAFE), const Color(0xFF1E40AF)),
        const SizedBox(height: 10),
        if (lastBank != null) ...[
          const Text('Datos enviados ✓',
              style: TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: ExpressColors.ground,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(lastBank, style: const TextStyle(height: 1.4)),
          ),
          const SizedBox(height: 8),
        ],
        Text(
          paymentStatus == 'rejected'
              ? 'Rechazaste el comprobante anterior · esperando otro'
              : 'Esperando el comprobante',
          style: const TextStyle(color: ExpressColors.textMuted),
        ),
      ]);
    } else if (status == 'preparing' && paymentStatus == 'paid') {
      border = const Color(0xFF16A34A);
      children.addAll([
        banner('Pedido pagado · ya está en Preparando',
            const Color(0xFFDCFCE7), const Color(0xFF166534)),
        const SizedBox(height: 8),
        const Text('No cobres al repartidor ni al cliente.',
            style: TextStyle(fontWeight: FontWeight.w700)),
      ]);
    } else {
      return const SizedBox.shrink();
    }
    return _section(
      border: border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Future<void> _setStatus(String status) async {
    await _action(() async {
      await widget.service.marketplaceSetOrderStatus(
        orderId: widget.orderId,
        status: status,
      );
    });
  }

  Future<void> _review(bool approve) async {
    await _action(() async {
      await widget.service.marketplaceReviewTransfer(
        orderId: widget.orderId,
        approve: approve,
        note: approve
            ? 'Transferencia aprobada por el comercio.'
            : 'Comprobante rechazado. Envía uno nuevo.',
      );
    });
  }

  static const String _cashWarning =
      ' Úsalo solo si el cliente no transfirió o si ya le devolviste la '
      'transferencia: el repartidor le cobrará el total en efectivo.';

  bool _dialogOpen = false;

  Future<bool> _confirmChange(String title, String body) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Confirmar'),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _changePayment(String method) async {
    if (busy || _dialogOpen) return;
    _dialogOpen = true;
    try {
      await _changePaymentConfirmed(method);
    } finally {
      _dialogOpen = false;
    }
  }

  Future<void> _changePaymentConfirmed(String method) async {
    final toCash = method == 'cash';
    final sure = await _confirmChange(
      toCash ? 'Cambiar a efectivo' : 'Cambiar a transferencia',
      toCash
          ? 'El cliente pagará en efectivo al repartidor.$_cashWarning'
          : 'El cliente pagará por transferencia al local.',
    );
    if (!sure || !mounted) return;
    await _action(() async {
      await widget.service.marketplaceMerchantChangePayment(
          orderId: widget.orderId, method: method);
    });
  }

  Widget _moneyLine(
    String label,
    Object? value,
    String currency, {
    bool strong = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                color: strong ? ExpressColors.text : ExpressColors.textSoft,
                fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
              ),
            ),
          ),
          Text(
            _merchantMoney(value, currency),
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: strong ? FontWeight.w900 : FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _section({required Widget child, Color? color, Color? border}) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(18),
        decoration: RUi.card(color: color, border: border),
        child: child,
      );

  Widget _caption(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text.toUpperCase(),
      style: const TextStyle(
        fontSize: 11.5,
        letterSpacing: .6,
        fontWeight: FontWeight.w800,
        color: ExpressColors.textMuted,
      ),
    ),
  );

  Widget _progress(String status, Color color) {
    const labels = [
      'Nuevo',
      'Aceptado',
      'Preparando',
      'Listo',
      'Recogido',
      'Entregado',
    ];
    final current = _orderStageIndex(status);
    // Los seis nombres van del mismo tamaño; en el teléfono, más chicos para que quepan.
    final size = RUi.wide(context) ? 11.5 : 8.5;
    return Row(
      children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: i == labels.length - 1 ? 0 : 5),
              child: Column(
                children: [
                  Container(
                    height: 6,
                    decoration: BoxDecoration(
                      color: i <= current ? color : ExpressColors.raised,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      labels[i],
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: size,
                        fontWeight: FontWeight.w800,
                        color: i == current
                            ? color
                            : ExpressColors.textFaint,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// Foto con la que se entregó (la de recogida no llega aquí) o el motivo.
  List<Widget> _proofSection() {
    final path = _photo['path']?.toString() ?? '';
    final skipped = _photo['skip_reason']?.toString() ?? '';
    if (path.isEmpty && skipped.isEmpty) return const [];
    return [
      const SizedBox(height: 14),
      _section(
        child: path.isEmpty
            ? Text('Sin foto: $skipped')
            : DeliveryProof(
                key: ValueKey(path),
                path: path,
                when: _photo['at'] == null ? '' : courierLocalTime(_photo['at']),
                url: widget.proofUrl ?? ShippingDeps().proofUrl),
      ),
    ];
  }

  Widget _actionButton({
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
    bool primary = false,
    bool danger = false,
  }) {
    final style = ButtonStyle(
      minimumSize: const WidgetStatePropertyAll(Size(0, 52)),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 20),
      ),
      textStyle: WidgetStatePropertyAll(
        TextStyle(
          fontFamily: ExpressType.family,
          fontSize: 16,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    if (primary) {
      return FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label),
        style: style.merge(
          FilledButton.styleFrom(backgroundColor: RUi.green),
        ),
      );
    }
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label),
      style: style.merge(
        OutlinedButton.styleFrom(
          foregroundColor: danger ? RUi.red : RUi.blue,
          side: BorderSide(color: danger ? ExpressColors.coralLine : RUi.line),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: future,
      builder: (context, snapshot) {
        Widget framed(Widget body) {
          if (widget.embedded) {
            return Container(
              decoration: RUi.card(color: ExpressColors.ground),
              clipBehavior: Clip.antiAlias,
              child: body,
            );
          }
          return Scaffold(
            backgroundColor: ExpressColors.ground,
            appBar: AppBar(
              title: const Text(
                'Gestionar pedido',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
              actions: [
                IconButton(
                  onPressed: _refresh,
                  icon: const Icon(Icons.refresh_rounded),
                ),
              ],
            ),
            body: body,
          );
        }

        if (!snapshot.hasData &&
            snapshot.connectionState == ConnectionState.waiting) {
          return framed(const ExpressSkeleton(ExpressSkeletonKind.detail));
        }
        if (snapshot.hasError) {
          return framed(
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: REmpty(
                  icon: Icons.error_outline_rounded,
                  title: 'No se pudo cargar el pedido',
                  sub: ExpressRuntimeChannel.userSafeError(
                    snapshot.error,
                    fallback: 'Intenta nuevamente.',
                  ),
                  action: OutlinedButton.icon(
                    onPressed: _refresh,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Reintentar'),
                  ),
                ),
              ),
            ),
          );
        }

        final data = snapshot.data ?? const <String, dynamic>{};
        _data = data;
        final order = data['order'] is Map
            ? Map<String, dynamic>.from(data['order'] as Map)
            : <String, dynamic>{};
        final financials = data['financials'] is Map
            ? Map<String, dynamic>.from(data['financials'] as Map)
            : <String, dynamic>{};
        final items = data['items'] is List
            ? (data['items'] as List)
                .whereType<Map>()
                .map((row) => Map<String, dynamic>.from(row))
                .toList()
            : <Map<String, dynamic>>[];
        final messages = data['messages'] is List
            ? (data['messages'] as List)
                .whereType<Map>()
                .map((row) => Map<String, dynamic>.from(row))
                .toList()
            : <Map<String, dynamic>>[];

        final status = order['status']?.toString() ?? '';
        final paymentStatusKey = order['payment_status']?.toString() ?? '';
        final paymentStatus = marketplacePaymentStatusLabel(paymentStatusKey);
        final paymentMethod = order['payment_method']?.toString() ?? '';
        final currency = order['currency_code']?.toString() ?? 'CLP';

        final receiptPath = order['transfer_receipt_url']?.toString() ?? '';
        final canConfirm = status == 'pending' &&
            (paymentMethod == 'cash' ||
                (paymentMethod == 'global_qr' && paymentStatusKey == 'paid'));
        final canPrepare = status == 'confirmed';
        final canReady = status == 'preparing';
        // El local no marca nada: el repartidor confirma el pago en su teléfono.
        final settlementCard = _settlement['applies'] == true &&
                !const {'pending', 'awaiting_payment', 'awaiting_merchant',
                  'awaiting_transfer', 'payment_review', 'cancelled'}.contains(status)
            ? MerchantSettlementCard(
                view: _settlement,
                changeTo: _release['can_change_payment'] == true
                    ? (paymentMethod == 'cash' ? 'transfer' : 'cash')
                    : null,
                onChangePayment: busy ? null : _changePayment,
              )
            : null;
        final auto = data['merchant'] is Map &&
            (data['merchant'] as Map)['auto_assign'] == true;
        final contact = data['customer'] is Map
            ? Map<String, dynamic>.from(data['customer'] as Map)
            : const <String, dynamic>{};
        final canCancel = !const {'picked_up', 'delivering', 'delivered', 'cancelled'}
            .contains(status);

        final group = _orderGroup(status);
        final color = _groupColor(group);
        final code = restaurantOrderCode(widget.orderId);
        final customer = _customerName;
        final ago = _orderAgo(order['created_at']);
        final note = receiptOrderNote(order);
        final address = order['dropoff_address']?.toString().trim() ?? '';
        final distance = _merchantNumber(order['distance_km']);
        final total = financials['customer_total'] ?? order['total_amount'];

        final actions = <Widget>[
          if (canConfirm)
            _actionButton(
              label: 'Confirmar pedido',
              icon: Icons.check_rounded,
              primary: true,
              onPressed: busy ? null : () => _setStatus('confirmed'),
            ),
          if (canPrepare)
            _actionButton(
              label: 'Empezar preparación',
              icon: Icons.soup_kitchen_outlined,
              primary: true,
              onPressed: busy ? null : () => _setStatus('preparing'),
            ),
          if (canReady)
            _actionButton(
              label: 'Pedido listo · buscar repartidor',
              icon: Icons.delivery_dining_rounded,
              primary: true,
              onPressed: busy ? null : () => _setStatus('ready'),
            ),
        ];

        final headerCard = _section(
          child: LayoutBuilder(
            builder: (context, c) {
              final narrow = c.maxWidth < 520;
              final title = Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ('${_orderStatusLabel(status)}'
                            '${ago.isEmpty ? '' : ' · $ago'}')
                        .toUpperCase(),
                    style: TextStyle(
                      fontSize: 12,
                      letterSpacing: .5,
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '#$code',
                        style: const TextStyle(
                          fontSize: 28,
                          height: 1.2,
                          fontWeight: FontWeight.w900,
                          color: ExpressColors.text,
                        ),
                      ),
                      if (order['is_priority'] == true)
                        const RChip(
                          'Prioritario',
                          color: RUi.amber,
                          icon: Icons.bolt_rounded,
                        ),
                    ],
                  ),
                  if (customer.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        customer,
                        style: const TextStyle(
                          color: ExpressColors.textSoft,
                        ),
                      ),
                    ),
                ],
              );
              final totalBox = Column(
                crossAxisAlignment:
                    narrow ? CrossAxisAlignment.start : CrossAxisAlignment.end,
                children: [
                  const Text(
                    'Total',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: ExpressColors.textMuted,
                    ),
                  ),
                  Text(
                    _merchantMoney(total, currency),
                    style: const TextStyle(
                      fontSize: 28,
                      height: 1.25,
                      fontWeight: FontWeight.w900,
                      color: ExpressColors.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  RChip('${_orderPayShort(paymentMethod)} · $paymentStatus'),
                ],
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (narrow) ...[
                    title,
                    const SizedBox(height: 12),
                    totalBox,
                  ] else
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [Expanded(child: title), totalBox],
                    ),
                  const SizedBox(height: 16),
                  if (group == 'cancelled')
                    const RChip('Pedido cancelado', color: RUi.red)
                  else
                    _progress(status, color),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    child: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () => printReceiptsWithNotice(
                          context,
                          () async => [
                            buildReceipt(
                              data,
                              orderId: widget.orderId,
                              customerName: customer,
                              merchantName: widget.merchantName,
                            ),
                          ],
                          merchantName: widget.merchantName,
                        ),
                        icon: const Icon(Icons.print_outlined, size: 19),
                        label: const Text('Imprimir boleta'),
                      ),
                      if (canCancel)
                        TextButton(
                          style: TextButton.styleFrom(foregroundColor: RUi.red),
                          onPressed: busy ? null : _cancel,
                          child: const Text('Cancelar pedido'),
                        ),
                    ],
                  )),
                ],
              );
            },
          ),
        );

        final productsCard = _section(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Productos',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              if (items.isEmpty)
                const Text(
                  'Sin productos registrados.',
                  style: TextStyle(color: ExpressColors.textMuted),
                ),
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0)
                  const Divider(height: 1, color: ExpressColors.border),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${items[i]['quantity'] ?? 1}× '
                              '${items[i]['product_name'] ?? 'Producto'}',
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            for (final (g, names) in receiptModifiers(
                              items[i]['selected_modifiers'],
                            ))
                              Text(
                                '${g.isEmpty ? '' : '$g: '}${names.join(', ')}',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  color: ExpressColors.textSoft,
                                ),
                              ),
                            if ((items[i]['customer_note']?.toString().trim() ??
                                    '')
                                .isNotEmpty)
                              Text(
                                '«${items[i]['customer_note'].toString().trim()}»',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: ExpressColors.amber,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Text(
                        _merchantMoney(items[i]['line_total'], currency),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              if (note.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: ExpressColors.amberInk,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(
                        Icons.sticky_note_2_outlined,
                        size: 18,
                        color: ExpressColors.amber,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '«$note»',
                          style: const TextStyle(fontSize: 14, height: 1.3),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        );

        final deliveryCard = _section(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _caption('Entrega'),
              Text(
                address.isEmpty ? 'Dirección no disponible' : address,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (distance > 0)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '${distance.toStringAsFixed(1).replaceAll('.', ',')} km',
                    style: const TextStyle(color: ExpressColors.textMuted),
                  ),
                ),
            ],
          ),
        );

        final moneyCard = _section(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _caption('Resumen económico'),
              _moneyLine(
                'Total pagado por cliente',
                financials['customer_total'],
                currency,
                strong: true,
              ),
              _moneyLine(
                'Productos del comercio',
                financials['merchant_products_amount'],
                currency,
              ),
              _moneyLine(
                'Pago al repartidor',
                financials['driver_payout'],
                currency,
              ),
              _moneyLine(
                'Propina del repartidor',
                financials['driver_tip'],
                currency,
              ),
              _moneyLine(
                'Servicio Express · cobrado por adelantado',
                financials['merchant_owes_express'],
                currency,
              ),
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'El Servicio Express se liquida en el corte semanal. '
                  'No incluye el pago en efectivo al repartidor.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: ExpressColors.textMuted,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        );

        final transferStepCard = paymentMethod == 'transfer'
            ? _transferStepCard(
                status: status,
                paymentStatus: paymentStatusKey,
                receiptPath: receiptPath,
                total: total,
                currency: currency,
                messages: messages,
              )
            : const SizedBox.shrink();

        final statusLines = _orderStatusLines(
          status: status,
          paymentStatus: paymentStatusKey,
          paymentMethod: paymentMethod,
          hasBank: messages.any((m) => m['message_type'] == 'bank_details'),
          hasReceipt: receiptPath.isNotEmpty,
        );
        final statusCard = _section(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Estado del pedido',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              for (final line in statusLines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        line.$1
                            ? Icons.check_circle_rounded
                            : Icons.radio_button_unchecked_rounded,
                        size: 18,
                        color: line.$1
                            ? const Color(0xFF16A34A)
                            : ExpressColors.textMuted,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: Text(line.$2)),
                    ],
                  ),
                ),
            ],
          ),
        );

        return framed(
          LayoutBuilder(
            builder: (context, c) {
              final footerNarrow = c.maxWidth < 560;
              return Column(
                children: [
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.all(18),
                      children: [
                        headerCard,
                        if (_courierDeps != null)
                          MerchantOrderCourier(
                            orderId: widget.orderId,
                            code: code,
                            detail: data,
                            status: status,
                            deps: _courierDeps,
                            onStatusChanged: () {
                              _refresh();
                              widget.onChanged?.call();
                            },
                          ),
                        if (status == 'cancelled' &&
                            order['cancelled_by'] == 'merchant') ...[
                          const SizedBox(height: 14),
                          _cancelledCard(order),
                        ],
                        if (status == 'preparing') ...[
                          const SizedBox(height: 14),
                          _preparingCard(auto, order['preparing_at']),
                        ],
                        if (paymentMethod == 'transfer') ...[
                          const SizedBox(height: 14),
                          transferStepCard,
                        ],
                        const SizedBox(height: 14),
                        productsCard,
                        const SizedBox(height: 14),
                        _customerCard(contact, orderChatTexts(messages).length),
                        const SizedBox(height: 14),
                        deliveryCard,
                        if (status == 'delivered') ..._proofSection(),
                        const SizedBox(height: 14),
                        moneyCard,
                        if (settlementCard != null) ...[
                          const SizedBox(height: 14),
                          settlementCard,
                        ],
                        const SizedBox(height: 14),
                        statusCard,
                      ],
                    ),
                  ),
                  if (actions.isNotEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
                      decoration: const BoxDecoration(
                        color: ExpressColors.surface,
                        border: Border(
                          top: BorderSide(color: ExpressColors.border),
                        ),
                      ),
                      child: footerNarrow
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (var i = 0; i < actions.length; i++) ...[
                                  if (i > 0) const SizedBox(height: 8),
                                  actions[i],
                                ],
                              ],
                            )
                          : Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: actions,
                            ),
                    ),
                ],
              );
            },
          ),
        );
      },
    );
  }
}
