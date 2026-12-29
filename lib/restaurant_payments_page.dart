import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'design/express_skeleton.dart';
import 'core/runtime_channel.dart';
import 'design/express_tokens.dart';
import 'restaurant_ui.dart';
import 'services/express_service.dart';

/// Sección «Pagos» del portal: métodos de pago del local, cuentas bancarias y
/// mensajes rápidos para el chat. Solo se muestra con el interruptor
/// `marketplace_merchant_payments_enabled` encendido. Owner/manager editan;
/// el resto ve en solo lectura.
class RestaurantPaymentsPage extends StatefulWidget {
  const RestaurantPaymentsPage({
    super.key,
    required this.merchantId,
    this.service,
    this.debugData,
    this.debugMpStatus,
  });

  final String merchantId;
  final ExpressService? service;

  /// Solo para capturas/pruebas sin red: respuesta de `marketplace_merchant_payments_get`.
  final Map<String, dynamic>? debugData;

  /// Solo para capturas/pruebas sin red: respuesta de `marketplace_merchant_mp_status`.
  final Map<String, dynamic>? debugMpStatus;

  @override
  State<RestaurantPaymentsPage> createState() => _RestaurantPaymentsPageState();
}

class _RestaurantPaymentsPageState extends State<RestaurantPaymentsPage>
    with WidgetsBindingObserver {
  late final ExpressService _service = widget.service ?? ExpressService();
  Map<String, dynamic>? _data;
  String? _error;
  bool _saving = false;
  Map<String, dynamic> _mp = const {};
  final TextEditingController _mpToken = TextEditingController();
  bool _mpChanging = false;

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _mpToken.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.debugMpStatus != null) _mp = widget.debugMpStatus!;
    if (widget.debugData != null) {
      _data = widget.debugData;
    } else {
      _load();
    }
  }

  // Al volver de autorizar en Mercado Pago se muestra la cuenta conectada.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.debugData == null && !_saving) {
      _load();
    }
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await _service.marketplaceMerchantPaymentsGet(widget.merchantId);
      if (!mounted) return;
      if (d['feature_enabled'] != true) {
        setState(() => _error = 'Esta función aún no está disponible para tu local.');
        return;
      }
      final mp = await _service.marketplaceMerchantMpStatus(widget.merchantId);
      if (!mounted) return;
      setState(() {
        _data = d;
        _mp = mp;
      });
    } catch (e) {
      if (mounted) setState(() => _error = _err(e));
    }
  }

  String _err(Object e) => ExpressRuntimeChannel.userSafeError(e,
      fallback: 'No se pudo completar la acción. Intenta de nuevo.');

  void _snack(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Map<String, dynamic> _map(String k) {
    final v = _data?[k];
    return v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  }

  List<Map<String, dynamic>> _list(String k) {
    final v = _data?[k];
    return v is List
        ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList()
        : <Map<String, dynamic>>[];
  }

  bool get _mpOn => _mp['available'] == true && _mp['connected'] == true;

  bool get _canEdit {
    final role = _data?['role']?.toString();
    return role == 'owner' || role == 'manager';
  }

  Future<void> _run(Future<void> Function() action, {String? ok}) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await action();
      if (widget.debugData == null) await _load();
      if (ok != null) _snack(ok);
    } catch (e) {
      _snack(_err(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _setMethods({bool? cash, bool? transfer}) {
    final s = _map('settings');
    final nextCash = cash ?? s['cash_enabled'] == true;
    final nextTransfer = transfer ?? s['transfer_enabled'] != false;
    // Con Mercado Pago conectado el local puede cobrar solo con tarjeta.
    if (!nextCash && !nextTransfer && !_mpOn) {
      _snack('Deja al menos un método de pago activo.');
      return Future.value();
    }
    return _run(
        () => _service.marketplaceMerchantPaymentsSet(
            merchantId: widget.merchantId,
            cashEnabled: nextCash,
            transferEnabled: nextTransfer),
        ok: 'Métodos de pago guardados.');
  }

  // ───────────── Cuentas bancarias ─────────────

  Future<void> _editAccount([Map<String, dynamic>? a]) async {
    final label = TextEditingController(text: a?['label']?.toString() ?? '');
    final bank = TextEditingController(text: a?['bank_name']?.toString() ?? '');
    final type = TextEditingController(text: a?['account_type']?.toString() ?? '');
    final number = TextEditingController(text: a?['account_number']?.toString() ?? '');
    final holder = TextEditingController(text: a?['holder_name']?.toString() ?? '');
    final taxId = TextEditingController(text: a?['holder_tax_id']?.toString() ?? '');
    final email = TextEditingController(text: a?['email']?.toString() ?? '');
    var active = a?['active'] != false;
    final formKey = GlobalKey<FormState>();

    Widget field(String l, TextEditingController c,
            {bool required = false, int max = 80, TextInputType? kb}) =>
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: TextFormField(
            controller: c,
            maxLength: max,
            keyboardType: kb,
            decoration: InputDecoration(labelText: l, counterText: ''),
            validator: required
                ? (v) => (v ?? '').trim().isEmpty ? 'Campo obligatorio' : null
                : null,
          ),
        );

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          title: Text(a == null ? 'Agregar cuenta' : 'Editar cuenta'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  field('Nombre (ej. BancoEstado)', label, required: true, max: 40),
                  field('Banco', bank),
                  field('Tipo de cuenta (ej. Vista, Corriente)', type, max: 40),
                  field('N.º de cuenta', number,
                      required: true, max: 60, kb: TextInputType.text),
                  field('Titular', holder, max: 120),
                  field('RUT / NIT del titular', taxId, max: 30),
                  field('Correo', email, max: 120, kb: TextInputType.emailAddress),
                  Row(children: [
                    const Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Activa'),
                        Text('Solo las activas se pueden enviar en el chat.',
                            style: TextStyle(fontSize: 13, color: ExpressColors.textMuted)),
                      ]),
                    ),
                    const SizedBox(width: 12),
                    RSwitch(value: active, onChanged: (v) => setD(() => active = v)),
                  ]),
                ]),
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar')),
            FilledButton(
                onPressed: () {
                  if (formKey.currentState?.validate() ?? false) {
                    Navigator.pop(ctx, true);
                  }
                },
                child: const Text('Guardar')),
          ],
        ),
      ),
    );
    final values = ok == true
        ? (
            label.text.trim(),
            bank.text.trim(),
            type.text.trim(),
            number.text.trim(),
            holder.text.trim(),
            taxId.text.trim(),
            email.text.trim()
          )
        : null;
    for (final c in [label, bank, type, number, holder, taxId, email]) {
      c.dispose();
    }
    if (values == null) return;
    await _run(
        () => _service.marketplaceMerchantBankAccountUpsert(
              merchantId: widget.merchantId,
              accountId: a?['id']?.toString(),
              label: values.$1,
              bankName: values.$2,
              accountType: values.$3,
              accountNumber: values.$4,
              holderName: values.$5,
              holderTaxId: values.$6,
              email: values.$7,
              active: active,
            ),
        ok: 'Cuenta guardada.');
  }

  Future<bool> _confirm(String title, String text) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Eliminar')),
        ],
      ),
    );
    return r == true;
  }

  Future<void> _deleteAccount(Map<String, dynamic> a) async {
    if (!await _confirm('Eliminar cuenta', '¿Eliminar «${a['label']}»?')) return;
    await _run(
        () => _service.marketplaceMerchantBankAccountDelete(
            widget.merchantId, a['id'].toString()),
        ok: 'Cuenta eliminada.');
  }

  // ───────────── Mensajes rápidos ─────────────

  Future<void> _editReply([Map<String, dynamic>? r]) async {
    final c = TextEditingController(text: r?['body']?.toString() ?? '');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(r == null ? 'Nuevo mensaje rápido' : 'Editar mensaje rápido'),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: c,
            maxLength: 500,
            maxLines: 5,
            minLines: 3,
            decoration: const InputDecoration(
                counterText: '',
                hintText: 'Ej. Recibimos tu comprobante, lo revisamos en un momento.'),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Guardar')),
        ],
      ),
    );
    final body = c.text.trim();
    c.dispose();
    if (ok != true) return;
    if (body.isEmpty) {
      _snack('Escribe el mensaje.');
      return;
    }
    await _run(
        () => _service.marketplaceMerchantQuickReplyUpsert(
            merchantId: widget.merchantId,
            replyId: r?['id']?.toString(),
            body: body),
        ok: 'Mensaje guardado.');
  }

  Future<void> _deleteReply(Map<String, dynamic> r) async {
    if (!await _confirm('Eliminar mensaje', '¿Eliminar este mensaje rápido?')) return;
    await _run(
        () => _service.marketplaceMerchantQuickReplyDelete(
            widget.merchantId, r['id'].toString()),
        ok: 'Mensaje eliminado.');
  }

  // ───────────── UI ─────────────

  @override
  Widget build(BuildContext context) {
    if (_data == null) {
      if (_error == null) return const ExpressSkeleton(ExpressSkeletonKind.wallet);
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
    final settings = _map('settings');
    final zone = _map('zone');
    final cashZone = zone['cash_enabled'] == true;
    final transferZone = zone['transfer_enabled'] == true;
    final cashOn = cashZone && settings['cash_enabled'] == true;
    final transferOn = transferZone && settings['transfer_enabled'] != false;
    // El servidor oculta Transferencia al cliente si el local no tiene cuenta.
    final missingAccount = transferOn && _data?['transfer_missing_account'] == true;
    final accounts = _list('bank_accounts');
    final replies = _list('quick_replies');

    return RPage(
      maxWidth: 820,
      onRefresh: widget.debugData == null ? _load : null,
      children: [
        const RSectionTitle('Pagos',
            sub: 'Cómo te pagan tus clientes y qué datos les envías.'),
        if (!_canEdit)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
              RChip('Solo lectura', icon: Icons.lock_outline_rounded),
              Text('Solo el dueño o el encargado puede editar.',
                  style: TextStyle(fontSize: 12.5, color: ExpressColors.textMuted)),
            ]),
          ),
        if (!cashOn && !_mpOn && (!transferOn || missingAccount))
          const RCard(
            color: Color(0xFFFEF3C7),
            margin: EdgeInsets.only(bottom: 12),
            child: Row(children: [
              Icon(Icons.warning_amber_rounded, color: RUi.amber),
              SizedBox(width: 10),
              Expanded(
                  child: Text(
                      'Ahora mismo tus clientes no tienen ningún método de pago disponible. '
                      'Revisa las opciones de abajo o consulta a soporte.',
                      style: TextStyle(fontWeight: FontWeight.w700))),
            ]),
          ),
        _methodsCard(settings, cashZone, transferZone, missingAccount),
        const SizedBox(height: 14),
        _accountsCard(accounts),
        const SizedBox(height: 14),
        _repliesCard(replies),
      ],
    );
  }

  Widget _methodsCard(Map<String, dynamic> settings, bool cashZone,
      bool transferZone, bool missingAccount) {
    final canToggle = _canEdit && !_saving;
    return RCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const RSectionTitle('Métodos de pago'),
        const Divider(height: 1),
        const SizedBox(height: 12),
        _method(
          icon: Icons.account_balance_outlined,
          title: 'Transferencia bancaria',
          sub: 'El cliente transfiere y te envía el comprobante por el chat.',
          value: transferZone && settings['transfer_enabled'] != false,
          blocked: !transferZone,
          onChanged: canToggle && transferZone
              ? (v) => _setMethods(transfer: v)
              : null,
        ),
        if (missingAccount)
          Container(
            key: const ValueKey('transfer_missing_account'),
            width: double.infinity,
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7), borderRadius: BorderRadius.circular(10)),
            child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.warning_amber_rounded, color: RUi.amber, size: 18),
              SizedBox(width: 8),
              Expanded(
                  child: Text(
                      'Tus clientes no ven Transferencia porque falta tu cuenta bancaria. '
                      'Agrégala abajo.',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700))),
            ]),
          ),
        const Divider(height: 25),
        _method(
          icon: Icons.payments_outlined,
          title: 'Efectivo',
          sub: 'Actívalo solo si aceptas efectivo. El repartidor te paga al retirar.',
          value: cashZone && settings['cash_enabled'] == true,
          blocked: !cashZone,
          onChanged:
              canToggle && cashZone ? (v) => _setMethods(cash: v) : null,
        ),
        if (_mp['available'] == true) ...[
          const Divider(height: 25),
          _mpSection(),
        ],
      ]),
    );
  }

  // ───────────── Mercado Pago del local ─────────────

  Future<void> _mpConnect() async {
    final token = _mpToken.text.trim();
    if (token.isEmpty) {
      _snack('Pega el Access Token de tu cuenta de Mercado Pago.');
      return;
    }
    await _run(() async {
      await _service.marketplaceMerchantMpConnect(widget.merchantId, token);
      _mpToken.clear();
      _mpChanging = false;
    }, ok: 'Mercado Pago conectado.');
  }

  Future<void> _mpAuthorize() async {
    await _run(() async {
      final url = Uri.tryParse(
          await _service.marketplaceMerchantMpAuthorizeUrl(widget.merchantId));
      if (url == null || url.scheme != 'https' ||
          !await launchUrl(url,
              mode: LaunchMode.externalApplication, webOnlyWindowName: '_self')) {
        _snack('No se pudo abrir Mercado Pago. Intenta de nuevo.');
      }
    });
  }

  Future<void> _mpDisconnect() async {
    final s = _map('settings');
    final only = s['cash_enabled'] != true && s['transfer_enabled'] == false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Desconectar Mercado Pago'),
        content: Text(only
            ? 'Es tu único método de pago: sin él tus clientes no podrán pedir hasta que '
                'actives efectivo o transferencia. ¿Desconectar?'
            : 'Tus clientes dejarán de poder pagarte con Mercado Pago. ¿Desconectar?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancelar')),
          FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Desconectar')),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      await _service.marketplaceMerchantMpDisconnect(widget.merchantId);
      _mpChanging = false;
    }, ok: 'Mercado Pago desconectado.');
  }

  Widget _mpSection() {
    final connected = _mp['connected'] == true;
    final nickname = _mp['nickname']?.toString() ?? '';
    final last4 = _mp['last4']?.toString() ?? '';
    // Con la aplicación Express Marketplace lista, se autoriza en vez de pegar una clave.
    final oauth = _mp['oauth_available'] == true;
    final authorized = connected && _mp['connection_type'] == 'oauth';
    final showForm = !oauth && _canEdit && (!connected || _mpChanging);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
              color: ExpressColors.blueInk,
              borderRadius: BorderRadius.circular(10)),
          child: const Icon(Icons.credit_card_rounded, color: RUi.blue, size: 19),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Mercado Pago',
                style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(
              authorized
                  ? 'Cuenta conectada${nickname.isEmpty ? '' : ' · $nickname'} · Express aparta su parte en cada cobro.'
                  : connected
                      ? 'Cuenta conectada · ****$last4${nickname.isEmpty ? '' : ' · $nickname'}'
                      : oauth
                          ? 'Autoriza en Mercado Pago: recibes tus ventas y Express aparta su parte en el mismo cobro.'
                          : 'Cobra con tu propia cuenta: el cliente te paga directo a ti.',
              style: const TextStyle(
                  fontSize: 13, color: ExpressColors.textMuted),
            ),
          ]),
        ),
        if (connected) const RChip('Conectada', color: RUi.green, icon: Icons.check_circle_outline_rounded),
      ]),
      if (connected && _canEdit && !_mpChanging)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Wrap(spacing: 8, children: [
            if (oauth && !authorized)
              FilledButton(
                  onPressed: _saving ? null : _mpAuthorize,
                  child: const Text('Conectar con Mercado Pago')),
            if (!oauth)
              OutlinedButton(
                  onPressed: _saving ? null : () => setState(() => _mpChanging = true),
                  child: const Text('Cambiar clave')),
            OutlinedButton(
                onPressed: _saving ? null : _mpDisconnect,
                child: const Text('Desconectar')),
          ]),
        ),
      if (oauth && !connected && _canEdit)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: FilledButton(
              key: const ValueKey('mp-authorize'),
              onPressed: _saving ? null : _mpAuthorize,
              child: const Text('Conectar con Mercado Pago')),
        ),
      if (showForm)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              controller: _mpToken,
              obscureText: true,
              enableSuggestions: false,
              autocorrect: false,
              decoration: const InputDecoration(
                  labelText: 'Access Token de Mercado Pago',
                  helperText: 'Lo encuentras en Mercado Pago > Tus integraciones. No se vuelve a mostrar.'),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 8, children: [
              FilledButton(
                  onPressed: _saving ? null : _mpConnect,
                  child: const Text('Conectar con Mercado Pago')),
              if (connected)
                TextButton(
                    onPressed: _saving
                        ? null
                        : () => setState(() {
                              _mpChanging = false;
                              _mpToken.clear();
                            }),
                    child: const Text('Cancelar')),
            ]),
          ]),
        ),
    ]);
  }

  Widget _method({
    required IconData icon,
    required String title,
    required String sub,
    required bool value,
    required ValueChanged<bool>? onChanged,
    bool blocked = false,
    Widget? chip,
  }) {
    return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
      Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
            color: ExpressColors.blueInk, borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, color: RUi.blue, size: 19),
      ),
      const SizedBox(width: 12),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title,
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 2),
          Text(sub,
              style: const TextStyle(fontSize: 13, color: ExpressColors.textMuted)),
          if (blocked || chip != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: blocked
                    ? const RChip('No disponible en tu zona',
                        color: RUi.red, icon: Icons.block_rounded)
                    : chip,
              ),
            ),
        ]),
      ),
      const SizedBox(width: 12),
      RSwitch(value: value, onChanged: onChanged),
    ]);
  }

  Widget _accountsCard(List<Map<String, dynamic>> accounts) {
    return RCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        RSectionTitle('Cuentas bancarias',
            sub: 'Las envías al cliente con un toque desde el chat del pedido.',
            trailing: _canEdit
                ? FilledButton.icon(
                    onPressed: _saving ? null : () => _editAccount(),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Agregar'))
                : null),
        if (accounts.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Aún no tienes cuentas guardadas.',
                style: TextStyle(color: ExpressColors.textMuted)),
          ),
        for (final a in accounts)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ExpressColors.raised,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Flexible(
                      child: Text(a['label']?.toString() ?? '',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 8),
                    if (a['active'] == false)
                      const RChip('Inactiva', color: RUi.amber),
                  ]),
                  const SizedBox(height: 2),
                  Text(
                    [
                      a['account_type'],
                      a['account_number'],
                      a['holder_name'],
                    ].where((e) => e != null && e.toString().isNotEmpty).join(' · '),
                    style: const TextStyle(
                        fontSize: 13, color: ExpressColors.textMuted),
                  ),
                ]),
              ),
              if (_canEdit) ...[
                IconButton(
                    tooltip: 'Editar',
                    onPressed: _saving ? null : () => _editAccount(a),
                    icon: const Icon(Icons.edit_outlined)),
                IconButton(
                    tooltip: 'Eliminar',
                    onPressed: _saving ? null : () => _deleteAccount(a),
                    icon: const Icon(Icons.delete_outline_rounded, color: RUi.red)),
              ],
            ]),
          ),
      ]),
    );
  }

  Widget _repliesCard(List<Map<String, dynamic>> replies) {
    return RCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        RSectionTitle('Mensajes rápidos',
            sub: 'Respuestas frecuentes para el chat con tus clientes.',
            trailing: _canEdit
                ? FilledButton.icon(
                    onPressed: _saving ? null : () => _editReply(),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Agregar'))
                : null),
        if (replies.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 8),
            child: Text('Aún no tienes mensajes rápidos.',
                style: TextStyle(color: ExpressColors.textMuted)),
          ),
        for (final r in replies)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
            decoration: BoxDecoration(
              color: ExpressColors.raised,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(children: [
              Expanded(child: Text(r['body']?.toString() ?? '')),
              if (_canEdit) ...[
                IconButton(
                    tooltip: 'Editar',
                    onPressed: _saving ? null : () => _editReply(r),
                    icon: const Icon(Icons.edit_outlined)),
                IconButton(
                    tooltip: 'Eliminar',
                    onPressed: _saving ? null : () => _deleteReply(r),
                    icon: const Icon(Icons.delete_outline_rounded, color: RUi.red)),
              ],
            ]),
          ),
      ]),
    );
  }
}
