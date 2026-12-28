import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';
import 'driver_photo_upload.dart';
import 'driver_registration_kit.dart';
import 'driver_registration_status_watcher.dart';
import 'driver_setup.dart';
import 'services/express_service.dart';
import 'in_app_camera.dart';

/// Foto que el panel rechazó o pidió otra vez (`my_pending_photo_requests_v1`).
/// Mientras haya una, el conductor no puede recibir solicitudes.
class DriverPhotoRequest {
  const DriverPhotoRequest({
    required this.kind,
    required this.label,
    this.slot = '',
    this.reason = '',
    this.requirementId,
    this.requirementCode = '',
  });

  /// profile, document o vehicle.
  final String kind;
  final String label;
  final String slot;
  final String reason;
  final String? requirementId;
  final String requirementCode;

  static List<DriverPhotoRequest> listFrom(Object? raw) => [
        if (raw is List)
          for (final item in raw)
            if (item is Map)
              DriverPhotoRequest(
                kind: item['kind']?.toString() ?? '',
                label: item['label']?.toString() ?? 'Foto',
                slot: item['slot']?.toString() ?? '',
                reason: item['reason']?.toString().trim() ?? '',
                requirementId: item['requirement_id']?.toString(),
                requirementCode: item['requirement_code']?.toString() ?? '',
              ),
      ];

  /// «Carnet, frente» → documento «Carnet» y parte «frente».
  int get _cut => kind == 'document' ? label.lastIndexOf(', ') : -1;
  String get _document => _cut < 0 ? label : label.substring(0, _cut);
  String get _part => _cut < 0 ? '' : label.substring(_cut + 2);

  /// El documento de identidad se sube en su propio paso.
  bool get identity => const {
        'identity_card',
        'national_id',
        'id_card',
        'identity',
        'carnet',
        'cedula',
        'cédula',
      }.contains(requirementCode.toLowerCase());
}

/// Sin red o sin la función en la base: no se muestra nada (el servidor igual
/// no deja conectar mientras haya algo pendiente).
Future<List<DriverPhotoRequest>> fetchDriverPhotoRequests() async {
  try {
    return DriverPhotoRequest.listFrom(
        await Supabase.instance.client.rpc('my_pending_photo_requests_v1'));
  } catch (error) {
    debugPrint('Express pending photo requests failed: $error');
    return const [];
  }
}

const String driverPhotoBlockedText =
    'Corrígelo para volver a recibir solicitudes.';
const String driverPhotoSentText = 'Foto enviada. Ya puedes conectarte.';

/// Una fila de la ventana: el documento, sus partes y el motivo.
class DriverPhotoRequestGroup {
  const DriverPhotoRequestGroup(this.item, this.title, this.lines);

  /// Lo que se abre al tocar la fila.
  final DriverPhotoRequest item;
  final String title;
  final List<String> lines;

  IconData get icon {
    if (item.kind == 'vehicle') return Icons.two_wheeler_rounded;
    if (item.kind == 'profile') return Icons.face_rounded;
    if (item.identity) return Icons.badge_outlined;
    final text = '${item.requirementCode} $title'.toLowerCase();
    return text.contains('licen')
        ? Icons.assignment_ind_outlined
        : Icons.description_outlined;
  }

  /// Un solo motivo: «Frente y reverso» y debajo el motivo. Si cada parte tiene
  /// el suyo, una línea por parte: «Frente: está borrosa».
  static List<DriverPhotoRequestGroup> listFrom(List<DriverPhotoRequest> items) {
    String cap(String t) =>
        t.isEmpty ? t : '${t[0].toUpperCase()}${t.substring(1)}';
    final groups = <String, List<DriverPhotoRequest>>{};
    for (final item in items) {
      groups
          .putIfAbsent(
              '${item.kind}|${item.requirementId}|${item._document}', () => [])
          .add(item);
    }
    return [
      for (final group in groups.values)
        DriverPhotoRequestGroup(group.first, group.first._document, () {
          final reasons = {for (final item in group) item.reason};
          final parts = [
            for (final item in group)
              if (item._part.isNotEmpty) item._part,
          ];
          if (reasons.length > 1 && parts.length == group.length) {
            return [
              for (final item in group)
                item.reason.isEmpty
                    ? cap(item._part)
                    : '${cap(item._part)}: ${item.reason}',
            ];
          }
          return [
            if (parts.isNotEmpty)
              cap(parts.length == 1
                  ? parts.first
                  : '${parts.sublist(0, parts.length - 1).join(', ')} y ${parts.last}'),
            for (final reason in reasons)
              if (reason.isNotEmpty) reason,
          ];
        }()),
    ];
  }
}

/// Va directo a la pantalla donde se sube esa foto.
Future<void> openDriverPhotoRequest(
  BuildContext context,
  ExpressService service,
  DriverPhotoRequest item,
) {
  if (item.kind != 'vehicle' && item.kind != 'profile' && item.identity) {
    return openDriverIdentity(context, service);
  }
  return Navigator.push<void>(
    context,
    MaterialPageRoute<void>(
      builder: (_) => item.kind == 'vehicle'
          ? DriverVehiclePhotoPage(reason: item.reason)
          : DriverSetupPage(
              service: service,
              editExisting: true,
              focusSection: item.kind == 'profile' ? 'profile' : 'documents',
              focusRequirementId:
                  item.kind == 'document' ? item.requirementId : null,
            ),
    ),
  );
}

bool _windowOpen = false;

/// Ventana «Tienes algo pendiente»: una fila por documento; al tocarla se va directo a ella.
Future<void> showDriverPhotoRequestWindow(
  BuildContext context,
  List<DriverPhotoRequest> items,
  Future<void> Function(DriverPhotoRequest item) open,
) async {
  if (_windowOpen || items.isEmpty) return;
  _windowOpen = true;
  final groups = DriverPhotoRequestGroup.listFrom(items);
  final one = groups.length == 1;
  DriverPhotoRequest? chosen;
  try {
    chosen = await showDriverSheet<DriverPhotoRequest>(
      context,
      builder: (context) => [
        DriverBadgeMessage(
          icon: Icons.assignment_late_outlined,
          title: one
              ? 'Tienes algo pendiente'
              : 'Tienes ${groups.length} cosas pendientes',
          text: driverPhotoBlockedText,
        ),
        const SizedBox(height: 6),
        DriverSheetCard(
          children: [
            for (final group in groups)
              DriverRow(
                icon: group.icon,
                title: group.title,
                subtitle: group.lines.isEmpty ? null : group.lines.join('\n'),
                fullText: true,
                chevron: true,
                onTap: () => Navigator.pop(context, group.item),
              ),
          ],
        ),
        const SizedBox(height: 16),
        DriverSheetButton(
          label: one && items.first.kind != 'document'
              ? 'Subir foto'
              : 'Corregir ahora',
          onPressed: () => Navigator.pop(context, items.first),
        ),
        const SizedBox(height: 10),
        DriverSheetButton(
          label: 'Ahora no',
          outlined: true,
          onPressed: () => Navigator.pop(context),
        ),
      ],
    );
  } finally {
    _windowOpen = false;
  }
  if (chosen != null) await open(chosen);
}

/// Vigila lo que se le pide volver a subir al conductor (foto de perfil, de documento o del
/// vehículo) y abre la ventana la primera vez. No ocupa sitio: el propietario quitó la tarjeta
/// amarilla. La ventana también sale al tocar «Conectarse».
class DriverPhotoReuploadBanner extends StatefulWidget {
  const DriverPhotoReuploadBanner({
    super.key,
    this.service,
    this.load,
    this.open,
    this.approved,
  });

  final ExpressService? service;

  /// Para pruebas; nulo = las llamadas reales.
  final Future<List<DriverPhotoRequest>> Function()? load;
  final Future<void> Function(DriverPhotoRequest item)? open;
  final Future<bool> Function()? approved;

  /// Lo último que se mostró: hay varios avisos vivos a la vez (Inicio,
  /// Perfil, Documentos) y la ventana y el «enviada» salen una sola vez.
  static String _shown = '';

  @visibleForTesting
  static void reset() {
    _shown = '';
    _windowOpen = false;
  }

  @override
  State<DriverPhotoReuploadBanner> createState() =>
      _DriverPhotoReuploadBannerState();
}

class _DriverPhotoReuploadBannerState extends State<DriverPhotoReuploadBanner> {
  DriverRegistrationStatusWatcher? _watcher;

  @override
  void initState() {
    super.initState();
    final service = widget.service;
    if (widget.load == null && service != null) {
      try {
        _watcher = DriverRegistrationStatusWatcher(
          userId: service.userId,
          onChanged: _check,
        )..start();
      } catch (error) {
        debugPrint('Express pending photo watcher failed: $error');
      }
    }
    _check();
  }

  @override
  void dispose() {
    _watcher?.dispose();
    super.dispose();
  }

  Future<bool> _isApproved() async {
    if (widget.approved != null) return widget.approved!();
    try {
      final row = await Supabase.instance.client
          .from('driver_profiles')
          .select('approval_status')
          .eq('id', widget.service!.userId)
          .maybeSingle();
      return row?['approval_status'] == 'approved';
    } catch (_) {
      return false;
    }
  }

  Future<void> _check() async {
    final items = await (widget.load ?? fetchDriverPhotoRequests)();
    if (!mounted) return;
    final signature =
        items.map((e) => '${e.kind}|${e.label}|${e.reason}').join('~');
    final before = DriverPhotoReuploadBanner._shown;
    if (signature == before) return;
    if (items.isEmpty) {
      // Si la foto quedó en revisión de una persona, no se promete conectar.
      if (!await _isApproved() || !mounted) return;
      if (DriverPhotoReuploadBanner._shown.isEmpty) return;
      DriverPhotoReuploadBanner._shown = '';
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(const SnackBar(content: Text(driverPhotoSentText)));
      return;
    }
    DriverPhotoReuploadBanner._shown = signature;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(showDriverPhotoRequestWindow(context, items, _open));
    });
  }

  Future<void> _open(DriverPhotoRequest item) async {
    if (widget.open != null) {
      await widget.open!(item);
    } else {
      await openDriverPhotoRequest(context, widget.service!, item);
    }
    if (mounted) await _check();
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// Solo la foto del vehículo: los datos se ven pero no se pueden cambiar.
class DriverVehiclePhotoPage extends StatefulWidget {
  const DriverVehiclePhotoPage({
    super.key,
    this.reason = '',
    this.load,
    this.pick,
    this.send,
  });

  final String reason;

  /// Para pruebas; nulo = las llamadas reales.
  final Future<Map<String, dynamic>?> Function()? load;
  final Future<XFile?> Function()? pick;
  final Future<void> Function(XFile photo)? send;

  @override
  State<DriverVehiclePhotoPage> createState() => _DriverVehiclePhotoPageState();
}

class _DriverVehiclePhotoPageState extends State<DriverVehiclePhotoPage> {
  Map<String, dynamic>? _vehicle;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final row = await (widget.load ?? _fetch)();
      if (mounted) setState(() => _vehicle = row);
    } catch (error) {
      debugPrint('Express vehicle data failed: $error');
    }
  }

  static Future<Map<String, dynamic>?> _fetch() async {
    final client = Supabase.instance.client;
    return client
        .from('driver_vehicles')
        .select('brand,model,color,plate,year')
        .eq('driver_id', client.auth.currentUser!.id)
        .order('is_active', ascending: false)
        .order('updated_at', ascending: false)
        .limit(1)
        .maybeSingle();
  }

  static Future<void> _upload(XFile photo) async {
    final client = Supabase.instance.client;
    final format = driverPhotoFormat(photo.name);
    final Uint8List bytes = await photo.readAsBytes();
    if (driverPhotoTooLarge(bytes.length)) {
      throw const FormatException('La imagen es demasiado grande.');
    }
    final path = '${client.auth.currentUser!.id}/vehicle/'
        'vehicle-${DateTime.now().millisecondsSinceEpoch}.${format.ext}';
    await client.storage.from('driver-onboarding').uploadBinary(
          path,
          bytes,
          fileOptions: FileOptions(
            contentType: format.contentType,
            cacheControl: '3600',
          ),
        );
    await client.rpc('submit_my_vehicle_photo_v1', params: {'p_path': path});
  }

  Future<void> _take() async {
    if (_busy) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() => _busy = true);
    try {
      // La misma cámara que al registrar el vehículo: la foto se toma en el momento.
      final photo = await (widget.pick?.call() ??
          takeInAppPhoto(context,
              title: 'Foto del vehículo',
              hint: 'Que se vea el vehículo completo'));
      if (photo == null) return;
      await (widget.send ?? _upload)(photo);
      if (navigator.canPop()) {
        navigator.pop();
      } else {
        messenger.showSnackBar(const SnackBar(content: Text('Foto enviada.')));
      }
    } catch (error) {
      debugPrint('Express vehicle photo upload failed: $error');
      messenger.showSnackBar(const SnackBar(
          content: Text('No se pudo subir la foto. Intenta nuevamente.')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final vehicle = _vehicle ?? const {};
    return DriverPage(
      title: 'Foto del vehículo',
      tabBar: false,
      bottom: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
          child: DriverSheetButton(
            icon: Icons.photo_camera_outlined,
            label: _busy ? 'Enviando…' : 'Tomar foto',
            onPressed: _busy ? null : _take,
          ),
        ),
      ),
      children: [
        const DriverStepTitle('Foto de tu vehículo',
            'Necesitamos otra foto. Los datos de tu vehículo no cambian.'),
        DriverPhotoTile(
          label: 'Foto del vehículo',
          icon: Icons.photo_camera_rounded,
          path: null,
          problem: widget.reason.isEmpty ? null : widget.reason,
          onTap: _busy ? null : _take,
        ),
        DriverSheetCard(
          children: [
            for (final (label, key) in const [
              ('Marca', 'brand'),
              ('Modelo', 'model'),
              ('Color', 'color'),
              ('Placa', 'plate'),
              ('Año', 'year'),
            ])
              DriverRow(
                icon: Icons.lock_outline_rounded,
                plain: true,
                title: label,
                value: vehicle[key]?.toString() ?? '—',
              ),
          ],
        ),
      ],
    );
  }
}
