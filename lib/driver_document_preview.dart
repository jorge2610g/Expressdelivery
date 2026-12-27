import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'core/supabase_client.dart';
import 'driver_photo_upload.dart';

/// Resuelve un enlace temporal para un archivo del bucket driver-onboarding.
typedef DriverDocumentUrlResolver = Future<String> Function(String path);

final Map<String, ({String url, DateTime at})> _signedUrlCache = {};

/// Reutiliza el enlace firmado unos minutos para que las miniaturas no
/// parpadeen ni queden vacías al recargar la pantalla.
Future<String> _signedDocumentUrl(String path) async {
  final hit = _signedUrlCache[path];
  if (hit != null &&
      DateTime.now().difference(hit.at) < const Duration(minutes: 8)) {
    return hit.url;
  }
  final url =
      await supabase.storage.from('driver-onboarding').createSignedUrl(path, 600);
  _signedUrlCache[path] = (url: url, at: DateTime.now());
  return url;
}

/// Solo las imágenes se previsualizan; lo demás (PDF) se abre con el visor.
bool isDriverDocumentImagePath(String? path) {
  final lower = (path ?? '').toLowerCase().split('?').first;
  return lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.png') ||
      lower.endsWith('.webp') ||
      lower.endsWith('.gif') ||
      lower.endsWith('.heic');
}

/// Un archivo de un documento, listo para mostrar en el visor.
class DriverDocumentPreviewItem {
  final String title;
  final String path;
  final String statusLabel;
  final Color statusColor;
  final String? rejectionReason;
  final VoidCallback? onReplace;

  const DriverDocumentPreviewItem({
    required this.title,
    required this.path,
    required this.statusLabel,
    required this.statusColor,
    this.rejectionReason,
    this.onReplace,
  });
}

/// Barra de resumen: «1 de 7 documentos aprobados».
class DriverDocumentsSummaryBar extends StatelessWidget {
  final int approved;
  final int total;

  const DriverDocumentsSummaryBar({
    super.key,
    required this.approved,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final value = total <= 0 ? 0.0 : approved / total;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$approved de $total documentos aprobados',
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: value,
              minHeight: 8,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
          ),
        ],
      ),
    );
  }
}

/// Miniatura de un archivo del conductor. Si no es imagen, muestra un ícono.
class DriverDocumentThumbnail extends StatefulWidget {
  final String? path;
  final IconData emptyIcon;
  final double size;
  final DriverDocumentUrlResolver? resolver;

  const DriverDocumentThumbnail({
    super.key,
    required this.path,
    required this.emptyIcon,
    this.size = 56,
    this.resolver,
  });

  @override
  State<DriverDocumentThumbnail> createState() =>
      _DriverDocumentThumbnailState();
}

class _DriverDocumentThumbnailState extends State<DriverDocumentThumbnail> {
  Future<String>? _url;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant DriverDocumentThumbnail oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _load();
  }

  void _load() {
    final path = widget.path;
    _url = path != null && path.isNotEmpty && isDriverDocumentImagePath(path)
        ? (widget.resolver ?? _signedDocumentUrl)(path)
        : null;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final path = widget.path;
    final has = path != null && path.isNotEmpty;
    Widget inner;
    if (!has) {
      inner = Icon(widget.emptyIcon, color: scheme.onSurfaceVariant);
    } else if (!isDriverDocumentImagePath(path)) {
      inner = Icon(Icons.insert_drive_file_outlined, color: scheme.primary);
    } else {
      inner = FutureBuilder<String>(
        future: _url,
        builder: (context, snap) {
          if (snap.hasError) {
            return Icon(Icons.broken_image_outlined,
                color: scheme.onSurfaceVariant);
          }
          if (!snap.hasData) {
            return Icon(widget.emptyIcon, color: scheme.onSurfaceVariant);
          }
          final extent = driverThumbnailCacheExtent(widget.size);
          return Image(
            // Se decodifica al doble del tamaño visible (conservando la
            // proporción), no la foto completa.
            image: ResizeImage(
              NetworkImage(snap.data!),
              width: extent,
              height: extent,
              policy: ResizeImagePolicy.fit,
            ),
            width: widget.size,
            height: widget.size,
            fit: BoxFit.cover,
            frameBuilder: (_, child, frame, sync) => sync || frame != null
                ? child
                : Icon(widget.emptyIcon, color: scheme.onSurfaceVariant),
            errorBuilder: (_, __, ___) => Icon(
              Icons.broken_image_outlined,
              color: scheme.onSurfaceVariant,
            ),
          );
        },
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: widget.size,
        height: widget.size,
        alignment: Alignment.center,
        color: scheme.surfaceContainerHighest,
        child: inner,
      ),
    );
  }
}

/// Fila de un archivo del conductor: miniatura, estado, «Ver» y la acción de
/// cargar/reemplazar. La usan los formularios de cada documento.
class DriverDocumentSlotRow extends StatelessWidget {
  final String label;
  final String? path;
  final IconData emptyIcon;
  final String statusLabel;
  final Color statusColor;
  final String? reason;
  final String actionLabel;
  final bool primaryAction;
  final VoidCallback? onAction;
  final VoidCallback? onView;

  const DriverDocumentSlotRow({
    super.key,
    required this.label,
    required this.path,
    required this.emptyIcon,
    required this.statusLabel,
    required this.statusColor,
    required this.actionLabel,
    required this.primaryAction,
    this.reason,
    this.onAction,
    this.onView,
  });

  @override
  Widget build(BuildContext context) {
    final has = path != null && path!.isNotEmpty;
    final shape = const StadiumBorder();
    final action = primaryAction
        ? FilledButton(
            onPressed: onAction,
            style: FilledButton.styleFrom(
                minimumSize: const Size(0, 44), shape: shape),
            child: Text(actionLabel),
          )
        : OutlinedButton(
            onPressed: onAction,
            style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 44), shape: shape),
            child: Text(actionLabel),
          );
    final view = has
        ? TextButton(
            onPressed: onView,
            style: TextButton.styleFrom(minimumSize: const Size(48, 44)),
            child: const Text('Ver'),
          )
        : null;
    // Con motivo, letra grande o pantalla angosta, los botones bajan para no
    // aplastar el texto.
    final below = (has && primaryAction) ||
        (reason?.isNotEmpty ?? false) ||
        MediaQuery.textScalerOf(context).scale(1) > 1.15 ||
        MediaQuery.sizeOf(context).width < 380;
    final row = Row(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: has ? onView : null,
            child: DriverDocumentThumbnail(path: path, emptyIcon: emptyIcon),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(
                  statusLabel,
                  style: TextStyle(
                    color: statusColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (reason != null && reason!.isNotEmpty)
                  Text('Motivo: $reason',
                      style: const TextStyle(fontSize: 12)),
              ],
            ),
          ),
          if (!below) ...[if (view != null) view, action],
        ],
      );
    return Padding(
      padding: EdgeInsets.only(top: below ? 12 : 8),
      child: below
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                row,
                const SizedBox(height: 8),
                Row(children: [
                  if (view != null) ...[view, const SizedBox(width: 8)],
                  Expanded(child: action),
                ]),
              ],
            )
          : row,
    );
  }
}

/// Abre el visor de pantalla completa con zoom y tira de miniaturas.
Future<void> showDriverDocumentPreview(
  BuildContext context, {
  required List<DriverDocumentPreviewItem> items,
  int initialIndex = 0,
  DriverDocumentUrlResolver? resolver,
}) {
  if (items.isEmpty) return Future<void>.value();
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => DriverDocumentPreviewPage(
        items: items,
        initialIndex: initialIndex.clamp(0, items.length - 1),
        resolver: resolver,
      ),
    ),
  );
}

class DriverDocumentPreviewPage extends StatefulWidget {
  final List<DriverDocumentPreviewItem> items;
  final int initialIndex;
  final DriverDocumentUrlResolver? resolver;

  const DriverDocumentPreviewPage({
    super.key,
    required this.items,
    this.initialIndex = 0,
    this.resolver,
  });

  @override
  State<DriverDocumentPreviewPage> createState() =>
      _DriverDocumentPreviewPageState();
}

class _DriverDocumentPreviewPageState extends State<DriverDocumentPreviewPage> {
  final TransformationController _zoom = TransformationController();
  late int _index = widget.initialIndex;
  Future<String>? _url;
  double _scale = 1;

  DriverDocumentPreviewItem get _current => widget.items[_index];

  @override
  void initState() {
    super.initState();
    _zoom.addListener(() {
      final next = _zoom.value.getMaxScaleOnAxis();
      if ((next - _scale).abs() > .01 && mounted) {
        setState(() => _scale = next);
      }
    });
    _loadCurrent();
  }

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  void _loadCurrent() {
    final path = _current.path;
    _url = (widget.resolver ?? _signedDocumentUrl)(path);
    _zoom.value = Matrix4.identity();
  }

  void _select(int next) {
    if (next == _index) return;
    setState(() {
      _index = next;
      _loadCurrent();
    });
  }

  void _zoomBy(double factor) {
    final target = (_scale * factor).clamp(1.0, 4.0);
    _zoom.value = Matrix4.diagonal3Values(target, target, 1);
  }

  Future<void> _openExternal() async {
    try {
      final url = await _url;
      if (url == null) return;
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No se pudo abrir el archivo.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = _current;
    final isImage = isDriverDocumentImagePath(item.path);
    return Scaffold(
      backgroundColor: const Color(0xFF101418),
      appBar: AppBar(
        backgroundColor: const Color(0xFF101418),
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
            ),
            Text(
              item.statusLabel,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: Color.lerp(item.statusColor, Colors.white, .45),
              ),
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: isImage
                        ? FutureBuilder<String>(
                            key: ValueKey(item.path),
                            future: _url,
                            builder: (context, snap) {
                              if (snap.hasError) {
                                return _message(
                                  Icons.broken_image_outlined,
                                  'No se pudo cargar la imagen.',
                                );
                              }
                              if (!snap.hasData) {
                                return const Center(
                                  child: CircularProgressIndicator(),
                                );
                              }
                              return InteractiveViewer(
                                transformationController: _zoom,
                                minScale: 1,
                                maxScale: 4,
                                child: Center(
                                  child: Image.network(
                                    snap.data!,
                                    fit: BoxFit.contain,
                                    cacheWidth: kDriverViewerCacheWidth,
                                    errorBuilder: (_, __, ___) => _message(
                                      Icons.broken_image_outlined,
                                      'No se pudo cargar la imagen.',
                                    ),
                                  ),
                                ),
                              );
                            },
                          )
                        : _message(
                            Icons.insert_drive_file_outlined,
                            'Este archivo no es una imagen.',
                            action: FilledButton(
                              onPressed: _openExternal,
                              child: const Text('Abrir archivo'),
                            ),
                          ),
                  ),
                  if (isImage)
                    Positioned(
                      right: 12,
                      bottom: 12,
                      child: Row(
                        children: [
                          IconButton.filledTonal(
                            tooltip: 'Alejar',
                            onPressed: _scale > 1.01 ? () => _zoomBy(1 / 1.5) : null,
                            icon: const Icon(Icons.remove_rounded),
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              '${(_scale * 100).round()}%',
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          IconButton.filledTonal(
                            tooltip: 'Acercar',
                            onPressed: _scale < 3.99 ? () => _zoomBy(1.5) : null,
                            icon: const Icon(Icons.add_rounded),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            if (item.rejectionReason != null &&
                item.rejectionReason!.isNotEmpty)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFF7A271A),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Motivo: ${item.rejectionReason}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
            if (widget.items.length > 1)
              SizedBox(
                height: 76,
                child: ListView.separated(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  scrollDirection: Axis.horizontal,
                  itemCount: widget.items.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final selected = i == _index;
                    return Semantics(
                      button: true,
                      selected: selected,
                      label: widget.items[i].title,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => _select(i),
                        child: Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              width: 2,
                              color: selected
                                  ? const Color(0xFF4F8DF5)
                                  : Colors.transparent,
                            ),
                          ),
                          child: Opacity(
                            opacity: selected ? 1 : .7,
                            child: DriverDocumentThumbnail(
                              path: widget.items[i].path,
                              emptyIcon: Icons.image_outlined,
                              size: 48,
                              resolver: widget.resolver,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: item.onReplace == null
                          ? null
                          : () {
                              final replace = item.onReplace!;
                              Navigator.of(context).pop();
                              replace();
                            },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white54),
                        minimumSize: const Size.fromHeight(48),
                        shape: const StadiumBorder(),
                      ),
                      child: const Text('Reemplazar foto'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: FilledButton.styleFrom(
                        minimumSize: const Size.fromHeight(48),
                        shape: const StadiumBorder(),
                      ),
                      child: const Text('Listo'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _message(IconData icon, String text, {Widget? action}) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white70, size: 48),
          const SizedBox(height: 8),
          Text(text, style: const TextStyle(color: Colors.white70)),
          if (action != null) ...[const SizedBox(height: 12), action],
        ],
      ),
    );
  }
}
