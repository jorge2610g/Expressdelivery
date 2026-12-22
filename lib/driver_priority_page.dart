import 'package:flutter/material.dart';

import 'driver_page_kit.dart';
import 'services/express_service.dart';

/// «Mi prioridad»: cómo se ordenan las solicitudes del conductor.
class DriverPriorityPage extends StatefulWidget {
  final ExpressService service;

  const DriverPriorityPage({super.key, required this.service});

  @override
  State<DriverPriorityPage> createState() => _DriverPriorityPageState();
}

class _DriverPriorityPageState extends State<DriverPriorityPage> {
  late Future<Map<String, dynamic>> future =
      widget.service.myDriverPrioritySummary();

  void _refresh() => setState(() {
        future = widget.service.myDriverPrioritySummary();
      });

  double _num(Object? value) => value is num
      ? value.toDouble()
      : double.tryParse(value?.toString() ?? '') ?? 0;

  @override
  Widget build(BuildContext context) => DriverFuturePage<Map<String, dynamic>>(
        title: 'Mi prioridad',
        future: future,
        onReload: _refresh,
        errorTitle: 'No pudimos cargar tu prioridad',
        builder: _content,
      );

  List<Widget> _content(BuildContext context, Map<String, dynamic> data) {
    if (data['reason'] == 'not_driver') {
      return const [
        DriverBadgeMessage(
          icon: Icons.format_list_numbered_rounded,
          title: 'Solo para conductores',
          text: 'Esta sección es solo para conductores.',
        ),
      ];
    }
    final (label, tone, help) = switch (data['level']?.toString()) {
      'high' => (
          'Alta',
          DriverTone.ok,
          'Tu perfil tiene prioridad para mostrar primero solicitudes '
              'cercanas, bien pagadas y con pasajeros de buena reputación.'
        ),
      'medium' => (
          'Media',
          DriverTone.wait,
          'Recibes solicitudes normales. Mejorar reseñas, actividad y '
              'experiencia aumenta tu prioridad.'
        ),
      _ => (
          'Baja',
          DriverTone.bad,
          'Tu prioridad es baja. Completar más viajes y mantener buenas '
              'calificaciones ayuda a subir de nivel.'
        ),
    };
    final metrics = data['metrics'] is Map ? data['metrics'] as Map : const {};
    DriverProgress metric(String label, String key, IconData icon) {
      final value = _num(metrics[key]).clamp(0, 100).toDouble();
      return DriverProgress(
        icon: icon,
        label: label,
        value: '${value.toStringAsFixed(0)} %',
        progress: value / 100,
        tone: value >= 75 ? DriverTone.ok : DriverTone.wait,
      );
    }

    return [
      DriverBadgeMessage(
        icon: Icons.format_list_numbered_rounded,
        tone: tone,
        title: 'Prioridad $label',
        text: 'Puntaje ${_num(data['score']).toStringAsFixed(1)} de 100. $help',
      ),
      if (data['enabled'] != true || data['enforcement_enabled'] != true)
        const DriverBanner(
          tone: DriverTone.wait,
          icon: Icons.info_outline_rounded,
          title: 'Por ahora es solo informativo',
          text: 'Puedes ver tu puntaje, pero todavía no cambia el orden de tus '
              'solicitudes.',
        ),
      DriverProgressCard([
        metric('Reputación', 'rating', Icons.star_rounded),
        metric('Reseñas', 'reviews', Icons.reviews_rounded),
        metric('Experiencia', 'experience', Icons.workspace_premium_rounded),
        metric('Frecuencia de viajes', 'frequency', Icons.route_rounded),
      ]),
      DriverTiles([
        ('Viajes', '${data['completed_trips'] ?? 0}'),
        ('Reseñas', '${data['review_count'] ?? 0}'),
      ]),
      const DriverText(
        'Las calificaciones son privadas. Aquí solo ves tu resumen y nivel; no '
        'se muestra quién te calificó.',
      ),
    ];
  }
}
