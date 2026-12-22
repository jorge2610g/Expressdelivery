import 'package:flutter/material.dart';

import 'championship_prize_format.dart';
import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'design/express_skeleton.dart';
import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';

int _integer(Object? v) =>
    v is num ? v.toInt() : int.tryParse(v?.toString() ?? '') ?? 0;

/// «Campeonato Express». Solo existe si el servidor confirma que hay uno activo
/// en la zona del conductor.
class DriverChampionshipPage extends StatefulWidget {
  /// Solo para pruebas: reemplazan las llamadas al servidor.
  final Future<Map<String, dynamic>> Function()? loader;
  final Future<void> Function()? accept;
  const DriverChampionshipPage({super.key, this.loader, this.accept});

  @override
  State<DriverChampionshipPage> createState() => _DriverChampionshipPageState();
}

class _DriverChampionshipPageState extends State<DriverChampionshipPage> {
  late Future<Map<String, dynamic>> _future = _load();
  bool _checked = false;
  bool _saving = false;
  bool _failed = false;

  Future<Map<String, dynamic>> _load() async {
    final loader = widget.loader;
    if (loader != null) return loader();
    final result = await supabase.rpc(
      'driver_championships_for_driver',
      params: {'p_channel': ExpressRuntimeChannel.name},
    );
    if (result is Map) return Map<String, dynamic>.from(result);
    throw StateError('Datos del campeonato no disponibles');
  }

  void _reload() => setState(() {
        _future = _load();
      });

  Future<void> _accept(Object? id) async {
    setState(() {
      _saving = true;
      _failed = false;
    });
    try {
      final accept = widget.accept;
      if (accept != null) {
        await accept();
      } else {
        await supabase.rpc('driver_championship_accept_rules_v1',
            params: {'p_championship_id': id});
      }
      if (!mounted) return;
      _saving = false;
      _reload();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _failed = true;
        });
      }
    }
  }

  static String _service(String raw) => switch (raw) {
        'moto' => 'Moto Express y Moto Plus',
        'motorcycle' => 'Moto Express',
        'motorcycle_comfort' => 'Moto Plus',
        'economy' => 'Express',
        'comfort' => 'Comfort',
        'xl' => 'XL',
        _ => 'Todos los servicios',
      };

  /// Premios, metas y reglas: se leen antes de participar y desde el botón.
  static List<Widget> _rules(Map<String, dynamic> d) {
    final goals = d['goals'] is Map
        ? d['goals'] as Map
        : const {'first': 50, 'second': 30, 'third': 10};
    final own = d['rules']?.toString().trim() ?? '';
    return [
      DriverValues([
        for (final (place, goal, prize) in [
          ('1.er lugar', goals['first'], d['first_prize']),
          ('2.º lugar', goals['second'], d['second_prize']),
          ('3.er lugar', goals['third'], d['third_prize']),
        ])
          (
            '$place · Al menos ${_integer(goal)} viajes',
            championshipPrizeLabel(prize, d['currency'])
                .replaceFirst(RegExp(r'^CLP '), '\$ '),
            DriverValue.normal
          ),
      ]),
      if (own.isNotEmpty) DriverText(own),
      const DriverText('Si no llegas a la meta de tu puesto, quedas descartado '
          'del premio.'),
      const DriverText('Cuentan los viajes completados en la zona, el servicio '
          'y las fechas del campeonato. No cuentan los cancelados ni los que '
          'tengan irregularidades.'),
      const DriverText('Se descartan 3 o más viajes con el mismo pasajero en '
          'una semana, los repetidos con el mismo pasajero, tramo y hora, y los '
          'días en que solo llevas a pasajeros habituales mientras ignoras '
          'otras solicitudes.'),
      const DriverText('Los premios no se pagan automáticamente: se confirman '
          'al terminar, después de validar los resultados. Cada mes empieza de '
          'cero.'),
    ];
  }

  void _showRules(Map<String, dynamic> d) => showDriverSheet<void>(
        context,
        builder: (context) => [
          const DriverSheetTitle('Premios y reglas'),
          for (final w in _rules(d)) ...[w, const SizedBox(height: 12)],
          DriverSheetButton(
            label: 'Entendido',
            onPressed: () => Navigator.pop(context),
          ),
        ],
      );

  @override
  Widget build(BuildContext context) => DriverFuturePage<Map<String, dynamic>>(
        title: 'Campeonato Express',
        future: _future,
        onReload: _reload,
        skeleton: ExpressSkeletonKind.detail,
        errorTitle: 'No se pudo cargar el campeonato',
        builder: (context, d) => d['available'] != true
            ? [
                DriverBadgeMessage(
                  icon: Icons.emoji_events_rounded,
                  tone: DriverTone.wait,
                  title: 'No hay un campeonato activo',
                  text: d['message']?.toString() ??
                      'Vuelve a tu perfil para seguir trabajando.',
                ),
              ]
            : d['rules_accepted'] == false
                ? _join(d)
                : _running(d),
      );

  List<Widget> _join(Map<String, dynamic> d) => [
        DriverBadgeMessage(
          icon: Icons.emoji_events_rounded,
          tone: DriverTone.wait,
          title: d['title']?.toString() ?? 'Campeonato Express',
          text: 'Cada viaje que completes en la zona y servicio del campeonato '
              'suma un punto.',
        ),
        DriverText(_scope(d)),
        const DriverHeading('Reglas del campeonato'),
        ..._rules(d),
        DriverSheetCard(children: [
          DriverRow(
            icon: Icons.fact_check_rounded,
            plain: true,
            title: 'He leído y acepto las reglas del campeonato.',
            switchOn: _checked,
            onTap: _saving ? null : () => setState(() => _checked = !_checked),
          ),
        ]),
        if (_failed)
          const DriverBanner(
            tone: DriverTone.bad,
            icon: Icons.error_outline_rounded,
            title: 'No se pudo guardar. Intenta de nuevo.',
          ),
        DriverSheetButton(
          label: _saving ? 'Guardando…' : 'Aceptar y participar',
          onPressed: _checked && !_saving ? () => _accept(d['id']) : null,
        ),
      ];

  static String _scope(Map<String, dynamic> d) => [
        d['zone_name']?.toString() ?? '',
        _service(d['service_key']?.toString() ?? '*'),
        'Solo cuentan los viajes completados durante el campeonato.',
      ].where((e) => e.isNotEmpty).join(' · ');

  List<Widget> _running(Map<String, dynamic> d) {
    final rows = [
      for (final row in (d['top_ten'] as List? ?? const []))
        if (row is Map) row,
    ];
    final finished = d['finalized'] == true;
    final rank = _integer(d['my_position']);
    final rides = _integer(d['my_rides']);
    final goals = d['goals'] is Map ? d['goals'] as Map : null;
    final end = DateTime.tryParse(d['ends_at']?.toString() ?? '');
    final hours =
        end == null ? 0 : end.toLocal().difference(DateTime.now()).inHours;
    final days = hours <= 0 ? 0 : (hours + 23) ~/ 24;
    final notices = _integer(d['my_notices']);

    final lines = <String>['$rides viajes válidos.'];
    if (goals != null && !finished) {
      final left = [goals['third'], goals['second'], goals['first']]
          .map((g) => _integer(g) - rides)
          .where((n) => n > 0);
      lines.add(left.isEmpty
          ? '¡Ya alcanzaste la meta del 1.er lugar!'
          : 'Te faltan ${left.first} para la siguiente meta.');
    }
    if (!finished) {
      // Para entrar al Top 10 hay que pasar al décimo.
      if (rank > 10 && rows.length == 10) {
        final needed = _integer(rows.last['rides']) - rides + 1;
        if (needed > 0) lines.add('Te faltan $needed para entrar al Top 10.');
      }
      lines.add(days == 1 ? 'Queda 1 día.' : 'Quedan $days días.');
    }

    return [
      DriverBadgeMessage(
        icon: Icons.emoji_events_rounded,
        tone: DriverTone.wait,
        title: finished
            ? (rank > 0 ? 'Terminaste en el puesto $rank' : 'Terminado')
            : rank > 0
                ? 'Vas en el puesto $rank'
                : 'Todavía no tienes puesto',
        text: lines.join(' '),
      ),
      DriverText('${d['title'] ?? 'Campeonato Express'} · ${_scope(d)}'),
      if (goals != null) ...[
        DriverProgressCard([
          for (final (label, goal) in [
            ('3.er lugar', _integer(goals['third'])),
            ('2.º lugar', _integer(goals['second'])),
            ('1.er lugar', _integer(goals['first'])),
          ])
            DriverProgress(
              icon: goal > 0 && rides >= goal
                  ? Icons.check_circle_rounded
                  : Icons.flag_rounded,
              label: label,
              value: '$rides de $goal',
              progress: goal <= 0 ? 1 : rides / goal,
              tone:
                  goal > 0 && rides >= goal ? DriverTone.ok : DriverTone.blue,
            ),
        ]),
        const DriverHeading('Solicitudes que te llegaron'),
        DriverTiles([
          ('Avisos', '$notices'),
          ('Abiertas', '${_integer(d['my_viewed'])}'),
          ('Completadas', '$rides'),
        ]),
        if (notices > rides)
          DriverText('Te llegaron ${notices - rides} solicitudes que no '
              'terminaste. Aceptar más te acerca a los premios.'),
      ],
      DriverHeading(
          finished ? 'Clasificación final' : 'Clasificación · Top 10'),
      if (rows.isEmpty)
        const DriverText('Aún no hay participantes.')
      else
        DriverSheetCard(children: [
          for (final row in rows)
            DriverRow(
              icon: _integer(row['position']) <= 3
                  ? Icons.emoji_events_rounded
                  : Icons.person_rounded,
              tone: row['is_me'] == true
                  ? DriverTone.blue
                  : _integer(row['position']) <= 3
                      ? DriverTone.wait
                      : DriverTone.off,
              title: '${_integer(row['position'])}. '
                  '${row['is_me'] == true ? 'Tú' : row['name'] ?? ''}',
              value: '${_integer(row['rides'])} viajes',
              selected: row['is_me'] == true,
            ),
        ]),
      const DriverText('Solo se muestran los 10 primeros.'),
      DriverSheetButton(
        label: 'Premios y reglas',
        outlined: true,
        onPressed: () => _showRules(d),
      ),
    ];
  }
}
