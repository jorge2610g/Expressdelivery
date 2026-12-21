import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'design/express_tokens.dart';
const _tripBlue = ExpressColors.blue;
const _tripBucket = 'driver-onboarding';

/// Ruta autorizada de la foto de perfil del conductor para el pasajero del
/// viaje. Usa la que la tarjeta ya trae y, si no hay, la pide al servidor.
Future<String?> tripDriverPortraitPath(String driverId, String? known) async {
  final path = known?.trim() ?? '';
  if (path.isNotEmpty) return path;
  if (driverId.isEmpty) return null;
  final raw = await Supabase.instance.client.rpc(
    'driver_profile_for_viewer',
    params: {'p_driver_id': driverId},
  );
  if (raw is Map) {
    final value = raw['profile_photo_path']?.toString().trim() ?? '';
    return value.isEmpty ? null : value;
  }
  return null;
}

/// Ruta autorizada de la foto del vehículo del conductor del viaje activo.
Future<String?> tripDriverVehiclePath(String driverId) async {
  if (driverId.isEmpty) return null;
  final raw = await Supabase.instance.client.rpc(
    'driver_vehicle_for_viewer',
    params: {'p_driver_id': driverId},
  );
  if (raw is Map) {
    final value = raw['photo_path']?.toString().trim() ?? '';
    return value.isEmpty ? null : value;
  }
  return null;
}

final Map<String, Uint8List> _tripPhotoCache = <String, Uint8List>{};

Future<Uint8List?> _downloadTripPhoto(String path) async {
  final cached = _tripPhotoCache[path];
  if (cached != null) return cached;
  final bytes = await Supabase.instance.client.storage
      .from(_tripBucket)
      .download(path);
  if (bytes.isEmpty) return null;
  _tripPhotoCache[path] = bytes;
  return bytes;
}

/// Ventana con la foto completa y una X para cerrar. La foto puede venir ya
/// descargada (`bytes`), de una ruta privada (`resolvePath`) o de una URL.
Future<void> showTripPhotoViewer(
  BuildContext context, {
  required String title,
  required IconData icon,
  required String caption,
  Uint8List? bytes,
  Future<String?> Function()? resolvePath,
  String? networkUrl,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: ExpressOverlay.blackACC,
    builder: (dialogContext) => _TripPhotoViewerDialog(
      title: title,
      icon: icon,
      caption: caption,
      bytes: bytes,
      resolvePath: resolvePath,
      networkUrl: networkUrl,
    ),
  );
}

class _TripPhotoViewerDialog extends StatefulWidget {
  final String title;
  final IconData icon;
  final String caption;
  final Uint8List? bytes;
  final Future<String?> Function()? resolvePath;
  final String? networkUrl;

  const _TripPhotoViewerDialog({
    required this.title,
    required this.icon,
    required this.caption,
    this.bytes,
    this.resolvePath,
    this.networkUrl,
  });

  @override
  State<_TripPhotoViewerDialog> createState() => _TripPhotoViewerDialogState();
}

class _TripPhotoViewerDialogState extends State<_TripPhotoViewerDialog> {
  Uint8List? _bytes;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _bytes = widget.bytes;
    if (_bytes != null || (widget.resolvePath == null)) {
      _loading = false;
    } else {
      _load();
    }
  }

  Future<void> _load() async {
    try {
      final path = await widget.resolvePath!();
      final bytes = path == null ? null : await _downloadTripPhoto(path);
      if (!mounted) return;
      setState(() {
        _bytes = bytes;
        _loading = false;
        _failed = bytes == null && (widget.networkUrl ?? '').isEmpty;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = (widget.networkUrl ?? '').isEmpty;
      });
    }
  }

  Widget _photo() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator(color: Colors.white));
    }
    final bytes = _bytes;
    if (bytes != null) {
      return InteractiveViewer(
        minScale: 1,
        maxScale: 4,
        child: Center(child: Image.memory(bytes, fit: BoxFit.contain)),
      );
    }
    final url = widget.networkUrl ?? '';
    if (url.isNotEmpty) {
      return InteractiveViewer(
        minScale: 1,
        maxScale: 4,
        child: Center(
          child: Image.network(
            url,
            fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const _TripPhotoMissing(),
          ),
        ),
      );
    }
    return _failed ? const _TripPhotoMissing() : const SizedBox.shrink();
  }

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height * .72;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: height,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 4, 6),
              child: Row(
                children: [
                  Icon(widget.icon, color: _tripBlue, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(
                        color: ExpressColors.text,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Cerrar',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded, size: 28),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Container(
                width: double.infinity,
                color: ExpressColors.text,
                child: _photo(),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: Text(
                widget.caption,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: ExpressColors.text,
                  fontSize: 17,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TripPhotoMissing extends StatelessWidget {
  const _TripPhotoMissing();

  @override
  Widget build(BuildContext context) => const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text(
            'No se pudo cargar la foto.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
        ),
      );
}

/// Foto con el iconito de «ampliar» en la esquina. Si `onTap` es nulo, no
/// se puede tocar y no muestra el iconito.
class TripTappablePhoto extends StatelessWidget {
  final Widget child;
  final VoidCallback? onTap;

  const TripTappablePhoto({super.key, required this.child, this.onTap});

  @override
  Widget build(BuildContext context) {
    if (onTap == null) return child;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Stack(
        children: [
          child,
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 17,
              height: 17,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: ExpressColors.border),
                boxShadow: const [
                  BoxShadow(blurRadius: 3, color: ExpressOverlay.blackA1F),
                ],
              ),
              child: const Icon(
                Icons.open_in_full_rounded,
                size: 10,
                color: ExpressColors.text,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Miniatura de la foto del vehículo del conductor del viaje. Si no hay foto
/// o no se puede leer, no ocupa lugar.
class TripVehicleThumb extends StatefulWidget {
  final String driverId;
  final String caption;
  final double size;

  const TripVehicleThumb({
    super.key,
    required this.driverId,
    required this.caption,
    this.size = 48,
  });

  @override
  State<TripVehicleThumb> createState() => _TripVehicleThumbState();
}

class _TripVehicleThumbState extends State<TripVehicleThumb> {
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant TripVehicleThumb oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.driverId != widget.driverId) {
      _bytes = null;
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.driverId;
    try {
      final path = await tripDriverVehiclePath(id);
      final bytes = path == null ? null : await _downloadTripPhoto(path);
      if (!mounted || id != widget.driverId) return;
      setState(() => _bytes = bytes);
    } catch (_) {
      // Sin foto del vehículo la tarjeta queda igual que antes.
    }
  }

  @override
  Widget build(BuildContext context) {
    final bytes = _bytes;
    if (bytes == null) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: TripTappablePhoto(
        onTap: () => showTripPhotoViewer(
          context,
          title: 'Vehículo asignado',
          icon: Icons.two_wheeler_rounded,
          caption: widget.caption,
          bytes: bytes,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: SizedBox(
            width: widget.size,
            height: widget.size,
            child: Image.memory(
              bytes,
              fit: BoxFit.cover,
              alignment: Alignment.topCenter,
            ),
          ),
        ),
      ),
    );
  }
}
