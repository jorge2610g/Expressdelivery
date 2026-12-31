import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgresChangeEvent, PostgresChangeFilter, PostgresChangeFilterType, RealtimeChannel;

import 'design/express_skeleton.dart';
import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'design/express_tokens.dart';
import 'marketplace_merchant_catalogue.dart';
import 'marketplace_merchant_page.dart';
import 'marketplace_merchant_settlements.dart';
import 'merchant_noun.dart';
import 'money_format.dart';
import 'restaurant_account_links.dart';
import 'restaurant_alarm_player.dart';
import 'restaurant_courier_page.dart';
import 'restaurant_courier_profile.dart';
import 'restaurant_order_alarm.dart';
import 'restaurant_password.dart';
import 'restaurant_payments_page.dart';
import 'restaurant_portal_pages.dart';
import 'restaurant_printer.dart';
import 'restaurant_receipt.dart';
import 'restaurant_ui.dart';
import 'restaurant_web_tools.dart';
import 'shipping_addresses_page.dart';
import 'shipping_controller.dart';
import 'shipping_data.dart';
import 'shipping_home_page.dart';
import 'shipping_list_page.dart';
import 'shipping_new_page.dart';
import 'shipping_profile_page.dart';
import 'shipping_reports_page.dart';
import 'services/express_service.dart';
import 'map_provider.dart';

/// Hasta cuándo dura el acceso temporal de un administrador (milisegundos desde 1970).
const restaurantAdminAccessPrefsKey = 'restaurant_admin_access_until';

/// Panel de administración al que vuelve quien entró al portal con acceso temporal.
const restaurantAdminPanelUrl = 'https://admin.expressviajes.online/';

/// Secciones del menú lateral del portal de restaurantes.
enum RestaurantSection {
  home('Inicio', Icons.dashboard_outlined),
  orders('Pedidos', Icons.receipt_long_outlined),
  courier('Solicitar repartidor', Icons.delivery_dining_outlined),
  // Solo para empresas de envíos (`companies`).
  newShipment('Nuevo envío', Icons.add_circle_outline_rounded),
  shipments('Mis envíos', Icons.history_rounded),
  addresses('Direcciones de recogida', Icons.place_outlined),
  requests('Mis solicitudes', Icons.history_rounded),
  products('Productos', Icons.restaurant_menu_outlined),
  categories('Categorías', Icons.category_outlined),
  hours('Horarios', Icons.schedule_outlined),
  balance('Balance', Icons.account_balance_wallet_outlined),
  payments('Pagos', Icons.account_balance_outlined),
  reports('Reportes', Icons.bar_chart_rounded),
  reviews('Reseñas', Icons.star_outline_rounded),
  profile('Perfil', Icons.storefront_outlined),
  support('Soporte', Icons.support_agent_outlined);

  const RestaurantSection(this.label, this.icon);
  final String label;
  final IconData icon;
}

const _newStatuses = {
  'pending',
  'awaiting_payment',
  'awaiting_merchant',
  'awaiting_transfer',
  'payment_review',
};
const _activeStatuses = {
  ..._newStatuses,
  'confirmed',
  'preparing',
  'ready',
  'searching_driver',
  'driver_assigned',
  'picked_up',
  'delivering',
};

/// Secciones que solo existen en el módulo de envíos.
const _shippingOnly = {
  RestaurantSection.newShipment,
  RestaurantSection.shipments,
  RestaurantSection.addresses,
};

/// Menú de una empresa de envíos.
const _shippingSections = [
  RestaurantSection.home,
  RestaurantSection.newShipment,
  RestaurantSection.shipments,
  RestaurantSection.addresses,
  RestaurantSection.reports,
  RestaurantSection.profile,
  RestaurantSection.support,
];

/// Panel cargando, con la forma de Inicio: barra, saludo, asignación, accesos,
/// tarjetas y tablero. Se usa desde que se revisa el acceso hasta que llegan los
/// datos, para que no haya saltos ni pantalla vacía entre medio.
class RestaurantPanelSkeleton extends StatelessWidget {
  const RestaurantPanelSkeleton({super.key});

  static Widget _box({required double height, double padding = 16, required Widget child}) =>
      Container(
        height: height,
        padding: EdgeInsets.all(padding),
        decoration: BoxDecoration(
          color: ExpressColors.surface,
          border: Border.all(color: ExpressColors.border),
          borderRadius: BorderRadius.circular(16),
        ),
        child: child,
      );

  static Widget _lines(double a, double b) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _line(a, 14),
          const SizedBox(height: 9),
          _line(b, 11),
        ],
      );

  /// Nunca pasa del ancho disponible.
  static Widget _line(double width, double height) => ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: SkeletonBone(height: height, radius: 6),
      );

  static Widget _stat() => _box(
        height: 124,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(
                child: Align(
                    alignment: Alignment.centerLeft, child: _line(84, 12))),
            const SizedBox(width: 8),
            const SkeletonBone(width: 34, height: 34, radius: 10),
          ]),
          const SizedBox(height: 8),
          _line(72, 22),
          const SizedBox(height: 9),
          _line(100, 10),
        ]),
      );

  static Widget _row(List<Widget> children) => Row(children: [
        for (var i = 0; i < children.length; i++) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(child: children[i]),
        ],
      ]);

  static Widget _quick() => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < 5; i++)
          Expanded(
            child: Column(children: [
              const SkeletonBone(width: 46, height: 46, radius: 14),
              const SizedBox(height: 9),
              _line(50, 10),
            ]),
          ),
      ]);

  Widget _home(bool wide) => SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: wide
            ? const EdgeInsets.fromLTRB(24, 20, 24, 40)
            : const EdgeInsets.fromLTRB(16, 16, 16, 32),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SkeletonBone(height: wide ? 119 : 151, radius: 20),
                  const SizedBox(height: 14),
                  _box(
                    height: wide ? 66 : 82,
                    padding: wide ? 12 : 16,
                    child: Row(children: [
                      const SkeletonBone(width: 38, height: 38, radius: 10),
                      const SizedBox(width: 12),
                      Expanded(child: _lines(130, 200)),
                      const SizedBox(width: 12),
                      const SkeletonBone(width: 48, height: 30, radius: 15),
                    ]),
                  ),
                  const SizedBox(height: 14),
                  if (wide)
                    _box(height: 96, padding: 14, child: _quick())
                  else
                    SizedBox(height: 84, child: _quick()),
                  const SizedBox(height: 14),
                  if (wide)
                    _row([_stat(), _stat(), _stat(), _stat()])
                  else ...[
                    _row([_stat(), _stat()]),
                    const SizedBox(height: 12),
                    _row([_stat(), _stat()]),
                  ],
                  const SizedBox(height: 36),
                  Align(alignment: Alignment.centerLeft, child: _line(170, 18)),
                  const SizedBox(height: 28),
                  if (wide)
                    _row(const [
                      SkeletonBone(height: 130, radius: 16),
                      SkeletonBone(height: 130, radius: 16),
                      SkeletonBone(height: 130, radius: 16),
                      SkeletonBone(height: 130, radius: 16),
                    ])
                  else
                    const SkeletonBone(height: 130, radius: 16),
                ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      backgroundColor: ExpressColors.ground,
      body: ExpressSkeleton.shimmer(
        child: Row(children: [
          if (wide)
            const SizedBox(
                width: 248,
                child: ColoredBox(
                    color: _RestaurantPortalShellState._navy,
                    child: SizedBox.expand())),
          Expanded(
            child: Column(children: [
              // La barra pinta detrás de la hora del teléfono; su contenido, debajo.
              ColoredBox(
                color: ExpressColors.surface,
                child: SafeArea(
                  bottom: false,
                  child: SizedBox(
                    height: wide ? 64 : kToolbarHeight,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: wide ? 24 : 16),
                      child: Row(children: [
                        if (!wide) ...[
                          const SkeletonBone(width: 24, height: 24, radius: 8),
                          const SizedBox(width: 16),
                        ],
                        Expanded(
                            child: Align(
                                alignment: Alignment.centerLeft,
                                child: _line(76, 18))),
                        const SkeletonBone(width: 24, height: 24, radius: 8),
                        const SizedBox(width: 20),
                        const SkeletonBone(width: 24, height: 24, radius: 8),
                        const SizedBox(width: 16),
                        const SkeletonBone(width: 64, height: 32, radius: 16),
                      ]),
                    ),
                  ),
                ),
              ),
              Expanded(child: _home(wide)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Estructura del portal: menú lateral, barra superior con el estado Abierto/Cerrado
/// y las secciones. Reutiliza las pantallas de pedidos, catálogo y liquidaciones.
class RestaurantPortalShell extends StatelessWidget {
  const RestaurantPortalShell({
    super.key,
    required this.service,
    required this.access,
    required this.onLogout,
    this.onAccountDeleted,
    this.debugState,
    this.debugOrders,
    this.debugSection,
    this.debugProfile,
    this.debugAlarm = false,
    this.shipping,
  });

  /// Lo que el módulo de envíos pide fuera de la pantalla; en las pruebas se reemplaza.
  final ShippingDeps? shipping;

  /// Solo para capturas de diseño: datos fijos, sin llamadas al servidor.
  final Map<String, dynamic>? debugState;
  final List<Map<String, dynamic>>? debugOrders;
  final RestaurantSection? debugSection;
  final Map<String, dynamic>? debugProfile;

  /// Solo para capturas y pruebas: muestra la alarma con los datos fijos.
  final bool debugAlarm;

  final ExpressService service;
  final List<Map<String, dynamic>> access;
  final Future<void> Function() onLogout;

  /// Salida tras eliminar la cuenta; sin ella se usa [onLogout].
  final Future<void> Function()? onAccountDeleted;

  // El tema va aquí para que lo hereden también las ventanas y la app Android,
  // que abre el portal desde su propio `MaterialApp`.
  @override
  Widget build(BuildContext context) => RUi.themed(_PortalShellBody(this));
}

class _PortalShellBody extends StatefulWidget {
  const _PortalShellBody(this.shell);
  final RestaurantPortalShell shell;

  @override
  State<_PortalShellBody> createState() => _RestaurantPortalShellState();
}

class _RestaurantPortalShellState extends State<_PortalShellBody> {
  RestaurantPortalShell get _shell => widget.shell;

  RestaurantSection _section = RestaurantSection.home;
  late String _merchantId;
  Map<String, dynamic> _state = {};
  List<Map<String, dynamic>> _orders = const [];
  bool _loading = true;
  bool _saving = false;
  String? _error;
  Timer? _timer;
  Map<String, dynamic> _profileData = {};
  bool _soundOn = true;
  String _sound = restaurantAlarmSounds.first.$1;
  final _printer = RestaurantPrinter.instance;
  // Comprobantes y mensajes del cliente ya avisados. Nulo hasta la primera carga.
  Set<String>? _signals;
  // Alarma: pedidos ya aceptados aquí (hasta que el servidor lo confirme), los que ya se
  // conocen y hasta cuándo está silenciada.
  final Set<String> _accepted = {};
  Set<String> _alarmKnown = {};
  DateTime? _pauseUntil;
  Timer? _pauseTimer;
  OverlayEntry? _alarm;
  bool _ringing = false;
  bool _accepting = false;
  final Map<String, List<Map<String, dynamic>>> _alarmItems = {};
  RealtimeChannel? _liveChannel;
  int _loadGen = 0;
  // Pedidos cuya boleta ya se atendió en este equipo (impresa, preguntada o apagada).
  Set<String>? _ticketSeen;
  final List<Map<String, dynamic>> _toAsk = [];
  bool _asking = false;
  DateTime? _adminUntil;
  Timer? _adminTimer;
  bool _adminEnding = false;
  Timer? _courierTimer;
  final Map<String, String> _courierStatus = {};
  bool _courierFirstLoad = true;
  // Interruptor «Pagos del comercio»: sin respuesta afirmativa del servidor, la sección no existe.
  bool _paymentsFeature = false;

  // Empresa de envíos: su propio módulo (lista, direcciones, seguimiento).
  ShippingController? _shippingController;
  final _shippingList = GlobalKey<State<ShippingListPage>>();

  bool get _company => isCompanyCategory(_categoryKey);

  ShippingController get _envios => _shippingController ??= ShippingController(
        repo: ShippingRepo(_shell.shipping ?? ShippingDeps(), _merchantId),
        profile: {..._profileData, 'name': _name},
        role: _state['role']?.toString() ?? 'staff',
      )..addListener(_onShipping);

  /// El teléfono cambia la barra de arriba cuando hay un envío abierto.
  void _onShipping() {
    if (mounted) setState(() {});
  }

  void _disposeShipping() {
    _shippingController?.dispose();
    _shippingController = null;
  }

  @override
  void initState() {
    super.initState();
    _merchantId = _shell.access.first['merchant_id'].toString();
    _checkAdminAccess();
    if (_shell.debugState != null) {
      _state = _shell.debugState!;
      _profileData = _shell.debugProfile ?? {};
      _orders = _shell.debugOrders ?? const [];
      _loading = false;
      _section = _shell.debugSection ?? RestaurantSection.home;
      if (_shell.debugAlarm) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _syncAlarm());
      }
      return;
    }
    _loadPrefs();
    _printer.load();
    _printer.addListener(_onPrinter);
    // Sin esto el portal se queda sin rutas de Mapbox (cuota por defecto = apagada).
    unawaited(ExpressMapProvider.initializeQuotaGuard().catchError((_) {}));
    _loadPaymentsFeature();
    _load();
    _subscribeLive();
    restaurantAlarmBlocked.addListener(_onPrinter);
    _timer = Timer.periodic(const Duration(seconds: 20), (_) => _load(quiet: true));
    _courierTimer = Timer.periodic(const Duration(seconds: 15), (_) => _watchCourier());
  }

  void _onPrinter() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _printer.removeListener(_onPrinter);
    restaurantAlarmBlocked.removeListener(_onPrinter);
    _closeAlarm();
    _pauseTimer?.cancel();
    _unsubscribeLive();
    _timer?.cancel();
    _courierTimer?.cancel();
    _adminTimer?.cancel();
    _disposeShipping();
    super.dispose();
  }

  Map<String, dynamic> get _row => _shell.access.firstWhere(
        (r) => r['merchant_id'].toString() == _merchantId,
        orElse: () => _shell.access.first,
      );
  String get _name => _row['merchant_name']?.toString().trim().isNotEmpty == true
      ? _row['merchant_name'].toString()
      : merchantNounCap(_categoryKey);
  String? get _categoryKey =>
      (_profileData['category_key'] ?? _row['category_key'])?.toString();
  Map<String, dynamic> get _merchant => _state['merchant'] is Map
      ? Map<String, dynamic>.from(_state['merchant'] as Map)
      : <String, dynamic>{};
  Map<String, dynamic> get _stats => _state['stats'] is Map
      ? Map<String, dynamic>.from(_state['stats'] as Map)
      : <String, dynamic>{};
  bool get _open => _merchant['open_override'] != false;
  bool get _canEdit {
    final role = _state['role']?.toString() ?? 'staff';
    return role == 'owner' || role == 'manager';
  }

  String get _currency => _state['currency']?.toString() ?? 'BOB';

  /// Qué ofrece el restaurante, definido por el administrador:
  /// «menu» (pedidos con menú), «courier» (solo solicitar repartidor) o «both».
  String get _mode => _profileData['courier_mode']?.toString() ?? 'menu';
  bool get _menuOn => !_company && _mode != 'courier';

  List<RestaurantSection> get _sections => _company ? _shippingSections : [
        for (final s in RestaurantSection.values)
          if (!_shippingOnly.contains(s) && switch (_mode) {
            'courier' => const {
                RestaurantSection.courier,
                RestaurantSection.requests,
                RestaurantSection.profile,
                RestaurantSection.support,
              }.contains(s),
            'both' => true,
            _ => s != RestaurantSection.courier && s != RestaurantSection.requests,
          } && (s != RestaurantSection.payments || (_paymentsFeature && _mode != 'courier')))
            s,
      ];

  RestaurantSection get _current =>
      _sections.contains(_section) ? _section : _sections.first;
  int get _activeCount =>
      _orders.where((o) => _activeStatuses.contains(_status(o))).length;
  int get _newCount =>
      _orders.where((o) => _newStatuses.contains(_status(o))).length;

  String _status(Map<String, dynamic> o) =>
      (o['status']?.toString() ?? 'pending').toLowerCase();

  /// Acceso temporal de administrador (desde el panel de administración): 30 minutos.
  Future<void> _checkAdminAccess() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ms = prefs.getInt(restaurantAdminAccessPrefsKey);
      if (ms == null) return;
      final until = DateTime.fromMillisecondsSinceEpoch(ms);
      if (!mounted) return;
      // Venció con la página cerrada o dormida: también se cierra la sesión.
      if (!until.isAfter(DateTime.now())) return await _endAdminAccess();
      setState(() => _adminUntil = until);
      _adminTimer = Timer.periodic(const Duration(seconds: 20), (_) async {
        final u = _adminUntil;
        if (u == null) return;
        if (u.isBefore(DateTime.now())) {
          await _endAdminAccess();
        } else if (mounted) {
          setState(() {});
        }
      });
    } catch (_) {}
  }

  Future<void> _endAdminAccess() async {
    if (_adminEnding) return;
    _adminTimer?.cancel();
    if (mounted) {
      // Nada abierto encima (un producto, un pedido) puede quedar en pantalla.
      Navigator.of(context).popUntil((route) => route.isFirst);
      setState(() => _adminEnding = true);
    }
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
      // Vencido desde ya: si el cierre falla, al recargar se vuelve a intentar.
      await prefs.setInt(restaurantAdminAccessPrefsKey, 0);
    } catch (_) {}
    try {
      await _shell.onLogout().timeout(const Duration(seconds: 8));
      await prefs?.remove(restaurantAdminAccessPrefsKey);
    } catch (_) {}
    // Quien entró con acceso temporal vuelve a su panel de administración, no a la pantalla de acceso.
    restaurantReturnToAdmin(restaurantAdminPanelUrl);
  }

  Widget _adminEnded() => Scaffold(
        backgroundColor: ExpressColors.ground,
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Icon(Icons.lock_clock_outlined, size: 44),
            const SizedBox(height: 12),
            const Text('El acceso temporal terminó',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            const SizedBox(height: 16),
            FilledButton(
                onPressed: () =>
                    restaurantReturnToAdmin(restaurantAdminPanelUrl),
                child: const Text('Volver al panel')),
          ]),
        ),
      );

  Widget _adminBanner() {
    final until = _adminUntil;
    if (until == null) return const SizedBox.shrink();
    final left = until.difference(DateTime.now()).inMinutes.clamp(0, 30);
    return Material(
      color: ExpressColors.amberInk,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(children: [
          const Icon(Icons.admin_panel_settings_outlined,
              size: 18, color: ExpressColors.amber),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
                'Acceso temporal · ${ExpressRuntimeChannel.previewMode ? 'Prueba' : 'Producción'}'
                ' · se cierra en $left min',
                style: const TextStyle(
                    fontSize: 13, fontWeight: FontWeight.w700)),
          ),
          TextButton(
              onPressed: _endAdminAccess, child: const Text('Salir ahora')),
        ]),
      ),
    );
  }

  Future<void> _loadPrefs() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _soundOn = prefs.getBool('restaurant_sound') ?? true;
        final sound = prefs.getString('restaurant_sound_kind');
        if (restaurantAlarmSounds.any((s) => s.$1 == sound)) _sound = sound!;
      });
    } catch (_) {}
    _syncAlarm();
  }

  String get _ticketKey => 'restaurant_ticket_seen_$_merchantId';

  /// Boletas pendientes de este equipo. La primera vez se dan por atendidos los pedidos
  /// que ya estaban; después, lo que llegó con el portal cerrado (hasta 3 horas) también sale.
  Future<void> _handleTickets(List<Map<String, dynamic>> orders) async {
    final merchantId = _merchantId;
    // La boleta sale recién cuando el local acepta el pedido.
    final ready = [
      for (final o in orders)
        if (receiptReady(o) && !restaurantOrderNeedsAccept(o)) o,
    ];
    SharedPreferences? prefs;
    try {
      prefs = await SharedPreferences.getInstance();
    } catch (_) {}
    if (!mounted || merchantId != _merchantId) return;
    final firstTime = _ticketSeen == null && prefs?.getStringList(_ticketKey) == null;
    final seen = _ticketSeen ??= {...?prefs?.getStringList(_ticketKey)};
    final since = DateTime.now().subtract(const Duration(hours: 3));
    final fresh = [
      for (final o in ready.reversed)
        if (seen.add(o['id'].toString()) &&
            !firstTime &&
            (_createdAt(o)?.isAfter(since) ?? false))
          o,
    ];
    if (firstTime || fresh.isNotEmpty) {
      final all = seen.toList();
      unawaited(prefs?.setStringList(_ticketKey, all.sublist(all.length > 200 ? all.length - 200 : 0)));
    }
    if (fresh.isEmpty) return;
    switch (_printer.mode) {
      case PrintMode.off:
        break;
      case PrintMode.auto:
        await _printTickets(fresh);
      case PrintMode.ask:
        _toAsk.addAll(fresh);
        await _askTickets();
    }
  }

  Future<void> _askTickets() async {
    if (_asking) return;
    _asking = true;
    try {
      while (_toAsk.isNotEmpty && mounted) {
        final batch = List.of(_toAsk);
        _toAsk.clear();
        final yes = await askPrintReceipts(context, [
          for (final o in batch) restaurantOrderCode(o['id'].toString()),
        ]);
        if (yes && mounted) await _printTickets(batch);
      }
    } finally {
      _asking = false;
    }
  }

  Future<void> _printTickets(List<Map<String, dynamic>> orders) => printReceiptsWithNotice(
        context,
        () => Future.wait([
          for (final o in orders)
            _shell.service.marketplaceOrderDetail(o['id'].toString()).then((detail) => buildReceipt(
                  detail,
                  orderId: o['id'].toString(),
                  customerName: o['customer_name']?.toString() ?? '',
                  merchantName: _name,
                )),
        ]),
        merchantName: _name,
      );

  Future<void> _setPref(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {}
  }

  Future<void> _setSound(bool on, String sound) async {
    setState(() {
      _soundOn = on;
      _sound = sound;
    });
    await _setPref('restaurant_sound', on);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('restaurant_sound_kind', sound);
    } catch (_) {}
  }

  /// Aviso en vivo: el pedido suena al entrar, sin esperar la recarga de cada 20 segundos.
  void _subscribeLive() {
    _unsubscribeLive();
    if (isCompanyCategory(_shell.access
        .firstWhere((r) => r['merchant_id'].toString() == _merchantId,
            orElse: () => _shell.access.first)['category_key']
        ?.toString())) {
      return;
    }
    _liveChannel = supabase
        .channel('market-shell-$_merchantId')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'marketplace_order_live',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'merchant_id',
            value: _merchantId,
          ),
          callback: (_) {
            if (mounted) _load(quiet: true);
          },
        )
        .subscribe();
  }

  void _unsubscribeLive() {
    final channel = _liveChannel;
    _liveChannel = null;
    if (channel != null) unawaited(supabase.removeChannel(channel));
  }

  // ---- Alarma de pedidos sin aceptar ----

  List<Map<String, dynamic>> get _unaccepted => [
        for (final o in _orders.reversed)
          if (restaurantOrderNeedsAccept(o) && !_accepted.contains(o['id']?.toString())) o,
      ];

  bool get _paused => _pauseUntil?.isAfter(DateTime.now()) ?? false;

  /// Deja la alarma como corresponde a los pedidos de ahora: abierta y sonando mientras
  /// haya uno sin aceptar, callada si se silenció o si ya no queda ninguno.
  void _syncAlarm() {
    if (!mounted) return;
    final waiting = _unaccepted;
    final ids = {for (final o in waiting) o['id'].toString()};
    // Un pedido que recién llega suena aunque la alarma esté silenciada.
    if (ids.difference(_alarmKnown).isNotEmpty) _pauseUntil = null;
    _alarmKnown = ids;
    if (waiting.isEmpty || _paused) return _closeAlarm();
    if (_soundOn != _ringing) {
      _ringing = _soundOn;
      _ringing ? restaurantAlarmPlay(_sound, loop: true) : restaurantAlarmStop();
    }
    _loadAlarmItems(waiting.first['id'].toString());
    final entry = _alarm;
    if (entry != null) return entry.markNeedsBuild();
    _alarm = OverlayEntry(builder: (_) => RUi.themed(_alarmView()));
    // Encima de todo: también de un pedido abierto o de una ventana.
    Overlay.of(context, rootOverlay: true).insert(_alarm!);
  }

  void _closeAlarm() {
    _alarm?.remove();
    _alarm = null;
    if (_ringing) restaurantAlarmStop();
    _ringing = false;
  }

  Future<void> _loadAlarmItems(String id) async {
    if (_shell.debugState != null || _alarmItems.containsKey(id)) return;
    _alarmItems[id] = const [];
    try {
      final d = await _shell.service.marketplaceOrderDetail(id);
      _alarmItems[id] = restaurantOrdersFrom(d['items']);
      _alarm?.markNeedsBuild();
    } catch (_) {
      _alarmItems.remove(id);
    }
  }

  Widget _alarmView() {
    final waiting = _unaccepted;
    if (waiting.isEmpty) return const SizedBox.shrink();
    final o = waiting.first;
    final id = o['id'].toString();
    return RestaurantAlarmView(
      order: o,
      code: restaurantOrderCode(id),
      waiting: waiting.length,
      currency: o['currency_code']?.toString() ?? _currency,
      items: _alarmItems[id] ?? restaurantOrdersFrom(o['items']),
      busy: _accepting,
      onAccept: () => o['status'] == 'awaiting_merchant' ? _viewAlarmOrder(o) : _acceptOrder(o),
      onView: () => _viewAlarmOrder(o),
      onReject: () => _rejectOrder(o),
    );
  }

  void _pauseAlarm() {
    _pauseUntil = DateTime.now().add(const Duration(minutes: 1));
    _pauseTimer?.cancel();
    _pauseTimer = Timer(const Duration(seconds: 61), _syncAlarm);
    setState(_closeAlarm);
  }

  void _resumeAlarm() {
    setState(() => _pauseUntil = null);
    _syncAlarm();
  }

  Future<void> _acceptOrder(Map<String, dynamic> o) async {
    if (_accepting) return;
    final id = o['id'].toString();
    _accepting = true;
    _alarm?.markNeedsBuild();
    try {
      await _shell.service.marketplaceMerchantAcceptOrder(id);
      _accepted.add(id);
    } catch (e) {
      if (mounted) {
        // El aviso queda detrás de la alarma: se silencia un momento para que se lea.
        _pauseAlarm();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('No se pudo aceptar: '
                '${ExpressRuntimeChannel.userSafeError(e, fallback: 'intenta de nuevo')}')));
      }
    } finally {
      _accepting = false;
    }
    _syncAlarm();
    await _load(quiet: true);
  }

  Future<void> _viewAlarmOrder(Map<String, dynamic> o) async {
    _pauseAlarm();
    final id = o['id'].toString();
    await Navigator.push(
        context,
        MaterialPageRoute(
            builder: (_) => RUi.themed(MarketplaceMerchantOrderPage(
                service: _shell.service, orderId: id, summary: o, merchantName: _name))));
    if (mounted) _load(quiet: true);
  }

  Future<void> _rejectOrder(Map<String, dynamic> o) async {
    _pauseAlarm();
    final id = o['id'].toString();
    var order = o;
    try {
      final d = await _shell.service.marketplaceOrderDetail(id);
      if (d['order'] is Map) order = Map<String, dynamic>.from(d['order'] as Map);
    } catch (_) {}
    if (!mounted) return;
    final done = await cancelRestaurantOrder(context,
        service: _shell.service,
        order: order,
        code: restaurantOrderCode(id),
        customer: o['customer_name']?.toString().trim() ?? '');
    if (done) _accepted.add(id);
    if (mounted) _load(quiet: true);
  }

  /// Avisos bajo la barra: sonido bloqueado por el navegador y alarma silenciada.
  Widget _alarmBanners() {
    Widget banner(IconData icon, String text, String action, Color bg, Color fg, VoidCallback onTap) =>
        Material(
          color: bg,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(children: [
                Icon(icon, size: 22, color: fg),
                const SizedBox(width: 10),
                Expanded(
                  child: Text.rich(TextSpan(text: '$text ', children: [
                    TextSpan(
                        text: action,
                        style: const TextStyle(
                            fontWeight: FontWeight.w900, decoration: TextDecoration.underline)),
                  ]), style: TextStyle(color: fg, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          ),
        );
    final n = _paused ? _unaccepted.length : 0;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      if (_soundOn && restaurantAlarmBlocked.value)
        banner(Icons.volume_off_outlined, 'El navegador tiene el sonido bloqueado.',
            'Toca aquí para activarlo', const Color(0xFFFEE2E2), const Color(0xFF991B1B), () {}),
      if (n > 0)
        banner(
            Icons.notifications_active_rounded,
            '${n == 1 ? 'Hay 1 pedido sin aceptar' : 'Hay $n pedidos sin aceptar'}. Vuelve a sonar en 1 minuto.',
            'Aceptar ahora',
            const Color(0xFFFFF1C2),
            const Color(0xFF7A4B00),
            _resumeAlarm),
    ]);
  }

  // ---- Asignación automática o manual ----

  bool get _autoAssign => _merchant['auto_assign'] == true;

  Future<void> _setAutoAssign(bool on) async {
    if (_saving) return;
    setState(() => _saving = true);
    String text;
    try {
      await _shell.service.marketplaceMerchantSetAutoAssign(_merchantId, on);
      await _load(quiet: true);
      text = on
          ? 'Asignación automática encendida.'
          : 'Asignación manual: tú aceptas y tú buscas repartidor.';
    } catch (e) {
      text = 'No se pudo cambiar: '
          '${ExpressRuntimeChannel.userSafeError(e, fallback: 'intenta de nuevo')}';
    }
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Único lugar donde se cambia: Inicio, encima de los accesos directos.
  Widget _assignCard() => RCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
                color: (_autoAssign ? RUi.green : ExpressColors.textMuted).withValues(alpha: .12),
                borderRadius: BorderRadius.circular(10)),
            child: Icon(Icons.bolt_rounded,
                color: _autoAssign ? RUi.green : ExpressColors.textMuted, size: 19),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_autoAssign ? 'Asignación automática' : 'Asignación manual',
                  style: const TextStyle(
                      fontSize: 15.5, fontWeight: FontWeight.w900, color: ExpressColors.text)),
              Text(
                  _autoAssign
                      ? 'Lo pagado pasa solo a Preparando y a los 15 min se busca repartidor.'
                      : 'Tú aceptas cada pedido y tú buscas al repartidor.',
                  style: const TextStyle(fontSize: 13, color: ExpressColors.textMuted)),
            ]),
          ),
          const SizedBox(width: 12),
          RSwitch(
              value: _autoAssign,
              activeColor: RUi.green,
              onChanged: _saving ? null : _setAutoAssign),
        ]),
      );

  /// Avisa (mensaje y sonido) cuando cambia el estado de una solicitud de repartidor: el
  /// restaurante se entera aquí, no en una app de pasajero.
  Future<void> _watchCourier() async {
    if (!mounted || _company || _mode == 'menu') return;
    try {
      final rows = await fetchCourierRequests(_merchantId);
      if (!mounted) return;
      final changes = <String>[];
      for (final r in rows) {
        final id = r['id']?.toString();
        if (id == null) continue;
        final label = courierRequestStatusLabel(r, categoryKey: _categoryKey);
        final before = _courierStatus[id];
        _courierStatus[id] = label;
        if (!_courierFirstLoad && before != null && before != label) {
          final who = r['customer_name']?.toString().trim() ?? '';
          changes.add(who.isEmpty ? label : '$who: $label');
        }
      }
      _courierFirstLoad = false;
      if (changes.isEmpty) return;
      if (_soundOn) restaurantBeep();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(changes.join('\n')),
          duration: const Duration(seconds: 8),
          // Un SnackBar con botón se queda fijo si no se indica lo contrario.
          persist: false,
          action: SnackBarAction(
              label: 'Ver', onPressed: () => _go(RestaurantSection.requests)),
        ));
    } catch (_) {}
  }

  /// Un toque cuando el cliente manda su comprobante o escribe. Los pedidos nuevos tienen
  /// la alarma y la boleta va en [_handleTickets].
  void _alertSignals(List<Map<String, dynamic>> orders) {
    final now = <String>{
      for (final o in orders) ...[
        if (o['payment_status'] == 'under_review') '${o['id']}:comprobante',
        if (o['chat_waiting'] == true) '${o['id']}:chat${o['chat_count']}',
      ],
    };
    final before = _signals;
    _signals = now;
    if (before != null && _soundOn && now.difference(before).isNotEmpty) restaurantBeep();
  }

  Future<void> _load({bool quiet = false}) async {
    if (!quiet) setState(() => _loading = true);
    try {
      final id = _merchantId;
      final gen = ++_loadGen;
      final rawFuture = supabase.rpc('marketplace_merchant_manage_state', params: {
        'p_merchant_id': id,
        'p_channel': ExpressRuntimeChannel.name,
      });
      final ordersFuture = _shell.service.marketplaceMerchantOrders(id);
      // El perfil define el menú (courier_mode) y la foto: se pide a la vez y el
      // panel no se dibuja hasta tenerlo, para no mostrar el menú equivocado.
      final profileFuture = _profileData.isEmpty
          ? supabase.rpc('marketplace_merchant_profile', params: {
              'p_merchant_id': id,
              'p_channel': ExpressRuntimeChannel.name,
            })
          : Future<dynamic>.value(null);
      final results = await Future.wait<dynamic>([rawFuture, ordersFuture, profileFuture]);
      final raw = results[0];
      final orders = restaurantOrdersFrom(results[1]);
      final p = results[2];
      if (id == _merchantId) {
        _profileData = restaurantProfileFrom(p, current: _profileData);
      }
      // Una respuesta vieja no pisa a una más reciente.
      if (!mounted || id != _merchantId || gen != _loadGen) return;
      setState(() {
        _state = raw is Map ? Map<String, dynamic>.from(raw) : {};
        // Una empresa de envíos no tiene pedidos: ni alarma ni boletas.
        _orders = _company ? const [] : orders;
        _alertSignals(orders);
        _error = null;
        _loading = false;
      });
      if (_company) return;
      _syncAlarm();
      unawaited(_handleTickets(orders));
    } catch (e) {
      if (!mounted) return;
      setState(() {
        if (!quiet) {
          _error = ExpressRuntimeChannel.userSafeError(e,
              fallback: 'No se pudo cargar ${merchantNounThe(_categoryKey)}.');
        }
        _loading = false;
      });
    }
  }

  Future<void> _setOpen(bool open) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await supabase.rpc('marketplace_merchant_set_open', params: {
        'p_merchant_id': _merchantId,
        'p_open': open,
        'p_channel': ExpressRuntimeChannel.name,
      });
      await _load(quiet: true);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text('No se pudo cambiar el estado: ${ExpressRuntimeChannel.userSafeError(e, fallback: 'intenta de nuevo')}')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  void _go(RestaurantSection s) {
    // Al entrar por el menú no queda abierto el envío anterior.
    _shippingController?.openId = null;
    setState(() => _section = s);
    if (Scaffold.maybeOf(context)?.isDrawerOpen == true) Navigator.pop(context);
  }

  Future<void> _loadPaymentsFeature() async {
    final id = _merchantId;
    final d = await _shell.service.marketplaceMerchantPaymentsGet(id);
    if (!mounted || id != _merchantId) return;
    setState(() => _paymentsFeature = d['feature_enabled'] == true);
  }

  void _selectMerchant(String id) {
    setState(() {
      _merchantId = id;
      _paymentsFeature = false;
      _disposeShipping();
      _state = {};
      _profileData = {};
      _signals = null;
      _accepted.clear();
      _alarmKnown = {};
      _pauseUntil = null;
      _closeAlarm();
      _ticketSeen = null;
      _toAsk.clear();
      _orders = const [];
      _loading = true;
    });
    _loadPaymentsFeature();
    _load();
    _subscribeLive();
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    if (_adminEnding) return _adminEnded();
    if (_shell.debugState == null &&
        !restaurantShellReady(state: _state, profile: _profileData)) {
      // Aún no se sabe qué ofrece el local: nada de menú genérico que luego cambia.
      if (_error == null) return const RestaurantPanelSkeleton();
      return Scaffold(
        backgroundColor: ExpressColors.ground,
        body: Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_error!, textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                      onPressed: _load,
                      icon: const Icon(Icons.refresh),
                      label: const Text('Reintentar')),
                ]),
              ),
      );
    }
    final body = _content();
    if (wide) {
      return Scaffold(
        backgroundColor: ExpressColors.ground,
        body: Row(children: [
          SizedBox(width: 248, child: _sidebar()),
          const VerticalDivider(width: 1, color: ExpressColors.border),
          Expanded(
            child: Column(children: [
              _adminBanner(),
              if (!_company) _alarmBanners(),
              _topBar(wide: true),
              Expanded(child: body),
            ]),
          ),
        ]),
      );
    }
    final shipment = _company && _current == RestaurantSection.shipments
        ? _shippingController?.row(_shippingController?.openId)
        : null;
    final openShipment =
        _company && _current == RestaurantSection.shipments && _shippingController?.openId != null;
    final scaffold = Scaffold(
      backgroundColor: ExpressColors.ground,
      appBar: AppBar(
        leading: openShipment
            ? IconButton(
                tooltip: 'Volver',
                onPressed: () => _envios.close(),
                icon: const Icon(Icons.arrow_back))
            : null,
        title: Text(openShipment
            ? 'Envío${shipment == null ? '' : ' #${shipment['code']}'}'
            : _current.label),
        titleSpacing: 0,
        titleTextStyle: TextStyle(
            fontFamily: ExpressType.family,
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: ExpressColors.text),
        shape: const Border(bottom: BorderSide(color: ExpressColors.border)),
        actions: [
          if (_menuOn) ...[_soundButton(), _printButton(), _openChip()],
          if (openShipment)
            IconButton(
                tooltip: 'Actualizar',
                onPressed: _refreshAll,
                icon: const Icon(Icons.refresh_rounded)),
          const SizedBox(width: 8),
        ],
      ),
      drawer: Drawer(
          child: ColoredBox(
              color: _navy, child: SafeArea(child: _sidebar(phone: true)))),
      body: Column(children: [
        _adminBanner(),
        if (!_company) _alarmBanners(),
        Expanded(child: body),
      ]),
    );
    if (!_company) return scaffold;
    // «Atrás» del teléfono vuelve a la lista, no sale del portal.
    return PopScope(
      canPop: !openShipment,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _envios.close();
      },
      child: scaffold,
    );
  }

  Future<void> _refreshAll() async {
    await _load(quiet: true);
    final envios = _shippingController;
    if (envios == null) return;
    await Future.wait([envios.refresh(), envios.loadAddresses()]);
    final list = _shippingList.currentState;
    if (list != null) await (list as dynamic).reload();
  }

  Widget _soundButton() => IconButton(
      tooltip: _soundOn
          ? 'Sonido en pedidos nuevos: activo'
          : 'Sonido en pedidos nuevos: silenciado',
      onPressed: () async {
        await showRestaurantSoundDialog(context,
            on: _soundOn, sound: _sound, onChanged: _setSound);
        // Cerrar la ventana calla la muestra: si hay un pedido esperando, vuelve a sonar.
        _ringing = false;
        _syncAlarm();
      },
      icon: Icon(_soundOn ? Icons.volume_up_outlined : Icons.volume_off_outlined));

  Widget _printButton() => IconButton(
      tooltip: 'Impresión de boletas: ${_printer.mode.label}',
      onPressed: () => showPrinterSettings(context, merchantName: _name),
      icon: Icon(_printer.mode == PrintMode.off
          ? Icons.print_disabled_outlined
          : Icons.print_outlined));

  /// Fila del menú en el teléfono: el interruptor que en escritorio va en la barra superior.
  Widget _openSwitchRow() {
    final enabled = _canEdit && !_saving;
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
      child: Row(children: [
        Expanded(
          child: Text(_open ? 'Recibiendo pedidos' : 'Local cerrado',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
        ),
        RSwitch(value: _open, onChanged: enabled ? _setOpen : null),
      ]),
    );
  }

  Widget _openChip() => Padding(
        padding: const EdgeInsets.symmetric(vertical: 13),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: _open ? ExpressColors.mintInk : ExpressColors.coralInk,
            borderRadius: BorderRadius.circular(ExpressRadii.pill),
          ),
          child: Center(
            child: Text(_open ? 'Abierto' : 'Cerrado',
                style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: _open ? ExpressColors.mint : ExpressColors.coral)),
          ),
        ),
      );

  static const _navy = Color(0xFF0B1A3A);
  static const _navyLine = Color(0xFF1C2C52);
  static const _navyMuted = Color(0xFF93A3C4);

  /// Grupos del menú lateral.
  static const _groups = <(String, Set<RestaurantSection>)>[
    ('OPERACIÓN', {
      RestaurantSection.home,
      RestaurantSection.orders,
      RestaurantSection.courier,
      RestaurantSection.newShipment,
      RestaurantSection.shipments,
      RestaurantSection.requests,
    }),
    ('MENÚ', {
      RestaurantSection.products,
      RestaurantSection.categories,
      RestaurantSection.hours,
    }),
    ('NEGOCIO', {
      RestaurantSection.addresses,
      RestaurantSection.balance,
      RestaurantSection.payments,
      RestaurantSection.reports,
      RestaurantSection.reviews,
    }),
    ('CUENTA', {RestaurantSection.profile, RestaurantSection.support}),
  ];

  String? get _logoUrl {
    final v = (_profileData['image_url'] ?? _merchant['image_url'])?.toString();
    return v != null && v.startsWith('http') ? v : null;
  }

  Widget _logo(double size) {
    final url = _logoUrl;
    final initial = _name.trim().isEmpty ? 'R' : _name.trim()[0].toUpperCase();
    final fallback = Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF2F6BFF), ExpressColors.blue],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(initial,
          style: TextStyle(
              color: Colors.white,
              fontSize: size * .42,
              fontWeight: FontWeight.w900)),
    );
    if (url == null) return fallback;
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Image.network(url,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback),
    );
  }

  Widget _sidebar({bool phone = false}) => Container(
        color: _navy,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 20, 18, 18),
            child: Row(children: [
              _logo(44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_name,
                          maxLines: _company ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              height: 1.2,
                              color: Colors.white)),
                      if (!_company) const SizedBox(height: 5),
                      if (!_company)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 3),
                        decoration: BoxDecoration(
                          color: (_open
                                  ? const Color(0xFF22C55E)
                                  : const Color(0xFFEF4444))
                              .withValues(alpha: .16),
                          borderRadius:
                              BorderRadius.circular(ExpressRadii.pill),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.circle,
                              size: 7,
                              color: _open
                                  ? const Color(0xFF4ADE80)
                                  : const Color(0xFFF87171)),
                          const SizedBox(width: 5),
                          Text(_open ? 'Abierto' : 'Cerrado',
                              style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: _open
                                      ? const Color(0xFF86EFAC)
                                      : const Color(0xFFFCA5A5))),
                        ]),
                      ),
                    ]),
              ),
            ]),
          ),
          if (_shell.access.length > 1)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
              child: Theme(
                data: ThemeData.dark(),
                child: DropdownButtonFormField<String>(
                  initialValue: _merchantId,
                  isExpanded: true,
                  dropdownColor: _navy,
                  decoration: const InputDecoration(labelText: 'Comercio'),
                  items: [
                    for (final r in _shell.access)
                      DropdownMenuItem(
                          value: r['merchant_id'].toString(),
                          child: Text(
                              r['merchant_name']?.toString() ?? merchantNounCap(r['category_key']?.toString()),
                              overflow: TextOverflow.ellipsis)),
                  ],
                  onChanged: (v) {
                    if (v != null) _selectMerchant(v);
                  },
                ),
              ),
            ),
          if (phone && _menuOn) _openSwitchRow(),
          const Divider(height: 1, color: _navyLine),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
              children: [
                for (final (title, members) in _groups)
                  if (_sections.any(members.contains)) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 16, 12, 6),
                      child: Text(title,
                          style: const TextStyle(
                              fontSize: 11,
                              letterSpacing: .9,
                              fontWeight: FontWeight.w700,
                              color: _navyMuted)),
                    ),
                    for (final s in _sections)
                      if (members.contains(s))
                        _navItem(s,
                            badge: s == RestaurantSection.orders
                                ? _newCount
                                : 0),
                  ],
              ],
            ),
          ),
          const Divider(height: 1, color: _navyLine),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
            child: Column(children: [
              _sideAction(Icons.key_rounded, 'Cambiar contraseña', _navyMuted,
                  () => showMerchantPasswordDialog(context)),
              _sideAction(Icons.info_outline, 'Política de privacidad', _navyMuted,
                  () => openMerchantAccountPage(context, kMerchantPrivacyUrl)),
              // Con el acceso temporal de administrador no se elimina la cuenta de nadie.
              if (_adminUntil == null)
                _sideAction(Icons.delete_outline_rounded, 'Eliminar mi cuenta', _navyMuted,
                    () => showMerchantAccountDeletion(context,
                        onDeleted: _shell.onAccountDeleted ?? _shell.onLogout)),
              _sideAction(Icons.logout_rounded, 'Cerrar sesión', const Color(0xFFFCA5A5), _shell.onLogout),
            ]),
          ),
        ]),
      );

  Widget _sideAction(IconData icon, String label, Color color, VoidCallback onTap) => TextButton(
        onPressed: onTap,
        style: TextButton.styleFrom(
            foregroundColor: color,
            minimumSize: const Size.fromHeight(46),
            padding: const EdgeInsets.symmetric(horizontal: 12)),
        child: Row(children: [
          Icon(icon, size: 20),
          const SizedBox(width: 11),
          Expanded(child: Text(label)),
        ]),
      );

  Widget _navItem(RestaurantSection s, {int badge = 0}) {
    final selected = _current == s;
    return Padding(
      padding: EdgeInsets.zero,
      child: Material(
        color: selected ? const Color(0xFF1E3A8A) : Colors.transparent,
        borderRadius: BorderRadius.circular(ExpressRadii.control),
        child: InkWell(
          borderRadius: BorderRadius.circular(ExpressRadii.control),
          hoverColor: Colors.white.withValues(alpha: .06),
          onTap: () => _go(s),
          child: Container(
            constraints: const BoxConstraints(minHeight: 42),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(children: [
              Icon(s.icon,
                  size: 20, color: selected ? Colors.white : _navyMuted),
              const SizedBox(width: 13),
              Expanded(
                child: Text(s.label,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight:
                            selected ? FontWeight.w800 : FontWeight.w600,
                        color: selected
                            ? Colors.white
                            : const Color(0xFFD5DDEE))),
              ),
              if (badge > 0)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                      color: const Color(0xFFF59E0B),
                      borderRadius: BorderRadius.circular(ExpressRadii.pill)),
                  child: Text('$badge',
                      style: const TextStyle(
                          color: Color(0xFF1F1300),
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900)),
                ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _topBar({required bool wide}) => Container(
        height: 64,
        padding: const EdgeInsets.fromLTRB(24, 0, 20, 0),
        decoration: const BoxDecoration(
          color: ExpressColors.surface,
          border: Border(bottom: BorderSide(color: ExpressColors.border)),
        ),
        child: Row(children: [
          Expanded(
            child: Text(_current.label,
                style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: ExpressColors.text)),
          ),
          if (_menuOn) ...[
          if (_newCount > 0)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ActionChip(
                avatar: const Icon(Icons.notifications_active_outlined,
                    size: 18, color: ExpressColors.amber),
                label: Text('$_newCount pedido${_newCount == 1 ? '' : 's'} nuevo${_newCount == 1 ? '' : 's'}'),
                labelStyle: TextStyle(
                    fontFamily: ExpressType.family,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: ExpressColors.text),
                onPressed: () => _go(RestaurantSection.orders),
              ),
            ),
          _soundButton(),
          _printButton(),
          const SizedBox(width: 6),
          Text(_open ? 'Abierto' : 'Cerrado',
              style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: _open ? ExpressColors.mint : ExpressColors.coral)),
          const SizedBox(width: 8),
          RSwitch(value: _open, onChanged: (_canEdit && !_saving) ? _setOpen : null),
          const SizedBox(width: 6),
          ],
          IconButton(
              tooltip: 'Actualizar',
              onPressed: _company ? _refreshAll : _load,
              icon: const Icon(Icons.refresh_rounded)),
        ]),
      );

  Widget _content() {
    if (_loading && _state.isEmpty) {
      return const ExpressSkeleton(ExpressSkeletonKind.list);
    }
    if (_error != null && _state.isEmpty) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(_error!, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          FilledButton.icon(
              onPressed: _load,
              icon: const Icon(Icons.refresh),
              label: const Text('Reintentar')),
        ]),
      );
    }
    final key = ValueKey('$_merchantId-${_current.name}');
    if (_company && _current != RestaurantSection.support) return _shipping(key);
    return switch (_current) {
      RestaurantSection.home => _home(),
      RestaurantSection.orders => MarketplaceMerchantPanelPage(
          key: key,
          service: _shell.service,
          access: [_row],
          embedded: true,
        ),
      RestaurantSection.products => MarketplaceMerchantCataloguePage(
          key: key, merchantId: _merchantId, merchantName: _name, embedded: true),
      RestaurantSection.courier => RestaurantCourierPage(
          key: key,
          merchantId: _merchantId,
          onSent: () => _go(RestaurantSection.requests)),
      RestaurantSection.requests =>
        RestaurantCourierRequestsPage(
            key: key, merchantId: _merchantId, categoryKey: _categoryKey),
      RestaurantSection.categories =>
        RestaurantCategoriesPage(key: key, merchantId: _merchantId),
      RestaurantSection.hours =>
        RestaurantHoursPage(key: key, merchantId: _merchantId),
      RestaurantSection.balance => MarketplaceMerchantSettlementsPage(
          key: key, merchantId: _merchantId, merchantName: _name),
      RestaurantSection.payments => RestaurantPaymentsPage(
          key: key, merchantId: _merchantId, service: _shell.service),
      RestaurantSection.reports =>
        RestaurantReportsPage(
            key: key, merchantId: _merchantId, categoryKey: _categoryKey),
      RestaurantSection.reviews =>
        RestaurantReviewsPage(
            key: key, merchantId: _merchantId, categoryKey: _categoryKey),
      RestaurantSection.profile => _mode == 'courier'
          ? RestaurantCourierProfilePage(key: key, merchantId: _merchantId)
          : RestaurantProfilePage(key: key, merchantId: _merchantId),
      RestaurantSection.support =>
        RestaurantSupportPage(key: key, service: _shell.service),
      // Solo las tiene una empresa de envíos, que se dibuja en [_shipping].
      RestaurantSection.newShipment ||
      RestaurantSection.shipments ||
      RestaurantSection.addresses =>
        const SizedBox.shrink(),
    };
  }

  void _openShipment(String id) {
    _envios.open(id);
    setState(() => _section = RestaurantSection.shipments);
  }

  void _repeatShipment(Map<String, dynamic> detail) {
    _envios.repeatDraft = detail;
    _go(RestaurantSection.newShipment);
  }

  /// Pantallas de una empresa de envíos (maqueta J1–J20).
  Widget _shipping(Key key) {
    final c = _envios;
    return switch (_current) {
      RestaurantSection.newShipment => ShippingNewPage(
          key: key,
          controller: c,
          onCreated: _openShipment),
      RestaurantSection.shipments => KeyedSubtree(
          key: key,
          child: ShippingListPage(
              key: _shippingList,
              controller: c,
              onNew: () => _go(RestaurantSection.newShipment),
              onRepeat: _repeatShipment),
        ),
      RestaurantSection.addresses => ShippingAddressesPage(key: key, controller: c),
      RestaurantSection.reports => ShippingReportsPage(key: key, controller: c),
      RestaurantSection.profile => ShippingProfilePage(
          key: key, controller: c, onAddresses: () => _go(RestaurantSection.addresses)),
      _ => ShippingHomePage(
          key: key,
          controller: c,
          name: _name,
          logo: _logo,
          onNew: () => _go(RestaurantSection.newShipment),
          onList: () => _go(RestaurantSection.shipments),
          onAddresses: () => _go(RestaurantSection.addresses),
          onReports: () => _go(RestaurantSection.reports),
          onOpen: _openShipment),
    };
  }

  static const _prepStatuses = {'confirmed', 'preparing'};
  static const _readyStatuses = {'ready', 'searching_driver', 'driver_assigned'};
  static const _wayStatuses = {'picked_up', 'delivering'};

  DateTime? _createdAt(Map<String, dynamic> o) =>
      DateTime.tryParse(o['created_at']?.toString() ?? '')?.toLocal();

  num _amount(Map<String, dynamic> o) =>
      num.tryParse((o['total_amount'] ?? o['subtotal'] ?? 0).toString()) ?? 0;

  String _ago(DateTime? t) {
    if (t == null) return '';
    final m = DateTime.now().difference(t).inMinutes;
    if (m < 1) return 'recién';
    if (m < 60) return 'hace $m min';
    final h = m ~/ 60;
    if (h < 24) return 'hace $h h';
    return 'hace ${h ~/ 24} d';
  }

  String _payLabel(String? m) => (m ?? '').isEmpty ? '' : receiptPaymentLabel(m);

  String get _greeting {
    final h = DateTime.now().hour;
    if (h < 12) return 'Buenos días';
    if (h < 19) return 'Buenas tardes';
    return 'Buenas noches';
  }

  String get _today {
    const days = ['lunes', 'martes', 'miércoles', 'jueves', 'viernes', 'sábado', 'domingo'];
    const months = ['enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio',
      'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre'];
    final d = DateTime.now();
    return '${days[d.weekday - 1][0].toUpperCase()}${days[d.weekday - 1].substring(1)} ${d.day} de ${months[d.month - 1]}';
  }

  Widget _hero(int todayCount, num todaySales) {
    final wide = RUi.wide(context);
    final info = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(_today,
          style: TextStyle(color: Colors.white.withValues(alpha: .85), fontSize: 13, fontWeight: FontWeight.w700)),
      const SizedBox(height: 3),
      Text('$_greeting, $_name',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
              color: Colors.white, fontSize: wide ? 24 : 20, fontWeight: FontWeight.w900, height: 1.2)),
      const SizedBox(height: 5),
      Text(
          todayCount == 0
              ? 'Todavía no hay pedidos hoy.'
              : 'Hoy llevas $todayCount pedido${todayCount == 1 ? '' : 's'} · ${expressMoney(todaySales, _currency)} en ventas',
          style: const TextStyle(color: Colors.white)),
    ]);
    return RHero(
      child: Row(children: [
        _logo(wide ? 64 : 46),
        const SizedBox(width: 16),
        Expanded(child: info),
      ]),
    );
  }

  Widget _grid(List<Widget> children, {required double minWidth, double gap = 12}) =>
      LayoutBuilder(builder: (context, c) {
        final cols = (c.maxWidth / minWidth).floor().clamp(1, children.length);
        final w = (c.maxWidth - gap * (cols - 1)) / cols;
        return Wrap(spacing: gap, runSpacing: gap, children: [
          for (final ch in children) SizedBox(width: w, child: ch),
        ]);
      });

  Widget _sectionTitle(String text, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Row(children: [
          Expanded(
            child: Text(text,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: ExpressColors.text)),
          ),
          if (trailing != null) trailing,
        ]),
      );

  Widget _home() {
    final rating = _profileData['rating'] ?? _merchant['rating'];
    final ratingNum = double.tryParse(rating?.toString() ?? '');
    final now = DateTime.now();
    bool isToday(Map<String, dynamic> o) {
      final t = _createdAt(o);
      return t != null && t.year == now.year && t.month == now.month && t.day == now.day;
    }

    final todayOrders = _orders.where((o) => isToday(o) && !{'cancelled', 'rejected', 'expired'}.contains(_status(o))).toList();
    final todaySales = todayOrders.fold<num>(0, (s, o) => s + _amount(o));
    final orders30 = num.tryParse('${_stats['orders'] ?? 0}') ?? 0;
    final sales30 = num.tryParse('${_stats['sales_products'] ?? 0}') ?? 0;
    final avg = orders30 > 0 ? sales30 / orders30 : 0;

    final columns = <(String, Set<String>, Color, IconData)>[
      ('Nuevos', _newStatuses, const Color(0xFFD97706), Icons.notifications_active_rounded),
      ('Preparando', _prepStatuses, ExpressColors.blue, Icons.soup_kitchen_rounded),
      ('Listos', _readyStatuses, ExpressColors.mint, Icons.check_circle_rounded),
      ('En camino', _wayStatuses, const Color(0xFF7C3AED), Icons.delivery_dining_rounded),
    ];

    final quick = <(String, IconData, RestaurantSection)>[
      ('Agregar producto', Icons.add_circle_outline_rounded, RestaurantSection.products),
      if (_sections.contains(RestaurantSection.courier))
        ('Pedir repartidor', Icons.delivery_dining_outlined, RestaurantSection.courier),
      ('Horarios', Icons.schedule_rounded, RestaurantSection.hours),
      ('Reportes', Icons.insights_rounded, RestaurantSection.reports),
      ('Balance', Icons.account_balance_wallet_outlined, RestaurantSection.balance),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: RUi.pagePadding(context),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1180),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                _hero(todayOrders.length, todaySales),
                const SizedBox(height: 14),
                if (_merchant.containsKey('auto_assign')) ...[
                  _assignCard(),
                  const SizedBox(height: 14),
                ],
                _quickRow([
                  for (final (title, icon, section) in quick)
                    if (_sections.contains(section)) (title, icon, section),
                ]),
                const SizedBox(height: 14),
                _grid(minWidth: 160, [
                  RStat(label: 'Pedidos hoy', value: '${todayOrders.length}', icon: Icons.receipt_long_rounded, color: ExpressColors.blue,
                      hint: '$_activeCount activo${_activeCount == 1 ? '' : 's'} ahora'),
                  RStat(label: 'Ventas hoy', value: expressMoney(todaySales, _currency), icon: Icons.payments_rounded, color: ExpressColors.mint,
                      hint: '${expressMoney(sales30, _currency)} en 30 días'),
                  RStat(label: 'Ticket promedio', value: expressMoney(avg.round(), _currency), icon: Icons.shopping_bag_rounded,
                      color: const Color(0xFF7C3AED),
                      hint: '${orders30.toInt()} pedidos en 30 días'),
                  RStat(label: 'Calificación', value: ratingNum == null ? '—' : ratingNum.toStringAsFixed(1), icon: Icons.star_rounded,
                      color: const Color(0xFFD97706),
                      hint: ratingNum == null ? 'Aún sin reseñas' : 'de 5 estrellas'),
                ]),
                const SizedBox(height: 22),
                _sectionTitle('Tablero de pedidos',
                    trailing: TextButton.icon(
                      onPressed: () => _go(RestaurantSection.orders),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: const Text('Ver todos'),
                    )),
                _grid(minWidth: 210, [
                  for (final (title, statuses, color, icon) in columns)
                    _boardColumn(title, color, icon,
                        _orders.where((o) => statuses.contains(_status(o))).toList()),
                ]),
              ]),
            ),
          ),
        ],
      ),
    );
  }

  Widget _boardColumn(String title, Color color, IconData icon, List<Map<String, dynamic>> list) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .05),
        border: Border.all(color: color.withValues(alpha: .18)),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(
            child: Text(title,
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: color)),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(ExpressRadii.pill)),
            child: Text('${list.length}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
          ),
        ]),
        if (list.isEmpty)
          Container(
            padding: const EdgeInsets.fromLTRB(0, 14, 0, 6),
            alignment: Alignment.center,
            child: const Text('Sin pedidos',
                style: TextStyle(fontSize: 13, color: ExpressColors.textFaint)),
          )
        else
          for (final o in list.take(4)) _orderTile(o, color),
        if (list.length > 4)
          TextButton(
            onPressed: () => _go(RestaurantSection.orders),
            child: Text('+${list.length - 4} más'),
          ),
      ]),
    );
  }

  /// Accesos rápidos: iconos con su nombre debajo, siempre en una fila bajo el saludo.
  Widget _quickRow(List<(String, IconData, RestaurantSection)> items) =>
      LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 600;
        final row = Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: wide ? 8 : 4, children: [
          for (final (title, icon, section) in items)
            Expanded(
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _go(section),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration:
                          BoxDecoration(color: ExpressColors.blueInk, borderRadius: BorderRadius.circular(15)),
                      child: Icon(icon, color: ExpressColors.blue, size: 24),
                    ),
                    const SizedBox(height: 6),
                    Text(title,
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontSize: wide ? 13.5 : 12,
                            height: 1.2,
                            fontWeight: FontWeight.w700,
                            color: ExpressColors.text)),
                  ]),
                ),
              ),
            ),
        ]);
        return Material(
          color: wide ? ExpressColors.surface : Colors.transparent,
          shape: RoundedRectangleBorder(
            side: wide ? const BorderSide(color: ExpressColors.border) : BorderSide.none,
            borderRadius: BorderRadius.circular(16),
          ),
          child: wide
              ? Padding(padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12), child: row)
              : row,
        );
      });

  Widget _orderTile(Map<String, dynamic> o, Color color) {
    final id = o['id']?.toString() ?? '';
    final shown = restaurantOrderCode(id);
    final customer = o['customer_name']?.toString().trim() ?? '';
    final pay = _payLabel(o['payment_method']?.toString());
    final ago = _ago(_createdAt(o));
    final priority = o['is_priority'] == true;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: ExpressColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: ExpressColors.border),
          borderRadius: BorderRadius.circular(12),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: id.isEmpty
              ? null
              : () async {
                  await Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => RUi.themed(MarketplaceMerchantOrderPage(
                              service: _shell.service, orderId: id, summary: o, merchantName: _name))));
                  if (mounted) _load(quiet: true);
                },
          child: Container(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: color, width: 4)),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Text('#$shown',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: ExpressColors.text)),
                if (priority) ...[
                  const SizedBox(width: 6),
                  const Icon(Icons.bolt_rounded, size: 16, color: Color(0xFFD97706)),
                ],
                const SizedBox(width: 6),
                Expanded(
                  child: Text(expressMoney(_amount(o), o['currency_code'] ?? _currency),
                      maxLines: 1,
                      textAlign: TextAlign.right,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: ExpressColors.text)),
                ),
              ]),
              if (customer.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(customer,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14.5, color: ExpressColors.textSoft)),
              ],
              if (ago.isNotEmpty || pay.isNotEmpty) ...[
                const SizedBox(height: 5),
                Row(children: [
                  if (ago.isNotEmpty) ...[
                    const Icon(Icons.schedule_rounded, size: 13, color: ExpressColors.textFaint),
                    const SizedBox(width: 3),
                    Text(ago, style: const TextStyle(fontSize: 13, color: ExpressColors.textMuted)),
                  ],
                  const SizedBox(width: 6),
                  Expanded(
                    child: pay.isEmpty
                        ? const SizedBox.shrink()
                        : Align(
                            alignment: Alignment.centerRight,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                  color: ExpressColors.raised, borderRadius: BorderRadius.circular(ExpressRadii.pill)),
                              child: Text(pay,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontSize: 11.5, fontWeight: FontWeight.w800, color: ExpressColors.textSoft)),
                            ),
                          ),
                  ),
                ]),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

/// El panel solo se dibuja con el estado y el perfil del local ya cargados;
/// así nunca aparece el menú equivocado y luego cambia.
bool restaurantShellReady({
  required Map<String, dynamic> state,
  required Map<String, dynamic> profile,
}) =>
    state.isNotEmpty && profile.isNotEmpty;

/// Perfil recién pedido. Si ya había uno se conserva (`raw` puede ser null);
/// si no había y no llega un mapa con datos, falla para mostrar el error con
/// «Reintentar» en lugar de dejar la pantalla en blanco.
Map<String, dynamic> restaurantProfileFrom(
  Object? raw, {
  required Map<String, dynamic> current,
}) {
  if (raw is Map && raw.isNotEmpty) return Map<String, dynamic>.from(raw);
  if (current.isNotEmpty) return current;
  throw const FormatException('perfil del comercio no disponible');
}

List<Map<String, dynamic>> restaurantOrdersFrom(Object? raw) => raw is List
    ? [for (final o in raw) if (o is Map) Map<String, dynamic>.from(o)]
    : const <Map<String, dynamic>>[];
