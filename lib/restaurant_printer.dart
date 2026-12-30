import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'design/express_tokens.dart';
import 'restaurant_print_link.dart';
import 'restaurant_receipt.dart';
import 'restaurant_ui.dart';
import 'restaurant_web_tools.dart';

/// Qué hacer con la boleta cuando entra un pedido.
enum PrintMode {
  auto('Automática', 'Sale sola por la impresora cuando entra el pedido.'),
  ask('Preguntar', 'Llega el pedido y te pregunta si quieres imprimirla.'),
  off('No imprimir', 'Solo suena el aviso. La imprimes desde el pedido.');

  const PrintMode(this.label, this.help);
  final String label;
  final String help;
}

/// Configuración de este equipo: cada computador o teléfono tiene su impresora.
class RestaurantPrinter extends ChangeNotifier {
  RestaurantPrinter._();
  static final instance = RestaurantPrinter._();

  PrintMode mode = PrintMode.ask;
  int paperMm = 80;
  bool accents = true;
  PrinterTarget? target;
  Future<void> _queue = Future.value();

  Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final saved = p.getString('restaurant_print_mode');
      // Antes solo había encendido/apagado: se respeta lo que cada local ya eligió.
      mode = PrintMode.values.where((m) => m.name == saved).firstOrNull ??
          switch (p.getBool('restaurant_autoprint')) {
            true => PrintMode.auto,
            false => PrintMode.off,
            null => PrintMode.ask,
          };
      paperMm = p.getInt('restaurant_print_paper') == 58 ? 58 : 80;
      accents = p.getBool('restaurant_print_accents') ?? true;
      final t = p.getString('restaurant_print_target');
      target = t == null ? null : PrinterTarget.fromJson(jsonDecode(t));
      notifyListeners();
    } catch (_) {}
  }

  Future<void> update({PrintMode? mode, int? paperMm, bool? accents, PrinterTarget? target, bool forget = false}) async {
    this.mode = mode ?? this.mode;
    this.paperMm = paperMm ?? this.paperMm;
    this.accents = accents ?? this.accents;
    this.target = forget ? null : target ?? this.target;
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString('restaurant_print_mode', this.mode.name);
      await p.setInt('restaurant_print_paper', this.paperMm);
      await p.setBool('restaurant_print_accents', this.accents);
      final t = this.target;
      if (t == null) {
        await p.remove('restaurant_print_target');
      } else {
        await p.setString('restaurant_print_target', jsonEncode(t.toJson()));
      }
    } catch (_) {}
  }

  /// Imprime una o varias boletas, de a una tanda por vez.
  Future<void> print(List<List<ReceiptLine>> receipts) {
    final job = _queue.then((_) => _print(receipts));
    _queue = job.catchError((_) {});
    return job;
  }

  Future<void> _print(List<List<ReceiptLine>> receipts) async {
    if (receipts.isEmpty) return;
    if (kIsWeb) {
      restaurantPrintHtml(receiptHtml(receipts, paperMm: paperMm));
      return;
    }
    final t = target;
    if (t == null) throw const PrinterException('Primero elige tu impresora.');
    final bytes = BytesBuilder();
    for (final r in receipts) {
      bytes.add(receiptEscPos(r, paperMm: paperMm, accents: accents));
    }
    await RestaurantPrintLink.send(t, bytes.toBytes());
  }
}

/// Imprime y avisa solo si algo falla; sin impresora elegida abre la configuración.
Future<bool> printReceiptsWithNotice(
    BuildContext context, Future<List<List<ReceiptLine>>> Function() build,
    {String merchantName = ''}) async {
  final messenger = ScaffoldMessenger.of(context);
  final printer = RestaurantPrinter.instance;
  if (!kIsWeb && printer.target == null) {
    await showPrinterSettings(context, merchantName: merchantName);
    if (printer.target == null) return false;
  }
  try {
    await printer.print(await build());
    return true;
  } catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text(e is PrinterException
              ? e.message
              : 'No se pudo imprimir la boleta. Inténtalo desde el pedido.')));
    return false;
  }
}

/// Pregunta del modo «Preguntar».
Future<bool> askPrintReceipts(BuildContext context, List<String> codes) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(codes.length == 1 ? 'Pedido nuevo #${codes.first}' : '${codes.length} pedidos nuevos'),
        content: Text(codes.length == 1
            ? '¿Quieres imprimir la boleta?'
            : '¿Quieres imprimir las boletas de ${codes.map((c) => '#$c').join(', ')}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Ahora no')),
          FilledButton.icon(
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.print_outlined),
              label: const Text('Imprimir')),
        ],
      ),
    ) ??
    false;

/// Ventana «Impresión de boletas»: centrada en pantallas anchas, hoja en el teléfono.
Future<void> showPrinterSettings(BuildContext context, {String merchantName = ''}) {
  final panel = RestaurantPrinterSettings(merchantName: merchantName);
  if (MediaQuery.sizeOf(context).width >= 700) {
    return showDialog<void>(
      context: context,
      builder: (_) => Dialog(
        backgroundColor: ExpressColors.ground,
        clipBehavior: Clip.antiAlias,
        constraints: const BoxConstraints(minWidth: 280, maxWidth: 520),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 520), child: panel),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: ExpressColors.ground,
    clipBehavior: Clip.antiAlias,
    builder: (_) => panel,
  );
}

class RestaurantPrinterSettings extends StatefulWidget {
  const RestaurantPrinterSettings({super.key, this.merchantName = '', this.direct});
  final String merchantName;

  /// Solo para pruebas y capturas: fuerza la vista de la app o la de la web.
  final bool? direct;

  @override
  State<RestaurantPrinterSettings> createState() => _RestaurantPrinterSettingsState();
}

class _RestaurantPrinterSettingsState extends State<RestaurantPrinterSettings> {
  final _printer = RestaurantPrinter.instance;
  final _ip = TextEditingController();
  late PrinterKind _kind;
  List<PrinterTarget>? _found;
  bool _searching = false;
  bool _testing = false;
  String? _notice;
  bool _failed = false;

  bool get _direct => widget.direct ?? RestaurantPrintLink.direct;

  @override
  void initState() {
    super.initState();
    final saved = _printer.target?.kind;
    final kinds = RestaurantPrintLink.kinds;
    _kind = saved != null && kinds.contains(saved) ? saved : kinds.first;
    _printer.addListener(_changed);
  }

  @override
  void dispose() {
    _printer.removeListener(_changed);
    _ip.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _say(String text, {bool failed = false}) => setState(() {
        _notice = text;
        _failed = failed;
      });

  Future<void> _search() async {
    final kind = _kind;
    setState(() {
      _searching = true;
      _found = null;
      _notice = null;
    });
    try {
      final rows = await switch (kind) {
        PrinterKind.bluetooth => RestaurantPrintLink.bluetooth(),
        PrinterKind.network => RestaurantPrintLink.network(),
        PrinterKind.usb => RestaurantPrintLink.usb(),
      };
      if (mounted && kind == _kind) setState(() => _found = rows);
    } catch (e) {
      if (mounted) _say(e is PrinterException ? e.message : 'No se pudo buscar la impresora.', failed: true);
    } finally {
      if (mounted) setState(() => _searching = false);
    }
  }

  Future<void> _choose(PrinterTarget t) async {
    await _printer.update(target: t);
    if (mounted) _say('Impresora elegida: ${t.name}');
  }

  void _useIp() {
    final v = _ip.text.trim();
    if (!RegExp(r'^(\d{1,3}\.){3}\d{1,3}(:\d{1,5})?$').hasMatch(v)) {
      _say('Escribe la dirección que imprime tu impresora, por ejemplo 192.168.1.50.', failed: true);
      return;
    }
    _choose(PrinterTarget(PrinterKind.network, v, 'Impresora $v'));
  }

  Future<void> _test() async {
    setState(() => _testing = true);
    try {
      await _printer.print([buildTestReceipt(widget.merchantName)]);
      if (mounted) _say(_direct ? 'Prueba enviada a la impresora.' : 'Prueba enviada al navegador.');
    } catch (e) {
      if (mounted) _say(e is PrinterException ? e.message : 'No se pudo imprimir la prueba.', failed: true);
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(t, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: ExpressColors.text)),
      );

  Widget _option({required bool on, required String title, String? sub, IconData? icon, required VoidCallback onTap}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Semantics(
          selected: on,
          button: true,
          child: Material(
            color: on ? ExpressColors.blueInk : ExpressColors.surface,
            shape: RoundedRectangleBorder(
              side: BorderSide(color: on ? RUi.blue : ExpressColors.border, width: on ? 2 : 1),
              borderRadius: BorderRadius.circular(14),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(children: [
                  Icon(icon ?? (on ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded),
                      color: on ? RUi.blue : ExpressColors.textMuted),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                      if (sub != null)
                        Text(sub, style: const TextStyle(fontSize: 13, color: ExpressColors.textSoft)),
                    ]),
                  ),
                  if (icon != null && on) const Icon(Icons.check_circle_rounded, color: RUi.blue),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _chip(String label, bool on, VoidCallback onTap) => ChoiceChip(
        label: Text(label),
        selected: on,
        showCheckmark: false,
        selectedColor: RUi.blue,
        labelStyle: TextStyle(fontWeight: FontWeight.w700, color: on ? Colors.white : ExpressColors.text),
        onSelected: (_) => onTap(),
      );

  List<Widget> _connection() {
    final t = _printer.target;
    final found = _found;
    return [
      _title('Impresora'),
      if (t != null)
        Container(
          padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(color: ExpressColors.mintInk, borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            const Icon(Icons.print_rounded, color: RUi.green),
            const SizedBox(width: 10),
            Expanded(
                child: Text('${t.name}\n${t.kind.label}',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
            TextButton(onPressed: () => _printer.update(forget: true), child: const Text('Quitar')),
          ]),
        ),
      // Con una sola forma de conectar no hay nada que elegir.
      if (RestaurantPrintLink.kinds.length > 1) ...[
        Wrap(spacing: 8, runSpacing: 4, children: [
          for (final k in RestaurantPrintLink.kinds)
            _chip(k.label, _kind == k, () => setState(() {
                  _kind = k;
                  _found = null;
                  _notice = null;
                })),
        ]),
        const SizedBox(height: 8),
      ],
      Text(
          switch (_kind) {
            PrinterKind.bluetooth =>
              'Enciende la impresora y vincúlala una vez en los ajustes de Bluetooth del teléfono.',
            PrinterKind.network => 'La impresora y el teléfono deben estar en la misma red del local.',
            PrinterKind.usb => 'Conecta la impresora al teléfono o tablet con un adaptador USB.',
          },
          style: const TextStyle(fontSize: 13, color: ExpressColors.textSoft)),
      const SizedBox(height: 10),
      if (_kind == PrinterKind.network)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(children: [
            Expanded(
              child: TextField(
                controller: _ip,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(labelText: 'Dirección IP', hintText: '192.168.1.50'),
                onSubmitted: (_) => _useIp(),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(onPressed: _useIp, child: const Text('Usar')),
          ]),
        ),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(
          onPressed: _searching ? null : _search,
          icon: const Icon(Icons.search_rounded),
          label: Text(_searching ? 'Buscando…' : 'Buscar impresoras'),
        ),
        if (_kind == PrinterKind.bluetooth)
          OutlinedButton.icon(
            onPressed: RestaurantPrintLink.openBluetoothSettings,
            icon: const Icon(Icons.bluetooth_rounded),
            label: const Text('Vincular una nueva'),
          ),
      ]),
      if (found != null) ...[
        const SizedBox(height: 10),
        if (found.isEmpty)
          const Text('No apareció ninguna impresora.', style: TextStyle(fontWeight: FontWeight.w700))
        else
          for (final p in found)
            _option(
              on: t?.address == p.address && t?.kind == p.kind,
              icon: Icons.print_outlined,
              title: p.name,
              sub: p.name.contains(p.address) ? null : p.address,
              onTap: () => _choose(p),
            ),
      ],
    ];
  }

  Widget _browserHelp() => Container(
        margin: const EdgeInsets.only(top: 16),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: ExpressColors.blueInk, borderRadius: BorderRadius.circular(14)),
        child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Para que salga sin la ventana del navegador',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
          SizedBox(height: 6),
          Text(
              '1. Deja la impresora de boletas como predeterminada en el computador.\n'
              '2. Crea un acceso directo de Chrome y agrega al final del destino:',
              style: TextStyle(fontSize: 13.5, height: 1.4)),
          SizedBox(height: 6),
          SelectableText('--kiosk-printing https://expressviajes.online/restaurantes/',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          SizedBox(height: 6),
          Text('3. Cierra todas las ventanas de Chrome, ábrelo con ese acceso y prueba aquí.',
              style: TextStyle(fontSize: 13.5, height: 1.4)),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    final notice = _notice;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          const Expanded(
              child: Text('Impresión de boletas', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
          IconButton(
              tooltip: 'Cerrar', onPressed: () => Navigator.maybePop(context), icon: const Icon(Icons.close_rounded)),
        ]),
        const SizedBox(height: 10),
        for (final m in PrintMode.values)
          _option(
              on: _printer.mode == m, title: m.label, sub: m.help, onTap: () => _printer.update(mode: m)),
        const Text('Si el pago no es en efectivo, la boleta sale recién con el pago confirmado.',
            style: TextStyle(fontSize: 13, color: ExpressColors.textSoft)),
        if (_direct) ..._connection(),
        _title('Ancho del papel'),
        Wrap(spacing: 8, children: [
          for (final w in const [80, 58])
            _chip('$w mm', _printer.paperMm == w, () => _printer.update(paperMm: w)),
        ]),
        if (_direct) ...[
          const SizedBox(height: 12),
          InkWell(
            onTap: () => _printer.update(accents: !_printer.accents),
            child: Row(children: [
              const Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Imprimir tildes y eñes'),
                  Text('Apágalo si salen símbolos raros.',
                      style: TextStyle(fontSize: 13, color: ExpressColors.textMuted)),
                ]),
              ),
              const SizedBox(width: 12),
              RSwitch(value: _printer.accents, onChanged: (v) => _printer.update(accents: v)),
            ]),
          ),
        ],
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: _testing || (_direct && _printer.target == null) ? null : _test,
          icon: const Icon(Icons.receipt_long_outlined),
          label: Text(_testing ? 'Enviando…' : 'Imprimir una prueba'),
        ),
        if (notice != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(notice,
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w700, color: _failed ? RUi.red : RUi.green)),
          ),
        if (!_direct) _browserHelp(),
      ]),
    );
  }
}
