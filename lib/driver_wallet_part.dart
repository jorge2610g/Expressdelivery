part of 'express_account_pages.dart';

// Billetera del conductor (docs/maquetas/flujo-conductor, pantalla 7).

const _zoneExtraReference = 'zone_extra:';

/// Texto e icono de un movimiento de la billetera del conductor.
({IconData icon, String label, String? note}) driverMovementText(
  Map<String, dynamic> row, {
  bool plan = false,
  bool workModes = false,
}) {
  final reference = row['reference']?.toString().trim() ?? '';
  if (reference.startsWith(_zoneExtraReference)) {
    // Con «Qué viajes recibo»: «Adicional <barrio>».
    final zone = reference.substring(_zoneExtraReference.length).trim();
    if (workModes && zone.isNotEmpty) {
      return (
        icon: Icons.add_circle_rounded,
        label: 'Adicional $zone',
        note: null,
      );
    }
    return (
      icon: Icons.add_circle_rounded,
      label: 'Adicional de zona',
      note: reference.substring(_zoneExtraReference.length),
    );
  }
  final (icon, label) = switch (row['type']?.toString()) {
    _ when reference.startsWith('benefit:coupon:') => (
        Icons.local_offer_rounded,
        workModes ? 'Cupón de Express' : 'Cupón Express acreditado'
      ),
    _ when reference.startsWith('benefit:challenge:') => (
        Icons.emoji_events_rounded,
        'Bono de reto'
      ),
    _ when reference.startsWith('driver_subscription:') => (
        Icons.workspace_premium_rounded,
        plan ? 'Pago del plan' : 'Pago de la suscripción'
      ),
    'earning' => (Icons.payments_rounded, 'Ingreso por viaje'),
    'commission' => (Icons.percent_rounded, 'Comisión Express'),
    'payment' => (Icons.shopping_bag_rounded, 'Pago de servicio'),
    'refund' => (Icons.undo_rounded, 'Devolución'),
    'topup' => (Icons.add_rounded, 'Recarga'),
    _ => (Icons.tune_rounded, 'Ajuste de billetera'),
  };
  // Las referencias internas (claves e identificadores) no se muestran.
  final readable = reference.contains(' ') &&
      !RegExp(r'[0-9a-f]{8}-[0-9a-f]{4}').hasMatch(reference);
  return (icon: icon, label: label, note: readable ? reference : null);
}

/// Saldo que se puede usar: sin lo apartado para un retiro en revisión. Es el
/// mismo número que «Qué viajes recibo».
double driverAvailableBalance(double balance, double reserved) =>
    balance > 0 && reserved > 0 ? balance - reserved : balance;

class _DriverWalletView extends StatelessWidget {
  final _WalletBundle data;
  final Map<String, dynamic>? pending;
  final bool production;
  final Future<void> Function() onRefresh;
  final VoidCallback onTopup;
  final ValueChanged<Map<String, dynamic>> onPending;
  final VoidCallback onPayDebt;
  final ValueChanged<num> onPayAdjustment;
  final VoidCallback onWithdraw;
  const _DriverWalletView({
    required this.data,
    required this.pending,
    required this.production,
    required this.onRefresh,
    required this.onTopup,
    required this.onPending,
    required this.onPayDebt,
    required this.onPayAdjustment,
    required this.onWithdraw,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final balance = _money(data.wallet['balance']);
    final currency = expressCurrencyCode(data.wallet['currency']);
    final zoneRaw = data.subscriptionCatalog['zone'];
    final zone =
        zoneRaw is Map ? Map<String, dynamic>.from(zoneRaw) : const {};
    final zoneCurrency =
        expressCurrencyCode(zone['currency_code'], fallback: currency);
    final mismatch = zoneCurrency != currency;
    String m(Object? v, [Object? c]) => driverMoney(v, c ?? currency);

    var earnings = 0.0;
    var commissions = 0.0;
    for (final row in data.movements) {
      final amount = _money(row['amount']);
      if (row['type'] == 'earning') earnings += amount;
      if (row['type'] == 'commission') commissions += amount.abs();
    }

    final w = data.withdrawal;
    // Con los retiros apagados no se nombra nada de retirar.
    final withdrawals = w['enabled'] == true;
    final canWithdraw = w['can_request'] == true;
    final reserved = _money(w['pending_amount']);
    final history = [
      if (withdrawals && w['history'] is List)
        for (final h in (w['history'] as List).whereType<Map>()) h,
    ];
    final topups =
        data.topups.where((t) => t['status']?.toString() == 'pending');
    final debt = _money(data.cancellationDebts['total']);
    final adjustment = _money(data.adminAdjustmentDebts['total']);
    final reasons = [
      if (data.adminAdjustmentDebts['debts'] is List)
        for (final d in (data.adminAdjustmentDebts['debts'] as List)
            .whereType<Map>()
            .take(3))
          '${d['reason'] ?? 'Ajuste administrativo'}',
    ];
    const testNote = ' Las deudas de Prueba no generan pagos reales.';
    final provider = zoneCurrency == 'CLP'
        ? 'Mercado Pago'
        : zoneCurrency == 'BOB'
            ? 'VeriPagos'
            : 'el medio de pago de tu zona';

    final sub = data.subscriptionState;
    final plan = zoneCurrency == 'BOB';
    final subActive = sub['usable'] == true;
    final subShown = subActive ||
        data.subscriptionCatalog['enabled'] == true ||
        sub['feature_enabled'] == true;
    final expires =
        DateTime.tryParse(sub['expires_at']?.toString() ?? '')?.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');

    return DriverPage(
      title: 'Billetera',
      onRefresh: onRefresh,
      actions: [
        DriverPageAction(Icons.refresh_rounded, 'Actualizar', onRefresh),
      ],
      children: [
        DriverHero(
          label: balance < 0 ? 'Saldo por regularizar' : 'Saldo disponible',
          amount: m(mismatch
              ? balance
              : driverAvailableBalance(balance, reserved)),
          actions: [
            if (!mismatch)
              DriverHeroButton(
                icon: Icons.add_rounded,
                label: 'Recargar',
                onPressed: onTopup,
              ),
            if (withdrawals && balance > 0)
              DriverHeroButton(
                key: const ValueKey('driver-withdrawal-open'),
                icon: Icons.north_east_rounded,
                label: 'Retirar',
                onPressed: canWithdraw ? onWithdraw : null,
              ),
          ],
        ),
        if (withdrawals && balance > 0 && !canWithdraw && reserved <= 0)
          if (w['blocked_reason'] != null)
            DriverText('Para retirar: ${w['blocked_reason']}'),
        if (mismatch)
          DriverBanner(
            tone: DriverTone.wait,
            icon: Icons.currency_exchange_rounded,
            title: 'Tu saldo está en otra moneda',
            text: 'Tu saldo está en $currency, pero '
                '${zone['name'] ?? 'tu zona'} opera en $zoneCurrency. El saldo '
                'se conserva y no se convierte. Las recargas quedan bloqueadas '
                'hasta usar una billetera en la moneda de la zona.',
          ),
        if (pending != null)
          DriverBanner(
            tone: DriverTone.wait,
            icon: Icons.pending_actions_rounded,
            title: pending!['purpose'] == 'cancellation_debt'
                ? 'Pago de deuda por confirmar'
                : 'Recarga por confirmar: '
                    '${m(pending!['amount'], pending!['currency_code'])}',
            text: 'Te avisaremos cuando el proveedor lo confirme.',
            action: 'Revisar pago',
            onAction: () => onPending(pending!),
          ),
        if (topups.isNotEmpty)
          DriverBanner(
            tone: DriverTone.wait,
            icon: Icons.schedule_rounded,
            title: 'Recarga pendiente: '
                '${m(topups.first['amount'], topups.first['currency'])}',
            text: 'Te avisaremos cuando sea aprobada.',
          ),
        if (debt > 0)
          DriverBanner(
            tone: DriverTone.bad,
            icon: Icons.error_outline_rounded,
            title: 'Deuda por cancelación: ${m(debt, zoneCurrency)}',
            text: 'Págala con $provider para volver a usar Express.'
                '${production ? '' : testNote}',
            action: production ? 'Pagar deuda' : 'Simular pago',
            onAction: onPayDebt,
          ),
        if (adjustment > 0)
          DriverBanner(
            tone: DriverTone.bad,
            icon: Icons.error_outline_rounded,
            title: 'Ajuste pendiente: ${m(adjustment, zoneCurrency)}',
            text: 'No podrás conectarte ni aceptar trabajos hasta completar '
                'el pago.${reasons.isEmpty ? '' : ' Motivo: ${reasons.join('; ')}.'}'
                '${production ? '' : testNote}',
            action: production ? 'Pagar ajuste' : 'Simular pago',
            onAction: () => onPayAdjustment(adjustment),
          ),
        if (withdrawals && balance > 0) ...[
          DriverTiles([
            ('Puedes retirar', m(w['retirable'], w['currency'])),
            ('Solo para usar en la app', m(w['non_retirable'], w['currency'])),
          ]),
          DriverText(data.zoneExtras == null
              ? 'Puedes retirar lo que Express te pagó por cupones y viajes '
                  'gratis. Tus recargas y bonos se usan dentro de la app.'
              : 'Los adicionales por zona, las recargas y los bonos no se '
                  'retiran: úsalos en tu suscripción, comisiones y compras en '
                  'Express.'),
        ],
        if (withdrawals && reserved > 0)
          DriverBanner(
            tone: DriverTone.wait,
            icon: Icons.schedule_rounded,
            title: 'Retiro en revisión: ${m(reserved, w['currency'])}',
            text: 'Ya está descontado de tu saldo disponible. Te avisaremos '
                'cuando esté pagado.',
          ),
        if (data.movements.isNotEmpty)
          DriverTiles([
            ('Ingresos', m(earnings)),
            ('Comisiones', m(commissions)),
          ]),
        if (subShown)
          DriverSheetCard(children: [
            DriverRow(
              icon: Icons.workspace_premium_rounded,
              title: plan ? 'Plan' : 'Suscripción',
              subtitle: !subActive
                  ? 'Ver opciones'
                  : [
                      sub['plan_name']?.toString() ?? 'Plan activo',
                      if (expires != null)
                        'vence el ${two(expires.day)}/${two(expires.month)}',
                    ].join(' · '),
              chip: subActive ? (plan ? 'Activo' : 'Activa') : null,
              chipTone: DriverTone.ok,
              chevron: true,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const DriverSubscriptionPage()),
              ).then((_) => onRefresh()),
            ),
          ]),
        if (data.zoneExtras case final extras?) ...[
          const DriverHeading('Adicionales'),
          DriverTiles([
            ('Hoy', m(extras.today, extras.currency)),
            ('Esta semana', m(extras.week, extras.currency)),
          ]),
        ],
        const DriverHeading('Movimientos'),
        if (data.movements.isEmpty)
          const DriverBadgeMessage(
            icon: Icons.receipt_long_rounded,
            title: 'Sin movimientos todavía',
            text: 'Aquí aparecerán ingresos, pagos, comisiones y ajustes de '
                'tu billetera.',
          )
        else
          DriverSheetCard(children: [
            for (final row in data.movements)
              Builder(builder: (context) {
                final t = driverMovementText(row,
                    plan: plan, workModes: data.workModes);
                final amount = _money(row['amount']);
                final zone = '${row['reference']}'
                    .startsWith(_zoneExtraReference);
                final when = driverHistoryWhen(_hDate(row['created_at']), now);
                return DriverRow(
                  icon: t.icon,
                  tone: amount > 0 ? DriverTone.ok : DriverTone.off,
                  title: t.label,
                  subtitle:
                      zone && t.note != null ? '$when · ${t.note}' : when,
                  subtitle2: zone ? null : t.note,
                  value: '${amount > 0 ? '+ ' : ''}${m(amount)}',
                  valueGreen: amount > 0,
                );
              }),
          ]),
        if (history.isNotEmpty) ...[
          const DriverHeading('Retiros'),
          DriverSheetCard(children: [
            for (final h in history.take(5))
              Builder(builder: (context) {
                final (label, tone) = switch (h['status']?.toString()) {
                  'paid' => ('Pagado', DriverTone.ok),
                  'rejected' => ('Rechazado', DriverTone.bad),
                  _ => ('Pendiente', DriverTone.wait),
                };
                final note = h['resolution_note']?.toString().trim() ?? '';
                return DriverRow(
                  icon: h['method'] == 'qr'
                      ? Icons.qr_code_2_rounded
                      : Icons.account_balance_rounded,
                  title: 'Retiro ${m(h['amount'], w['currency'])}',
                  subtitle: driverHistoryWhen(_hDate(h['created_at']), now),
                  subtitle2:
                      h['status'] == 'rejected' && note.isNotEmpty ? note : null,
                  chip: label,
                  chipTone: tone,
                );
              }),
          ]),
        ],
      ],
    );
  }
}

/// Mínimo y máximo por recarga. El servidor aplica los mismos.
(int, int) driverTopupLimits(String currency) =>
    expressCurrencyCode(currency) == 'CLP' ? (1000, 100000) : (1, 5000);

/// Hoja «Recargar billetera». Devuelve el monto dentro de [driverTopupLimits].
class DriverTopupForm extends StatefulWidget {
  final String currency;
  const DriverTopupForm({super.key, required this.currency});

  @override
  State<DriverTopupForm> createState() => _DriverTopupFormState();
}

class _DriverTopupFormState extends State<DriverTopupForm> {
  final _amount = TextEditingController();

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  bool get _clp => expressCurrencyCode(widget.currency) == 'CLP';

  num? get _value {
    var text = _amount.text.trim().replaceAll(' ', '');
    // En pesos el punto separa miles; en bolivianos, decimales.
    text = _clp
        ? text.replaceAll(RegExp(r'[.,]'), '')
        : text.replaceAll(',', '.');
    return num.tryParse(text);
  }

  @override
  Widget build(BuildContext context) {
    final value = _value;
    final (min, max) = driverTopupLimits(widget.currency);
    final valid = value != null && value >= min && value <= max;
    final quick = _clp ? const [5000, 10000, 20000] : const [20, 50, 100];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const DriverSheetTitle('Recargar billetera'),
        DriverField(
          controller: _amount,
          label: 'Monto',
          amount: true,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 12),
        DriverSegments<int>(
          options: [
            for (final q in quick) (q, driverMoney(q, widget.currency)),
          ],
          value: value is int ? value : null,
          onChanged: (q) => setState(() => _amount.text = '$q'),
        ),
        const SizedBox(height: 12),
        DriverText(value != null && value > max
            ? 'El máximo por recarga es ${driverMoney(max, widget.currency)}.'
            : _clp && value != null && value < min
            ? 'El mínimo por recarga es ${driverMoney(min, widget.currency)}.'
            : 'Ingresa el monto que deseas agregar a tu billetera.'),
        const SizedBox(height: 14),
        DriverSheetButton(
          label: 'Continuar al pago',
          onPressed: valid ? () => Navigator.pop(context, value) : null,
        ),
      ],
    );
  }
}
