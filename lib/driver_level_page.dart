import 'package:flutter/material.dart';

import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';
import 'driver_priority_page.dart';
import 'services/express_service.dart';

/// «Mi nivel»: Inicio, Pro o Élite según los últimos 30 días, y lo que falta para subir.
/// El nivel pesa en quién recibe primero los avisos de precio fijo y en el orden de la lista de solicitudes.

String driverLevelLabel(String? level) => switch (level) {
      'elite' => 'Élite',
      'pro' => 'Pro',
      _ => 'Inicio',
    };

/// Texto de un criterio: «12 de 30 viajes», «4.9 de 4.85 estrellas», «20 % (máximo 15 %)».
String driverLevelCriterionText(Map<String, dynamic> c) {
  final unit = c['unit']?.toString() ?? '';
  final value = c['value'];
  final target = c['target'];
  final higher = c['higher_is_better'] != false;
  String v(Object? x) => x == null ? '—' : x.toString().replaceAll(RegExp(r'\.0+$'), '');
  final suffix = unit == '%' ? ' %' : (unit.isEmpty ? '' : ' $unit');
  return higher
      ? '${v(value)} de ${v(target)}$suffix'
      : '${v(value)}${unit == '%' ? ' %' : ''} (máximo ${v(target)}${unit == '%' ? ' %' : ''})';
}

/// Avance 0..1 hacia el objetivo de un criterio.
double driverLevelCriterionProgress(Map<String, dynamic> c) {
  if (c['met'] == true) return 1;
  final value = (c['value'] as num?)?.toDouble();
  final target = (c['target'] as num?)?.toDouble();
  if (value == null || target == null || target <= 0) return 0;
  if (c['higher_is_better'] == false) return 0.2;
  return (value / target).clamp(0.0, 1.0);
}

class DriverLevelPage extends StatefulWidget {
  final ExpressService service;
  const DriverLevelPage({super.key, required this.service});

  @override
  State<DriverLevelPage> createState() => _DriverLevelPageState();
}

class _DriverLevelPageState extends State<DriverLevelPage> {
  late Future<Map<String, dynamic>> future;

  @override
  void initState() {
    super.initState();
    future = widget.service.myDriverLevel();
  }

  void _reload() => setState(() {
        future = widget.service.myDriverLevel();
      });

  @override
  Widget build(BuildContext context) => DriverFuturePage<Map<String, dynamic>>(
        title: 'Mi nivel',
        future: future,
        onReload: _reload,
        errorTitle: 'No se pudo cargar tu nivel',
        builder: _content,
      );

  List<Widget> _content(BuildContext context, Map<String, dynamic> data) {
    if (data['enabled'] == false) {
      return const [
        DriverBadgeMessage(
          icon: Icons.military_tech_rounded,
          title: 'No hay niveles por ahora',
          text: 'Los niveles no están activos en tu zona.',
        ),
      ];
    }
    final next = data['next_level']?.toString();
    final days = (data['window_days'] as num?)?.toInt() ?? 30;
    final trips =
        data['metrics'] is Map ? (data['metrics'] as Map)['trips'] ?? 0 : 0;
    return [
      DriverBadgeMessage(
        icon: Icons.military_tech_rounded,
        title: driverLevelLabel(data['level']?.toString()),
        text: 'Según tus últimos $days días: $trips viajes'
            '${next == null ? '. Estás en el nivel más alto: mantén tu ritmo '
                'para conservarlo.' : ''}',
      ),
      if (next != null) ...[
        DriverHeading('Para llegar a ${driverLevelLabel(next)}'),
        DriverProgressCard([
          for (final row in (data['criteria'] as List? ?? const []))
            if (row is Map) _criterion(Map<String, dynamic>.from(row)),
        ]),
      ],
      DriverText(
        'Tu nivel se calcula con los últimos $days días. Responder a las '
        'solicitudes que ves, cancelar poco y mantener una buena calificación '
        'te ayuda a subir.',
      ),
      const DriverText(
        'Con nivel Élite o Pro recibes primero los avisos de viajes de precio '
        'fijo entre los conductores que están casi igual de cerca del '
        'pasajero, y tu lista de solicitudes se ordena a tu favor.',
      ),
      DriverSheetButton(
        label: 'Cómo se ordenan mis solicitudes',
        outlined: true,
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => DriverPriorityPage(service: widget.service),
          ),
        ),
      ),
    ];
  }

  DriverProgress _criterion(Map<String, dynamic> c) {
    final met = c['met'] == true;
    return DriverProgress(
      icon: met
          ? Icons.check_circle_rounded
          : Icons.radio_button_unchecked_rounded,
      tone: met ? DriverTone.ok : DriverTone.wait,
      label: c['label']?.toString() ?? '',
      value: driverLevelCriterionText(c),
      progress: driverLevelCriterionProgress(c),
    );
  }
}
