import 'package:flutter/material.dart';

import 'design/express_skeleton.dart';
import 'design/express_tokens.dart';
import 'restaurant_ui.dart';
import 'restaurant_web_tools.dart';
import 'shipping_controller.dart';
import 'shipping_data.dart';
import 'shipping_widgets.dart';

/// «Reportes» de envíos (J17).
class ShippingReportsPage extends StatefulWidget {
  const ShippingReportsPage({super.key, required this.controller});
  final ShippingController controller;

  @override
  State<ShippingReportsPage> createState() => _ShippingReportsPageState();
}

class _ShippingReportsPageState extends State<ShippingReportsPage> {
  int _days = 30;
  Map<String, dynamic>? _data;
  String? _error;
  bool _exporting = false;
  int _generation = 0;

  ShippingController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _load();
  }

  (String, String) get _period {
    final to = _c.deps.now();
    return (shipIsoDay(to.subtract(Duration(days: _days - 1))), shipIsoDay(to));
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _data = null;
      _error = null;
    });
    try {
      final (from, to) = _period;
      final d = await _c.repo.report(from, to);
      if (mounted && generation == _generation) setState(() => _data = d);
    } catch (e) {
      if (mounted && generation == _generation) setState(() => _error = shippingError(e));
    }
  }

  Future<void> _export() async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final (from, to) = _period;
      final rows = <Map<String, dynamic>>[];
      String? before;
      // De a 200 hasta traer todo el periodo.
      for (var page = 0; page < 50; page++) {
        final r = await _c.repo.shipments(from: from, to: to, limit: 200, before: before);
        rows.addAll(r.items);
        if (!r.hasMore || r.items.isEmpty) break;
        before = '${r.items.last['created_at']}';
      }
      if (!mounted) return;
      if (rows.isEmpty) {
        shipSnack(context, 'No hay envíos en el periodo.');
        return;
      }
      restaurantDownloadText('reporte-envios-$to.csv', shipmentsCsv(rows));
      shipSnack(context, 'Reporte descargado.');
    } catch (e) {
      if (mounted) shipSnack(context, shippingError(e));
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = _data;
    if (d == null) {
      return _error == null
          ? const ExpressSkeleton(ExpressSkeletonKind.cards)
          : ShipRetry(message: _error!, onRetry: _load);
    }
    final wide = shipWide(context);
    final t = shipMap(d['totals']);
    final currency = '${d['currency'] ?? _c.currency}';
    final avg = shipNum(t['avg_delivery_minutes']);
    final stats = [
      RStat(
          label: 'Envíos',
          value: '${t['shipments'] ?? 0}',
          icon: Icons.shopping_bag_outlined,
          color: RUi.blue),
      RStat(
          label: 'Entregados',
          value: '${t['delivered'] ?? 0}',
          icon: Icons.check_circle_outline,
          color: RUi.green),
      RStat(
          label: 'Cancelados',
          value: '${t['cancelled'] ?? 0}',
          icon: Icons.block_rounded,
          color: RUi.red),
      RStat(
          label: wide ? 'Gasto en envíos' : 'Gasto',
          value: shipMoney(t['spend'], currency),
          icon: Icons.payments_outlined,
          color: RUi.purple),
      RStat(
          label: wide ? 'Tiempo promedio de entrega' : 'Promedio',
          value: avg == null ? '—' : '${avg.round()} min',
          icon: Icons.schedule_rounded,
          color: RUi.amber),
      RStat(
          label: 'Completados',
          value: '${(shipNum(t['completed_pct']) ?? 0).round()}%',
          icon: Icons.task_alt_rounded,
          color: RUi.green),
    ];
    final cols = wide ? 3 : 2;
    return RPage(maxWidth: 1100, children: [
      RSectionTitle('Reportes',
          sub: 'Envíos de tu empresa.',
          trailing: OutlinedButton.icon(
              onPressed: _exporting ? null : _export,
              icon: const Icon(Icons.download_outlined),
              label: const Text('Exportar CSV'))),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final days in [7, 30, 90])
          RFilterPill('$days días', selected: _days == days, onTap: () {
            _days = days;
            _load();
          }),
      ]),
      const SizedBox(height: 14),
      LayoutBuilder(builder: (context, c) {
        final w = (c.maxWidth - 12 * (cols - 1)) / cols;
        return Wrap(spacing: 12, runSpacing: 12, children: [
          for (final s in stats) SizedBox(width: w, child: s),
        ]);
      }),
      const SizedBox(height: 14),
      _chart(shipList(d['series'])),
    ]);
  }

  Widget _chart(List<Map<String, dynamic>> series) {
    final values = [for (final s in series) shipNum(s['shipments']) ?? 0];
    final best = values.fold<double>(0, (a, b) => b > a ? b : a);
    String day(int i) {
      final m = RegExp(r'^\d{4}-(\d{2})-(\d{2})').firstMatch('${series[i]['day']}');
      return m == null ? '' : '${m.group(2)}/${m.group(1)}';
    }

    return RCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        RSectionTitle('Envíos por día', sub: 'Últimos $_days días'),
        if (best <= 0)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(
                child: Text('No hay datos para el periodo seleccionado.', style: shipMuted)),
          )
        else ...[
          AspectRatio(
              aspectRatio: 612 / 180,
              child: CustomPaint(size: Size.infinite, painter: _ChartPainter(values))),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (final i in {0, values.length ~/ 2, values.length - 1})
              Text(day(i),
                  style: const TextStyle(fontSize: 12, color: ExpressColors.textFaint)),
          ]),
          const SizedBox(height: 8),
          Text('Mejor día: ${best.round()} envío${best.round() == 1 ? '' : 's'}',
              style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: ExpressColors.textSoft)),
        ],
      ]),
    );
  }
}

/// Archivo que se descarga en «Exportar CSV».
String shipmentsCsv(List<Map<String, dynamic>> rows) {
  String esc(Object? v) {
    var t = '${v ?? ''}';
    // Una hoja de cálculo no debe leer como fórmula lo que escribió una persona.
    if (RegExp(r'^[=+\-@]').hasMatch(t) && num.tryParse(t) == null) t = "'$t";
    return '"${t.replaceAll('"', '""')}"';
  }

  final b = StringBuffer(
      'Envío,Fecha,Estado,Destinatario,Teléfono,Dirección,Quién paga,Costo del envío,Valor del paquete\n');
  for (final r in rows) {
    b.writeln([
      esc(r['code']),
      esc(shipTime(r['created_at'])?.toString().split('.').first),
      esc(shipmentStage(r).label),
      esc(r['recipient_name']),
      esc(r['recipient_phone']),
      esc(r['dest_address']),
      esc(r['payer'] == 'recipient' ? 'El destinatario' : 'La empresa'),
      esc(r['fee']),
      esc(r['package_value']),
    ].join(','));
  }
  return b.toString();
}

/// La misma línea de la maqueta: máximo en 20 y cero en 170 de un dibujo de 612 × 180.
class _ChartPainter extends CustomPainter {
  _ChartPainter(this.values);
  final List<double> values;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 612;
    final left = 6 * k, width = size.width - 12 * k;
    final base = 170 * k, h = 150 * k;
    final grid = Paint()
      ..color = ExpressColors.border
      ..strokeWidth = 1;
    for (var i = 0; i <= 3; i++) {
      final y = base - h * i / 3;
      canvas.drawLine(Offset(left, y), Offset(left + width, y), grid);
    }
    final max = values.fold<double>(0, (a, b) => b > a ? b : a);
    final n = values.length;
    Offset pt(int i) => Offset(n == 1 ? size.width / 2 : left + width * i / (n - 1),
        base - (max <= 0 ? 0 : h * values[i] / max));
    final line = Path()..moveTo(pt(0).dx, pt(0).dy);
    for (var i = 1; i < n; i++) {
      line.lineTo(pt(i).dx, pt(i).dy);
    }
    final fill = Path.from(line)
      ..lineTo(pt(n - 1).dx, base)
      ..lineTo(pt(0).dx, base)
      ..close();
    canvas.drawPath(fill, Paint()..color = RUi.blue.withValues(alpha: .13));
    canvas.drawPath(
        line,
        Paint()
          ..color = RUi.blue
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3 * k
          ..strokeJoin = StrokeJoin.round);
    if (n <= 31) {
      for (var i = 0; i < n; i++) {
        canvas.drawCircle(pt(i), 4.75 * k, Paint()..color = Colors.white);
        canvas.drawCircle(pt(i), 3.25 * k, Paint()..color = RUi.blue);
      }
    }
  }

  @override
  bool shouldRepaint(_ChartPainter old) => old.values != values;
}
