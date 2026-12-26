import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'design/express_skeleton.dart';
import 'offline_status.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'express_account_pages.dart' show driverAvailableBalance;
import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';
import 'driver_work_modes.dart' show driverWorkModesRevision;

int _subscriptionInt(Object? raw) {
  if (raw is num) return raw.toInt();
  return int.tryParse(raw?.toString() ?? '') ?? 0;
}

String _subscriptionPriceLabel(Object? amount, Object? currency) =>
    driverMoney(amount, currency ?? 'CLP');

class DriverSubscriptionPage extends StatefulWidget {
  /// Solo para pruebas: respuesta del servidor e historial de pagos.
  final Future<(Map<String, dynamic>, List<Map<String, dynamic>>)> Function()?
      loader;
  const DriverSubscriptionPage({super.key, this.loader});

  @override
  State<DriverSubscriptionPage> createState() => _DriverSubscriptionPageState();
}

class _DriverSubscriptionPageState extends State<DriverSubscriptionPage>
    with WidgetsBindingObserver {
  bool loading = true;
  bool refreshing = false;
  bool choosingPayment = false;
  bool confirmingWallet = false;
  // Planes cuyo último cobro con billetera terminó sin respuesta clara del
  // servidor. No se reintentan hasta una recarga completa de la pantalla.
  final Set<int> _walletOutcomeUncertain = <int>{};
  String? error;
  Map<String, dynamic> state = const {};
  List<Map<String, dynamic>> plans = const [];
  List<Map<String, dynamic>> payments = const [];
  Timer? countdownTimer;
  RealtimeChannel? subscriptionChannel;
  RealtimeChannel? paymentChannel;

  String get userId => supabase.auth.currentUser?.id ?? '';
  bool get _isPlanPurchase =>
      (state['currency_code']?.toString() ?? '').toUpperCase() == 'BOB';
  String get _purchaseLabel => _isPlanPurchase ? 'plan' : 'suscripción';
  String get _purchasePlural => _isPlanPurchase ? 'planes' : 'suscripciones';
  String get _purchaseTitle => _isPlanPurchase ? 'Plan' : 'Suscripción';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
    countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && state['expires_at'] != null) setState(() {});
    });
    _startRealtime();
  }

  void _startRealtime() {
    if (userId.isEmpty) return;
    subscriptionChannel = supabase
        .channel('driver-subscription-' + userId)
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'driver_subscriptions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'driver_id',
            value: userId,
          ),
          callback: (_) => unawaited(_load(silent: true)),
        )
        .subscribe();

    paymentChannel = supabase
        .channel('driver-subscription-payments-' + userId)
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'driver_subscription_payments',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'driver_id',
            value: userId,
          ),
          callback: (_) => unawaited(_load(silent: true)),
        )
        .subscribe();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState lifecycle) {
    if (lifecycle == AppLifecycleState.resumed) {
      unawaited(_load(silent: true));
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    countdownTimer?.cancel();
    final sub = subscriptionChannel;
    final pay = paymentChannel;
    if (sub != null) unawaited(supabase.removeChannel(sub));
    if (pay != null) unawaited(supabase.removeChannel(pay));
    super.dispose();
  }

  List<Map<String, dynamic>> _maps(Object? raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  Future<(Map<String, dynamic>, List<Map<String, dynamic>>)> _fetch() async {
    final response = await supabase.functions.invoke(
      'driver-subscription-payments',
      body: const {'action': 'state'},
    );
    final data = response.data is Map
        ? Map<String, dynamic>.from(response.data as Map)
        : <String, dynamic>{};
    if (data['ok'] != true) {
      throw StateError(
        data['error']?.toString() ?? 'No se pudo cargar la información del plan',
      );
    }

    final raw = await supabase
        .from('driver_subscription_payments')
        .select(
          'id,plan_id,amount,currency_code,provider,status,created_at,paid_at,expires_at,provider_order_id,qr_payload',
        )
        .order('created_at', ascending: false)
        .limit(30);
    return (data, _maps(raw));
  }

  /// Pago por QR aprobado: se refresca también «Qué viajes recibo».
  Future<void> _onPaid() {
    driverWorkModesRevision.value++;
    return _load(silent: true);
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) _walletOutcomeUncertain.clear();
    if (!silent && mounted) setState(() => loading = true);
    try {
      final (data, history) = await (widget.loader ?? _fetch)();
      final rawState = data['state'] is Map
          ? Map<String, dynamic>.from(data['state'] as Map)
          : <String, dynamic>{};
      final rawZone = data['zone'] is Map
          ? Map<String, dynamic>.from(data['zone'] as Map)
          : <String, dynamic>{};
      final rawPlans = _maps(data['plans']);
      final mergedState = <String, dynamic>{
        ...rawState,
        'feature_enabled':
            data['feature_enabled'] ?? rawState['feature_enabled'],
        'enforce_access':
            data['enforce_access'] ?? rawState['enforce_access'],
        'zone_name': rawZone['name'] ?? rawState['zone_name'],
        'zone_key': rawZone['zone_key'] ?? rawState['zone_key'],
        'currency_code': rawZone['currency_code'] ??
            rawState['currency_code'] ??
            (rawPlans.isNotEmpty ? rawPlans.first['currency_code'] : null),
        'payment_provider_key':
            data['payment_provider_key'] ?? rawState['payment_provider_key'],
        'payment_provider_label':
            data['payment_provider_label'] ??
                rawState['payment_provider_label'],
        'provider_enabled':
            data['provider_enabled'] ?? rawState['provider_enabled'],
        'provider_configured':
            data['provider_configured'] ?? rawState['provider_configured'],
      };

      if (!mounted) return;
      setState(() {
        state = mergedState;
        plans = rawPlans;
        payments = history;
        loading = false;
        refreshing = false;
        error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        loading = false;
        refreshing = false;
        error = ExpressRuntimeChannel.userSafeError(
          e,
          fallback: 'No se pudo actualizar la información del plan.',
        );
      });
    }
  }

  Future<void> _refresh() async {
    if (refreshing) return;
    setState(() => refreshing = true);
    await _load(silent: true);
  }

  Duration _remaining() {
    final expires = DateTime.tryParse(state['expires_at']?.toString() ?? '');
    if (expires == null) return Duration.zero;
    final left = expires.toUtc().difference(DateTime.now().toUtc());
    return left.isNegative ? Duration.zero : left;
  }

  String _two(int value) => value.toString().padLeft(2, '0');

  String _date(Object? raw) {
    final value = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    if (value == null) return '—';
    return _two(value.day) +
        '/' +
        _two(value.month) +
        '/' +
        value.year.toString() +
        ' · ' +
        _two(value.hour) +
        ':' +
        _two(value.minute);
  }

  String _money(Object? amount, [String? currency]) =>
      driverMoney(amount, currency ?? state['currency_code'] ?? 'BOB');

  String _paymentProviderLabel() {
    final explicit = state['payment_provider_label']?.toString().trim();
    if (explicit != null && explicit.isNotEmpty) return explicit;
    final key = state['payment_provider_key']?.toString();
    switch (key) {
      case 'mercado_pago':
        return 'Mercado Pago';
      case 'veripagos_qr':
        return 'QR Bolivia';
      default:
        return 'método de pago';
    }
  }

  List<String> _benefits(Map<String, dynamic> plan) {
    final raw = plan['benefits'];
    if (raw is! List) return const [];
    return raw
        .map((e) => e.toString())
        .where((e) => e.trim().isNotEmpty)
        .toList();
  }

  Future<void> _resumePendingPayment(
    Map<String, dynamic> payment,
  ) async {
    final status = payment['status']?.toString() ?? '';
    if (status != 'pending' && status != 'in_process') return;

    Map<String, dynamic> data = <String, dynamic>{
      ...payment,
      'payment_id': payment['id'],
      'checkout_url': payment['qr_payload'],
      'qr': payment['qr_payload'],
    };

    try {
      final provider = payment['provider']?.toString() ?? '';
      final payload = payment['qr_payload']?.toString() ?? '';
      if (payload.trim().isEmpty) {
        final planId = payment['plan_id'];
        final response = await supabase.functions.invoke(
          'driver-subscription-payments',
          body: {'action': 'create', 'plan_id': planId},
        );
        final refreshed = response.data is Map
            ? Map<String, dynamic>.from(response.data as Map)
            : <String, dynamic>{};
        if (refreshed['ok'] != true) {
          throw StateError(
            refreshed['error']?.toString() ??
                'No se pudo recuperar el pago pendiente',
          );
        }
        data = <String, dynamic>{...data, ...refreshed};
      } else if (provider == 'mercado_pago') {
        data['provider'] = 'mercado_pago';
        data['checkout_url'] = payload;
      } else {
        data['provider'] = provider;
        data['qr'] = payload;
      }

      if (!mounted) return;
      if (data['provider']?.toString() == 'mercado_pago') {
        await showDriverSheet<void>(
          context,
          dismissible: false,
          builder: (_) => [
            _DriverSubscriptionMercadoPagoSheet(
              payment: data,
              onApproved: _onPaid,
            ),
          ],
        );
      } else {
        await showDriverSheet<void>(
          context,
          dismissible: false,
          builder: (_) => [
            _DriverSubscriptionQrSheet(
              payment: data,
              onApproved: _onPaid,
            ),
          ],
        );
      }
      if (mounted) await _load(silent: true);
    } catch (e) {
      if (!mounted) return;
      _snack(
        ExpressRuntimeChannel.userSafeError(
          e,
          fallback: 'No se pudo reabrir el pago pendiente.',
        ),
      );
    }
  }

  Future<void> _buy(Map<String, dynamic> plan) async {
    if (choosingPayment || confirmingWallet) return;
    if (state['feature_enabled'] != true) {
      _snack(_isPlanPurchase
          ? 'Los planes no están disponibles en tu zona.'
          : 'Las suscripciones no están disponibles en tu zona.');
      return;
    }
    setState(() => choosingPayment = true);
    try {
      final planId = _subscriptionInt(plan['id']);
      if (planId <= 0) throw StateError('Plan inválido.');
      final price = _money(plan['amount'], plan['currency_code']?.toString());
      final currency = (plan['currency_code']?.toString() ?? '').toUpperCase();
      final providerEnabled = state['provider_enabled'] == true;
      var canWallet = false;
      String walletDescription = 'No se pudo consultar la billetera.';
      String walletAfter = '—';

      try {
        final raw = await supabase.rpc('ensure_country_wallet_v2',
          params: {'p_channel': ExpressRuntimeChannel.name})
            .timeout(const Duration(seconds: 15));
        if (raw is Map) {
          final wallet = Map<String, dynamic>.from(raw);
          final walletCurrency =
              (wallet['currency']?.toString() ?? '').toUpperCase();
          // Lo apartado para un retiro en revisión no paga el plan.
          final withdrawal = await supabase
              .rpc('driver_withdrawal_status_v1')
              .timeout(const Duration(seconds: 15));
          final walletAmount = driverAvailableBalance(
            double.tryParse('${wallet['balance']}') ?? 0,
            withdrawal is Map
                ? double.tryParse('${withdrawal['pending_amount']}') ?? 0
                : 0,
          );
          final planAmount = (plan['amount'] as num?)?.toDouble() ??
              double.tryParse(plan['amount']?.toString() ?? '') ?? 0;
          final walletBalance = _money(walletAmount, walletCurrency);
          walletAfter = _money(walletAmount - planAmount, walletCurrency);
          canWallet = walletCurrency == currency &&
              planAmount > 0 && walletAmount >= planAmount;
          walletDescription = walletCurrency != currency
              ? 'La moneda de tu billetera no coincide con la del plan.'
              : canWallet
                  ? 'Saldo disponible: $walletBalance'
                  : 'Saldo $walletBalance · Insuficiente. '
                    'Puedes recargar desde Billetera.';
        }
      } catch (_) {
        walletDescription =
            'La billetera no está disponible. '
            'Puedes pagar con el medio de pago de tu zona.';
      }

      if (!mounted) return;
      final choice = await showDriverSheet<String>(
        context,
        builder: (sheetContext) => [
          DriverSheetTitle('Pagar $_purchaseLabel'),
          DriverValues([
            (
              _purchaseTitle,
              '${plan['name'] ?? 'Plan Express'}',
              DriverValue.normal
            ),
            ('Precio', price, DriverValue.total),
          ]),
          const SizedBox(height: 14),
          DriverSheetCard(children: [
            DriverRow(
              icon: Icons.account_balance_wallet_rounded,
              tone: canWallet ? DriverTone.blue : DriverTone.off,
              title: 'Billetera Express',
              subtitle: walletDescription,
              chevron: canWallet,
              onTap:
                  canWallet ? () => Navigator.pop(sheetContext, 'wallet') : null,
            ),
            if (providerEnabled)
              DriverRow(
                icon: state['payment_provider_key'] == 'veripagos_qr'
                    ? Icons.qr_code_2_rounded
                    : Icons.credit_card_rounded,
                title: _paymentProviderLabel(),
                subtitle: 'Completa el pago con la pasarela de tu zona.',
                chevron: true,
                onTap: () => Navigator.pop(sheetContext, 'provider'),
              ),
          ]),
          const SizedBox(height: 14),
          DriverSheetButton(
            label: 'Cancelar',
            outlined: true,
            onPressed: () => Navigator.pop(sheetContext),
          ),
        ],
      );

      if (!mounted || choice == null) return;
      if (choice == 'wallet') {
        if (!canWallet) return;
        final accepted = await showDriverSheet<bool>(
          context,
          builder: (sheetContext) => [
            const DriverSheetTitle('Confirmar compra con billetera'),
            DriverValues([
              (
                _purchaseTitle,
                '${plan['name'] ?? 'Express'}',
                DriverValue.normal
              ),
              ('Se descontarán', price, DriverValue.normal),
              ('Saldo después', walletAfter, DriverValue.total),
            ]),
            const SizedBox(height: 12),
            const DriverText('La compra se realiza una sola vez al confirmar.'),
            const SizedBox(height: 12),
            DriverSheetButton(
              label: 'Confirmar pago',
              onPressed: () => Navigator.pop(sheetContext, true),
            ),
            const SizedBox(height: 10),
            DriverSheetButton(
              label: 'Cancelar',
              outlined: true,
              onPressed: () => Navigator.pop(sheetContext, false),
            ),
          ],
        );
        if (accepted == true && mounted) {
          await _payWithWallet(planId);
        }
      } else if (choice == 'provider') {
        await _buyWithProvider(plan);
      }
    } catch (e) {
      if (mounted) _snack(ExpressRuntimeChannel.userSafeError(
        e, fallback: 'No se pudo preparar la compra del plan.'));
    } finally {
      if (mounted) setState(() => choosingPayment = false);
    }
  }

  Future<void> _payWithWallet(int planId) async {
    // Sin respuesta válida del servidor no se confirma ningún cobro.
    if (!ExpressConnectivityMonitor.instance.isOnline) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
        content: Text('Sin conexión. El pago se habilita al recuperar internet.'),
      ));
      return;
    }
    if (confirmingWallet) return;
    if (_walletOutcomeUncertain.contains(planId)) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(const SnackBar(
        content: Text(
          'Revisa el estado de tu pago antes de reintentar: el cobro anterior '
          'no tuvo confirmación.'),
      ));
      return;
    }
    setState(() => confirmingWallet = true);
    var outcomeUncertain = false;
    try {
      // This existing DB RPC locks the country wallet, checks the plan's
      // currency and balance, charges and activates in one transaction.
      // Never deduct or activate from client-side fields.
      final result = await supabase.rpc(
        'pay_driver_subscription_with_country_wallet',
        params: {'p_plan_id': planId},
      );
      if (result is! Map || result['provider'] != 'wallet' ||
          result['payment_id'] == null) {
        throw StateError('No se pudo confirmar la compra.');
      }
      // Con plan cambia qué viajes recibe y cuánto paga por ellos.
      driverWorkModesRevision.value++;
      await _load(silent: true);
      if (mounted) _snack('Pago realizado con Billetera Express.');
    } catch (e) {
      // Un fallo de red o una respuesta sin confirmación puede significar que
      // el cobro sí se hizo. En ese caso se bloquea el reintento y se relee el
      // estado real del servidor.
      outcomeUncertain = isExpressNetworkFailure(e) ||
          e is TimeoutException ||
          (e is StateError && e.message == 'No se pudo confirmar la compra.');
      if (outcomeUncertain) {
        _walletOutcomeUncertain.add(planId);
        if (mounted) {
          _snack('No sabemos si el cobro se completó. Revisa el estado del plan '
              'antes de volver a intentarlo.');
        }
        unawaited(_load(silent: true));
      } else if (mounted) {
        _snack(ExpressRuntimeChannel.userSafeError(
          e, fallback: 'No se pudo completar el pago con tu billetera.'));
      }
    } finally {
      if (mounted) setState(() => confirmingWallet = false);
    }
  }

  Future<void> _buyWithProvider(Map<String, dynamic> plan) async {
    if (state['provider_enabled'] != true) {
      _snack('La pasarela de pago no está disponible en esta zona.');
      return;
    }
    try {
      _snack(
        state['payment_provider_key'] == 'mercado_pago'
            ? 'Preparando Mercado Pago…'
            : 'Generando QR de pago…',
      );
      final response = await supabase.functions.invoke(
        'driver-subscription-payments',
        body: {'action': 'create', 'plan_id': plan['id']},
      );
      final data = response.data is Map
          ? Map<String, dynamic>.from(response.data as Map)
          : <String, dynamic>{};
      if (data['ok'] != true) {
        throw StateError(
          data['error']?.toString() ?? 'No se pudo generar el QR',
        );
      }
      if (!mounted) return;
      if (data['provider']?.toString() == 'mercado_pago') {
        await showDriverSheet<void>(
          context,
          dismissible: false,
          builder: (_) => [
            _DriverSubscriptionMercadoPagoSheet(
              payment: data,
              onApproved: _onPaid,
            ),
          ],
        );
      } else {
        await showDriverSheet<void>(
          context,
          dismissible: false,
          builder: (_) => [
            _DriverSubscriptionQrSheet(
              payment: data,
              onApproved: _onPaid,
            ),
          ],
        );
      }
      if (mounted) await _load(silent: true);
    } catch (e) {
      if (mounted) {
        _snack(
          ExpressRuntimeChannel.userSafeError(
            e,
            fallback: 'No se pudo iniciar el pago. Intenta nuevamente.',
          ),
        );
      }
    }
  }

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) => DriverPage(
        title: _purchaseTitle,
        tabBar: false,
        actions: [
          DriverPageAction(Icons.refresh_rounded, 'Actualizar', _refresh),
        ],
        onRefresh: _refresh,
        body: loading ? const ExpressSkeleton(ExpressSkeletonKind.cards) : null,
        children: loading ? const [] : _content(),
      );

  List<Widget> _content() {
    final enabled = state['feature_enabled'] == true;
    final active = state['usable'] == true;
    final busy = choosingPayment || confirmingWallet || refreshing;
    return [
      if (error != null)
        DriverBanner(
          tone: DriverTone.bad,
          icon: Icons.error_outline_rounded,
          title: 'No se pudo actualizar',
          text: error!,
          action: 'Reintentar',
          onAction: _refresh,
        ),
      if (state.isNotEmpty) ...[
        if (active) ...[
          _hero(),
          _countdown(),
        ] else if (enabled)
          DriverBadgeMessage(
            icon: Icons.workspace_premium_rounded,
            tone: DriverTone.bad,
            title: state['status'] == 'suspended'
                ? (_isPlanPurchase
                    ? 'Tu plan está suspendido'
                    : 'Tu suscripción está suspendida')
                : 'Sin $_purchaseLabel ${_isPlanPurchase ? 'activo' : 'activa'}',
            text: 'Elige un plan para seguir trabajando con Express. Paga con '
                'tu billetera o con el método disponible en tu zona.',
          )
        else
          DriverBadgeMessage(
            icon: Icons.workspace_premium_rounded,
            title: 'No hay $_purchasePlural por ahora',
            text: 'Puedes seguir trabajando con normalidad.',
          ),
        if (enabled) ...[
          DriverHeading('Elige tu $_purchaseLabel'),
          if (plans.isEmpty)
            DriverText('Por ahora no hay $_purchasePlural en tu zona.')
          else
            DriverSheetCard(children: [
              for (final plan in plans)
                DriverRow(
                  icon: Icons.workspace_premium_rounded,
                  title: 'Comprar ${plan['name'] ?? 'plan'}',
                  subtitle: _days(plan['days']),
                  subtitle2:
                      _benefits(plan).isEmpty ? null : _benefits(plan).join(' · '),
                  value: _money(
                      plan['amount'], plan['currency_code']?.toString()),
                  chevron: true,
                  onTap: busy ? null : () => _buy(plan),
                ),
            ]),
        ],
        if (enabled || payments.isNotEmpty) ...[
          const DriverHeading('Historial de pagos'),
          if (payments.isEmpty)
            DriverText('Todavía no hay pagos. Tus pagos de $_purchaseLabel '
                'aparecerán aquí.')
          else
            DriverSheetCard(
                children: [for (final p in payments) _paymentRow(p)]),
        ],
      ],
    ];
  }

  static String _days(Object? raw) {
    final days = _subscriptionInt(raw);
    return days == 1 ? '1 día' : '$days días';
  }

  Widget _hero() {
    final gift = state['is_welcome_gift'] == true;
    final giftDays = _subscriptionInt(state['gift_days']);
    final until = _date(state['expires_at']);
    return DriverHero(
      label: gift
          ? 'Regalo de bienvenida'
          : state['plan_name']?.toString() ?? 'Plan Express',
      amount: gift
          ? (giftDays > 0 ? '${_days(giftDays)} de regalo' : 'Días de regalo')
          : _isPlanPurchase
              ? 'Activo'
              : 'Activa',
      lines: [
        gift
            ? 'Hasta el $until. Al terminar el regalo, elige un plan para '
                'seguir trabajando.'
            : 'Vence el $until. Conéctate y desconéctate cuando quieras.',
      ],
    );
  }

  Widget _countdown() {
    final left = _remaining();
    return DriverTiles([
      ('Días', _two(left.inDays)),
      ('Horas', _two(left.inHours.remainder(24))),
      ('Min', _two(left.inMinutes.remainder(60))),
      ('Seg', _two(left.inSeconds.remainder(60))),
    ]);
  }

  Widget _paymentRow(Map<String, dynamic> payment) {
    final status = payment['status']?.toString() ?? 'pending';
    final canResume = status == 'pending' || status == 'in_process';
    final plan = plans
        .where((p) =>
            _subscriptionInt(p['id']) == _subscriptionInt(payment['plan_id']))
        .firstOrNull;
    final provider = payment['provider']?.toString() ?? '';
    final (chip, tone) = switch (status) {
      'approved' => ('Pagado', DriverTone.ok),
      'rejected' => ('Rechazado', DriverTone.bad),
      'cancelled' => ('Cancelado', DriverTone.off),
      'expired' => ('Vencido', DriverTone.off),
      'refunded' => ('Reembolsado', DriverTone.off),
      _ => ('Pendiente', DriverTone.wait),
    };
    final providerLabel = switch (provider) {
      'mercado_pago' => 'Mercado Pago',
      'veripagos' || 'veripagos_qr' => 'QR Bolivia',
      'wallet' => 'Billetera Express',
      '' => 'Pago',
      _ => provider,
    };
    return DriverRow(
      icon: Icons.receipt_long_rounded,
      title: plan?['name']?.toString() ?? 'Pago de $_purchaseLabel',
      subtitle: '${_date(payment['created_at'])} · $providerLabel',
      value: _money(payment['amount'], payment['currency_code']?.toString()),
      chip: chip,
      chipTone: tone,
      chevron: canResume,
      onTap: canResume ? () => _resumePendingPayment(payment) : null,
    );
  }
}

class _DriverSubscriptionMercadoPagoSheet extends StatefulWidget {
  final Map<String, dynamic> payment;
  final FutureOr<void> Function() onApproved;

  const _DriverSubscriptionMercadoPagoSheet({
    required this.payment,
    required this.onApproved,
  });

  @override
  State<_DriverSubscriptionMercadoPagoSheet> createState() =>
      _DriverSubscriptionMercadoPagoSheetState();
}

class _DriverSubscriptionMercadoPagoSheetState
    extends State<_DriverSubscriptionMercadoPagoSheet>
    with WidgetsBindingObserver {
  Timer? timer;
  bool checking = false;
  bool opening = false;
  String status = 'Completa el pago en Mercado Pago.';

  int get paymentId => _subscriptionInt(widget.payment['payment_id']);

  String get checkoutUrl =>
      widget.payment['checkout_url']?.toString() ?? '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    timer = Timer.periodic(
      const Duration(seconds: 6),
      (_) => unawaited(_verify()),
    );
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => unawaited(_openCheckout()),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_verify());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    super.dispose();
  }

  Future<Map<String, dynamic>> _call(String action) async {
    final response = await supabase.functions.invoke(
      'driver-subscription-payments',
      body: {'action': action, 'payment_id': paymentId},
    );
    final data = response.data is Map
        ? Map<String, dynamic>.from(response.data as Map)
        : <String, dynamic>{};
    if (data['ok'] != true) {
      throw StateError(
        data['error']?.toString() ?? 'No se pudo verificar el pago',
      );
    }
    return data;
  }

  Future<void> _openCheckout() async {
    if (opening || checkoutUrl.isEmpty) return;
    setState(() => opening = true);
    try {
      final uri = Uri.tryParse(checkoutUrl);
      if (uri == null) {
        throw StateError('Mercado Pago devolvió un enlace inválido.');
      }
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!opened) {
        throw StateError('No se pudo abrir Mercado Pago.');
      }
      if (mounted) {
        setState(
          () => status =
              'Pago abierto en Mercado Pago. Al volver a Express verificaremos automáticamente.',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => status = ExpressRuntimeChannel.userSafeError(
            e,
            fallback: 'No se pudo abrir el pago.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => opening = false);
    }
  }

  Future<void> _verify() async {
    if (checking || paymentId <= 0) return;
    setState(() => checking = true);
    try {
      final data = await _call('verify');
      if (!mounted) return;
      if (data['approved'] == true) {
        timer?.cancel();
        setState(
          () => status =
              'Pago confirmado. Tu ${widget.payment['currency_code'] == 'BOB' ? 'plan ya está activo' : 'suscripción ya está activa'}.',
        );
        await widget.onApproved();
        await Future<void>.delayed(const Duration(milliseconds: 700));
        if (mounted) Navigator.pop(context);
        return;
      }

      final raw = data['status']?.toString() ?? 'pending';
      final label = raw == 'pending'
          ? 'Pendiente'
          : raw == 'in_process'
              ? 'Procesando'
              : raw;
      setState(
        () => status =
            'Estado: ' + label + '. Express seguirá verificando el pago.',
      );
    } catch (e) {
      if (mounted) {
        setState(
          () => status =
              'No pudimos confirmar todavía. Puedes volver a verificar.',
        );
      }
    } finally {
      if (mounted) setState(() => checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final amount = _subscriptionPriceLabel(
      widget.payment['amount'],
      widget.payment['currency_code'],
    );

    final plan = widget.payment['currency_code'] == 'BOB';
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DriverSheetTitle('Mercado Pago'),
        DriverBadgeMessage(
          icon: Icons.account_balance_wallet_rounded,
          title: amount,
          text: status,
        ),
        const SizedBox(height: 10),
        DriverText(
          'El pago se realiza en el sitio seguro de Mercado Pago. Al volver a '
          'Express, ${plan ? 'el plan se activará' : 'la suscripción se activará'} '
          'cuando Mercado Pago confirme el pago.',
        ),
        const SizedBox(height: 14),
        DriverSheetButton(
          label: opening ? 'Abriendo…' : 'Abrir Mercado Pago',
          onPressed: opening ? null : _openCheckout,
        ),
        const SizedBox(height: 10),
        DriverSheetButton(
          label: checking ? 'Verificando…' : 'Verificar pago',
          outlined: true,
          onPressed: checking ? null : _verify,
        ),
        const SizedBox(height: 10),
        DriverSheetButton(
          label: 'Cerrar',
          outlined: true,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  }
}

class _DriverSubscriptionQrSheet extends StatefulWidget {
  final Map<String, dynamic> payment;
  final FutureOr<void> Function() onApproved;

  const _DriverSubscriptionQrSheet({
    required this.payment,
    required this.onApproved,
  });

  @override
  State<_DriverSubscriptionQrSheet> createState() =>
      _DriverSubscriptionQrSheetState();
}

class _DriverSubscriptionQrSheetState
    extends State<_DriverSubscriptionQrSheet> {
  Timer? timer;
  bool checking = false;
  bool cancelling = false;
  String status = 'Esperando confirmación automática…';

  int get paymentId => _subscriptionInt(widget.payment['payment_id']);

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(
      const Duration(seconds: 7),
      (_) => unawaited(_verify()),
    );
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  Future<Map<String, dynamic>> _call(String action) async {
    final response = await supabase.functions.invoke(
      'driver-subscription-payments',
      body: {'action': action, 'payment_id': paymentId},
    );
    final data = response.data is Map
        ? Map<String, dynamic>.from(response.data as Map)
        : <String, dynamic>{};
    if (data['ok'] != true) {
      throw StateError(
        data['error']?.toString() ?? 'No se pudo verificar',
      );
    }
    return data;
  }

  Future<void> _verify() async {
    if (checking || paymentId <= 0) return;
    setState(() => checking = true);
    try {
      final data = await _call('verify');
      if (!mounted) return;
      if (data['approved'] == true) {
        timer?.cancel();
        setState(() => status = 'Pago confirmado. Plan activado.');
        await widget.onApproved();
        await Future<void>.delayed(const Duration(milliseconds: 650));
        if (mounted) Navigator.pop(context);
        return;
      }
      setState(() {
        status = 'Pago ' +
            (data['status']?.toString() ?? 'pendiente') +
            ' · verificación automática activa';
      });
    } catch (_) {
      if (mounted) {
        setState(
          () => status =
              'Todavía no se pudo confirmar. Seguiremos verificando.',
        );
      }
    } finally {
      if (mounted) setState(() => checking = false);
    }
  }

  Future<void> _cancel() async {
    if (cancelling) return;
    setState(() => cancelling = true);
    try {
      final data = await _call('cancel');
      if (!mounted) return;
      // Si el QR ya fue pagado, el servidor activa el plan y no se cancela.
      if (data['approved'] == true) {
        timer?.cancel();
        setState(() => status = data['warning']?.toString() ??
            'Pago confirmado. Plan activado.');
        await widget.onApproved();
        await Future<void>.delayed(const Duration(milliseconds: 1500));
        if (mounted) Navigator.pop(context);
        return;
      }
      // El pago está en revisión: el QR sigue activo y no se cierra el diálogo.
      if (data['status'] == 'pending_review') {
        setState(() => status = data['warning']?.toString() ??
            'Estamos confirmando tu pago. No canceles el QR.');
        return;
      }
      Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => status = e.toString());
    } finally {
      if (mounted) setState(() => cancelling = false);
    }
  }

  Widget _qrWidget() {
    final raw = widget.payment['qr']?.toString() ?? '';
    if (raw.startsWith('http://') || raw.startsWith('https://')) {
      return Image.network(
        raw,
        width: 240,
        height: 240,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => const _QrUnavailable(),
      );
    }

    var encoded = raw;
    if (raw.startsWith('data:')) {
      final comma = raw.indexOf(',');
      if (comma >= 0) encoded = raw.substring(comma + 1);
    }
    try {
      final Uint8List bytes = base64Decode(
        encoded.replaceAll('\n', '').replaceAll(' ', ''),
      );
      return Image.memory(
        bytes,
        width: 240,
        height: 240,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => const _QrUnavailable(),
      );
    } catch (_) {
      return const _QrUnavailable();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DriverSheetTitle('Paga con QR'),
        Center(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
            ),
            child: _qrWidget(),
          ),
        ),
        const SizedBox(height: 14),
        DriverValues([
          (
            'Total',
            _subscriptionPriceLabel(
              widget.payment['amount'],
              widget.payment['currency_code'] ?? widget.payment['currency'],
            ),
            DriverValue.total
          ),
        ]),
        const SizedBox(height: 12),
        DriverText(status),
        const SizedBox(height: 6),
        const DriverText('Puedes dejar esta ventana abierta. Express comprobará '
            'el pago automáticamente.'),
        const SizedBox(height: 14),
        DriverSheetButton(
          label: checking ? 'Verificando…' : 'Verificar ahora',
          onPressed: checking ? null : _verify,
        ),
        const SizedBox(height: 10),
        DriverSheetButton(
          label: cancelling ? 'Cancelando…' : 'Cancelar pago',
          outlined: true,
          danger: true,
          onPressed: cancelling ? null : _cancel,
        ),
      ],
    );
  }
}

class _QrUnavailable extends StatelessWidget {
  const _QrUnavailable();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: 240,
      height: 240,
      child: Center(
        child: Text(
          'No se pudo mostrar el QR.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Color(0xFF667085)),
        ),
      ),
    );
  }
}
