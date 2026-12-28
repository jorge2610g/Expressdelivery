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

/// Nombre e icono de cada servicio: los mismos al registrarse, en «Datos del
/// vehículo» y en «Mis servicios autorizados».
const driverWorkServiceLabels = <String, String>{
  'ride': 'Taxi y pasajeros',
  'parcel': 'Paquetería y documentos',
  'market': 'Pedidos de restaurantes',
};
const driverWorkServiceIcons = <String, IconData>{
  'ride': Icons.local_taxi_rounded,
  'parcel': Icons.inventory_2_rounded,
  'market': Icons.storefront_rounded,
};

Future<List<Map<String, dynamic>>> loadDriverVisibleServices() async {
  final raw = await supabase.rpc(
    'my_driver_work_permissions',
    params: {'p_channel': ExpressRuntimeChannel.name},
  );
  return driverVisibleServices(raw as List);
}

/// Sube cada vez que se enciende o apaga un servicio: el inicio vuelve a leerlos.
int driverWorkRevision = 0;

/// Aprobado y encendido por el conductor: solo de esos recibe solicitudes.
bool driverServiceReceives(Map<Object?, Object?> row) =>
    row['status']?.toString() == 'approved' && row['on'] != false;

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

  Future<List<Map<String, dynamic>>> _load() async {
    final loader = widget.loader;
    return loader == null
        ? loadDriverVisibleServices()
        : driverVisibleServices(await loader());
  }

  void _reload() => setState(() {
        _permissions = _load();
      });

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
            _ServicesCard(rows: rows, onChanged: _reload),
            const DriverText(
                'Solo recibes solicitudes de los servicios encendidos.'),
          ],
        ],
      );
}

/// Servicios ya aprobados, solo para verlos: se encienden, se apagan y se piden
/// en «Mis servicios autorizados».
class DriverApprovedServices extends StatelessWidget {
  final List<Map<String, dynamic>> rows;
  const DriverApprovedServices(this.rows, {super.key});

  @override
  Widget build(BuildContext context) => DriverSheetCard(children: [
        for (final row in rows)
          DriverRow(
            icon: driverWorkServiceIcons[row['service_key']] ?? Icons.work_rounded,
            tone: DriverTone.ok,
            title: driverWorkServiceLabels[row['service_key']] ?? '',
            chip: 'Aprobado',
            chipTone: DriverTone.ok,
          ),
      ]);
}

/// Los aprobados se encienden y apagan aquí; los que faltan se solicitan.
class _ServicesCard extends StatefulWidget {
  final List<Map<String, dynamic>> rows;
  final VoidCallback onChanged;
  const _ServicesCard({required this.rows, required this.onChanged});

  @override
  State<_ServicesCard> createState() => _ServicesCardState();
}

class _ServicesCardState extends State<_ServicesCard> {
  String? _submitting;

  Future<void> _request(Map<String, dynamic> row) async {
    if (_submitting != null) return;
    final key = row['service_key']?.toString() ?? '';
    final service = driverWorkServiceLabels[key] ?? key;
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
      widget.onChanged();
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

  void _snack(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  Future<void> _toggle(Map<String, dynamic> row) async {
    final on = row['on'] != false;
    if (on && widget.rows.where(driverServiceReceives).length < 2) {
      _snack('Deja al menos un servicio encendido. '
          'Para no recibir solicitudes, desconéctate.');
      return;
    }
    final key = row['service_key']?.toString() ?? '';
    setState(() {
      _submitting = key;
      row['on'] = !on;
    });
    try {
      await supabase.rpc('driver_set_work_service_v1', params: {
        'p_service_key': key,
        'p_on': !on,
        'p_channel': ExpressRuntimeChannel.name,
      });
      driverWorkRevision++;
    } catch (_) {
      if (!mounted) return;
      row['on'] = on;
      _snack('No se pudo cambiar este servicio. Inténtalo de nuevo.');
    } finally {
      if (mounted) setState(() => _submitting = null);
    }
  }

  @override
  Widget build(BuildContext context) =>
      DriverSheetCard(children: [for (final row in widget.rows) _row(row)]);

  Widget _row(Map<String, dynamic> row) {
    final key = row['service_key']?.toString() ?? '';
    final city = row['city']?.toString() ?? '';
    final reason = (row['reject_reason'] ?? '').toString().trim();
    final requested = driverServiceDate(row['requested_at']);
    if (driverServiceStateOf(row) == DriverServiceState.approved) {
      final on = row['on'] != false;
      return DriverRow(
        key: ValueKey('driver-work-$key'),
        icon: driverWorkServiceIcons[key] ?? Icons.work_rounded,
        tone: on ? DriverTone.blue : DriverTone.off,
        title: driverWorkServiceLabels[key] ?? key,
        subtitle: on ? 'Recibes solicitudes' : 'Apagado',
        switchOn: on,
        onTap: _submitting == null ? () => _toggle(row) : null,
      );
    }
    final (chip, tone, text, open) = switch (driverServiceStateOf(row)) {
      DriverServiceState.approved || DriverServiceState.pending => (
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
      icon: driverWorkServiceIcons[key] ?? Icons.work_rounded,
      title: driverWorkServiceLabels[key] ?? key,
      subtitle: text.isEmpty ? null : text,
      chip: _submitting == key ? 'Enviando…' : chip,
      chipTone: tone,
      chevron: open,
      onTap: open && _submitting == null ? () => _request(row) : null,
    );
  }
}
