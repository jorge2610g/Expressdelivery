import 'package:flutter/material.dart';

import 'design/express_skeleton.dart';
import 'core/runtime_channel.dart';
import 'core/driver_work_scope.dart';
import 'core/supabase_client.dart';

/// Estado visible de un servicio en «Mis servicios autorizados».
enum DriverServiceState {
  approved,
  pending,
  rejected,
  notRequested,
  unavailable,
}

/// Una solicitud nunca concede el permiso: la aprobación es solo del panel.
/// «No disponible» aplica cuando el servicio no está habilitado en la ciudad del
/// conductor y no hay una solicitud o aprobación previa que mostrar.
DriverServiceState driverServiceStateOf(Map<String, dynamic> row) {
  final status = row['status']?.toString() ?? 'not_requested';
  final enabled = row['enabled'] != false;
  if (status == 'approved') return DriverServiceState.approved;
  if (status == 'pending') return DriverServiceState.pending;
  if (!enabled) return DriverServiceState.unavailable;
  if (status == 'rejected') return DriverServiceState.rejected;
  return DriverServiceState.notRequested;
}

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

const _blue = Color(0xFF0B57D0);
const _ink = Color(0xFF1B1F24);
const _muted = Color(0xFF5F6368);
const _line = Color(0xFFE3E6EA);

class DriverWorkPermissionsPage extends StatefulWidget {
  const DriverWorkPermissionsPage({super.key});

  @override
  State<DriverWorkPermissionsPage> createState() =>
      _DriverWorkPermissionsPageState();
}

class _DriverWorkPermissionsPageState
    extends State<DriverWorkPermissionsPage> {
  bool loading = true;
  String? error;
  String? submitting;
  List<Map<String, dynamic>> permissions = const [];
  static const labels = <String, String>{
    'ride': 'Taxi y pasajeros',
    'parcel': 'Paquetería y documentos',
    'market': 'Pedidos de restaurantes',
  };
  static const icons = <String, IconData>{
    'ride': Icons.local_taxi_outlined,
    'parcel': Icons.inventory_2_outlined,
    'market': Icons.restaurant_outlined,
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() { loading = true; error = null; });
    try {
      final raw = await supabase.rpc(
        'my_driver_work_permissions',
        params: {'p_channel': ExpressRuntimeChannel.name},
      );
      if (!mounted) return;
      setState(() => permissions = (raw as List)
          .whereType<Map>()
          .where((row) => expressPrimaryDriverServices.contains(
                row['service_key']?.toString(),
              ))
          .map((row) => Map<String, dynamic>.from(row))
          .toList());
    } catch (e) {
      if (!mounted) return;
      setState(() => error = ExpressRuntimeChannel.userSafeError(
        e, fallback: 'No pudimos consultar tus servicios autorizados.',
      ));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _request(Map<String, dynamic> row) async {
    if (submitting != null) return;
    final key = row['service_key']?.toString() ?? '';
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _RequestSheet(
        service: labels[key] ?? key,
        city: row['city']?.toString() ?? '',
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => submitting = key);
    try {
      await supabase.rpc('request_driver_work_permission', params: {
        'p_service_key': key,
        'p_channel': ExpressRuntimeChannel.name,
      });
      await _load();
      if (!mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (_) => _DoneSheet(
          service: labels[key] ?? key,
          date: driverServiceDate(DateTime.now().toIso8601String()),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(ExpressRuntimeChannel.userSafeError(
          e, fallback: 'No se pudo solicitar este servicio.',
        )),
      ));
    } finally {
      if (mounted) setState(() => submitting = null);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFFF6F7F9),
        appBar: AppBar(
          backgroundColor: Colors.white,
          foregroundColor: _ink,
          elevation: 0,
          title: const Text(
            'Mis servicios autorizados',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500),
          ),
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (loading)
                const ExpressSkeleton.inline(ExpressSkeletonKind.list, count: 4)
              else if (error != null)
                ListTile(
                  title: Text(error!),
                  trailing: TextButton(
                    onPressed: _load,
                    child: const Text('Reintentar'),
                  ),
                )
              else
                for (final row in permissions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _ServiceCard(
                      row: row,
                      label: labels[row['service_key']] ??
                          row['service_key'].toString(),
                      icon: icons[row['service_key']] ??
                          Icons.work_outline,
                      busy: submitting == row['service_key'],
                      locked: submitting != null,
                      onRequest: () => _request(row),
                    ),
                  ),
            ],
          ),
        ),
      );
}

class _ServiceCard extends StatelessWidget {
  final Map<String, dynamic> row;
  final String label;
  final IconData icon;
  final bool busy;
  final bool locked;
  final VoidCallback onRequest;

  const _ServiceCard({
    required this.row,
    required this.label,
    required this.icon,
    required this.busy,
    required this.locked,
    required this.onRequest,
  });

  @override
  Widget build(BuildContext context) {
    final state = driverServiceStateOf(row);
    final city = row['city']?.toString() ?? '';
    final muted = state == DriverServiceState.unavailable;
    final (pillText, pillBg, pillFg) = switch (state) {
      DriverServiceState.approved =>
        ('Aprobado', const Color(0xFFE6F4EA), const Color(0xFF146C2E)),
      DriverServiceState.pending =>
        ('En revisión', const Color(0xFFFFF4D6), const Color(0xFF7A4F00)),
      DriverServiceState.rejected =>
        ('Rechazado', const Color(0xFFFDE8E6), const Color(0xFFB3261E)),
      DriverServiceState.notRequested =>
        ('Sin solicitar', const Color(0xFFEEF0F3), const Color(0xFF3C4043)),
      DriverServiceState.unavailable => (
          city.isEmpty ? 'No disponible' : 'No disponible en $city',
          const Color(0xFFEEF0F3),
          _muted,
        ),
    };
    final reason = (row['reject_reason'] ?? '').toString().trim();
    final requested = driverServiceDate(row['requested_at']);
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: pillBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        pillText,
        style: TextStyle(
          color: pillFg, fontSize: 13, fontWeight: FontWeight.w500,
        ),
      ),
    );
    return Opacity(
      opacity: muted ? .92 : 1,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _line),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: muted
                        ? const Color(0xFFEEF0F3)
                        : const Color(0xFFE8F0FE),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: muted ? _muted : _blue),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w500,
                      color: muted ? const Color(0xFF3C4043) : _ink,
                    ),
                  ),
                ),
                if (!muted) pill,
              ],
            ),
            if (muted) ...[
              const SizedBox(height: 12),
              pill,
            ],
            if (state == DriverServiceState.pending && requested.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text('Solicitada el $requested',
                  style: const TextStyle(fontSize: 14, color: _muted)),
            ],
            if (state == DriverServiceState.rejected) ...[
              if (reason.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('Motivo: $reason',
                    style: const TextStyle(
                        fontSize: 14, color: Color(0xFF3C4043))),
              ],
              const SizedBox(height: 12),
              _ActionButton(
                label: 'Volver a solicitar',
                busy: busy,
                enabled: !locked,
                onPressed: onRequest,
              ),
            ],
            if (state == DriverServiceState.notRequested) ...[
              const SizedBox(height: 12),
              _ActionButton(
                label: 'Solicitar',
                busy: busy,
                enabled: !locked,
                onPressed: onRequest,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  final String label;
  final bool busy;
  final bool enabled;
  final VoidCallback onPressed;

  const _ActionButton({
    required this.label,
    required this.busy,
    required this.enabled,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => SizedBox(
        width: double.infinity,
        height: 48,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: _blue,
            shape: const StadiumBorder(),
          ),
          onPressed: enabled ? onPressed : null,
          child: busy
              ? const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : Text(label,
                  style: const TextStyle(
                      fontSize: 15, fontWeight: FontWeight.w500)),
        ),
      );
}

class _RequestSheet extends StatelessWidget {
  final String service;
  final String city;
  const _RequestSheet({required this.service, required this.city});

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFC9CED6),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text('Solicitar $service',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w500)),
              if (city.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF6F7F9),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Ciudad',
                          style: TextStyle(fontSize: 15, color: _muted)),
                      Text(city,
                          style: const TextStyle(
                              fontSize: 15, fontWeight: FontWeight.w500)),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _blue,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Enviar solicitud',
                      style: TextStyle(fontSize: 16)),
                ),
              ),
              SizedBox(
                height: 48,
                child: TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancelar',
                      style: TextStyle(fontSize: 16, color: _blue)),
                ),
              ),
            ],
          ),
        ),
      );
}

class _DoneSheet extends StatelessWidget {
  final String service;
  final String date;
  const _DoneSheet({required this.service, required this.date});

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    color: Color(0xFFFFF4D6),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.schedule,
                      color: Color(0xFF7A4F00), size: 28),
                ),
              ),
              const SizedBox(height: 12),
              const Text('Solicitud enviada',
                  textAlign: TextAlign.center,
                  style:
                      TextStyle(fontSize: 20, fontWeight: FontWeight.w500)),
              const SizedBox(height: 12),
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF4D6),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text('En revisión',
                      style: TextStyle(
                          color: Color(0xFF7A4F00),
                          fontSize: 13,
                          fontWeight: FontWeight.w500)),
                ),
              ),
              const SizedBox(height: 12),
              Text(date.isEmpty ? service : '$service · $date',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 15, color: _muted)),
              const SizedBox(height: 12),
              SizedBox(
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: _blue,
                    shape: const StadiumBorder(),
                  ),
                  onPressed: () => Navigator.pop(context),
                  child:
                      const Text('Listo', style: TextStyle(fontSize: 16)),
                ),
              ),
            ],
          ),
        ),
      );
}
