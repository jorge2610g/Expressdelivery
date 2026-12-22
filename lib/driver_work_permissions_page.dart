import 'package:flutter/material.dart';

import 'design/express_skeleton.dart';
import 'core/runtime_channel.dart';
import 'core/driver_work_scope.dart';
import 'core/supabase_client.dart';
import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';

/// Estado visible de un servicio en «Mis servicios autorizados».
enum DriverServiceState {
  approved,
  pending,
  rejected,
  notRequested,
}

/// Una solicitud nunca concede el permiso: la aprobación es solo del panel.
DriverServiceState driverServiceStateOf(Map<String, dynamic> row) {
  final status = row['status']?.toString() ?? 'not_requested';
  if (status == 'approved') return DriverServiceState.approved;
  if (status == 'pending') return DriverServiceState.pending;
  if (status == 'rejected') return DriverServiceState.rejected;
  return DriverServiceState.notRequested;
}

/// Solo existen los servicios activos en la ciudad del conductor: uno apagado no
/// se nombra, aunque tenga una solicitud o aprobación anterior.
List<Map<String, dynamic>> driverVisibleServices(Iterable<Object?> rows) => [
      for (final row in rows.whereType<Map>())
        if (row['enabled'] != false &&
            expressPrimaryDriverServices.contains(row['service_key']?.toString()))
          Map<String, dynamic>.from(row),
    ];

const _months = [
  'ene', 'feb', 'mar', 'abr', 'may', 'jun',
  'jul', 'ago', 'sep', 'oct', 'nov', 'dic',
];

/// «6 dic 2026»; vacío si la fecha no se puede leer.
String driverServiceDate(Object? raw) {
  final date = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
  if (date == null) return '';
  return '${date.day} ${_months[date.month - 1]} ${date.year}';
}

class DriverWorkPermissionsPage extends StatefulWidget {
  /// Solo para pruebas: reemplaza la consulta al servidor.
  final Future<List<Object?>> Function()? loader;
  const DriverWorkPermissionsPage({super.key, this.loader});

  @override
  State<DriverWorkPermissionsPage> createState() =>
      _DriverWorkPermissionsPageState();
}

class _DriverWorkPermissionsPageState
    extends State<DriverWorkPermissionsPage> {
  late Future<List<Map<String, dynamic>>> _permissions = _load();
  String? _submitting;

  static const labels = <String, String>{
    'ride': 'Taxi y pasajeros',
    'parcel': 'Paquetería y documentos',
    'market': 'Pedidos de restaurantes',
  };
  static const icons = <String, IconData>{
    'ride': Icons.local_taxi_rounded,
    'parcel': Icons.inventory_2_rounded,
    'market': Icons.storefront_rounded,
  };

  Future<List<Map<String, dynamic>>> _load() async {
    final loader = widget.loader;
    final raw = loader != null
        ? await loader()
        : await supabase.rpc(
            'my_driver_work_permissions',
            params: {'p_channel': ExpressRuntimeChannel.name},
          );
    return driverVisibleServices(raw as List);
  }

  void _reload() => setState(() {
        _permissions = _load();
      });

  Future<void> _request(Map<String, dynamic> row) async {
    if (_submitting != null) return;
    final key = row['service_key']?.toString() ?? '';
    final service = labels[key] ?? key;
    final city = row['city']?.toString() ?? '';
    final confirmed = await showDriverSheet<bool>(
      context,
      builder: (context) => [
        DriverSheetTitle('Solicitar $service'),
        if (city.isNotEmpty) ...[
          DriverValues([('Ciudad', city, DriverValue.normal)]),
          const SizedBox(height: 14),
        ],
        DriverSheetButton(
          label: 'Enviar solicitud',
          onPressed: () => Navigator.pop(context, true),
        ),
        const SizedBox(height: 10),
        DriverSheetButton(
          label: 'Cancelar',
          outlined: true,
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    );
    if (confirmed != true || !mounted) return;
    setState(() => _submitting = key);
    try {
      await supabase.rpc('request_driver_work_permission', params: {
        'p_service_key': key,
        'p_channel': ExpressRuntimeChannel.name,
      });
      if (!mounted) return;
      _reload();
      final date = driverServiceDate(DateTime.now().toIso8601String());
      await showDriverSheet<void>(
        context,
        builder: (context) => [
          DriverBadgeMessage(
            icon: Icons.schedule_rounded,
            tone: DriverTone.wait,
            title: 'Solicitud enviada',
            text: '$service · $date. Está en revisión.',
          ),
          const SizedBox(height: 8),
          DriverSheetButton(
            label: 'Listo',
            onPressed: () => Navigator.pop(context),
          ),
        ],
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ExpressRuntimeChannel.userSafeError(
          e,
          fallback: 'No se pudo solicitar este servicio.',
        )),
      ));
    } finally {
      if (mounted) setState(() => _submitting = null);
    }
  }

  @override
  Widget build(BuildContext context) =>
      DriverFuturePage<List<Map<String, dynamic>>>(
        title: 'Mis servicios autorizados',
        future: _permissions,
        onReload: _reload,
        skeleton: ExpressSkeletonKind.list,
        errorTitle: 'No pudimos consultar tus servicios autorizados',
        builder: (context, rows) => [
          if (rows.isEmpty)
            const DriverBadgeMessage(
              icon: Icons.fact_check_rounded,
              title: 'Sin servicios por ahora',
              text: 'Aquí verás los servicios activos en tu ciudad.',
            )
          else ...[
            DriverSheetCard(children: [for (final row in rows) _row(row)]),
            const DriverText(
                'Solo recibes solicitudes de los servicios aprobados.'),
          ],
        ],
      );

  Widget _row(Map<String, dynamic> row) {
    final key = row['service_key']?.toString() ?? '';
    final city = row['city']?.toString() ?? '';
    final reason = (row['reject_reason'] ?? '').toString().trim();
    final requested = driverServiceDate(row['requested_at']);
    final (chip, tone, text, open) = switch (driverServiceStateOf(row)) {
      DriverServiceState.approved => ('Aprobado', DriverTone.ok, city, false),
      DriverServiceState.pending => (
          'En revisión',
          DriverTone.wait,
          requested.isEmpty ? city : 'Solicitada el $requested',
          false
        ),
      DriverServiceState.rejected => (
          'Volver a solicitar',
          DriverTone.bad,
          reason.isEmpty ? 'Rechazado' : 'Motivo: $reason',
          true
        ),
      DriverServiceState.notRequested => (
          'Solicitar',
          DriverTone.blue,
          'Todavía no lo pediste',
          true
        ),
    };
    return DriverRow(
      icon: icons[key] ?? Icons.work_rounded,
      title: labels[key] ?? key,
      subtitle: text.isEmpty ? null : text,
      chip: _submitting == key ? 'Enviando…' : chip,
      chipTone: tone,
      chevron: open,
      onTap: open && _submitting == null ? () => _request(row) : null,
    );
  }
}
