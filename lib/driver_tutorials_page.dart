import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:video_player/video_player.dart';

import 'design/express_skeleton.dart';
import 'friendly_app_error.dart';
import 'services/express_service.dart';
import 'design/passenger_palette.dart';
import 'driver_home_pieces.dart';
import 'driver_notice_sheet.dart';

/// Categorías de los tutoriales (las mismas que valida el servidor).
const Map<String, String> tutorialCategories = <String, String>{
  'primeros_pasos': 'Primeros pasos',
  'viajes': 'Viajes',
  'billetera': 'Billetera',
  'seguridad': 'Seguridad',
  'general': 'General',
};

String tutorialCategoryLabel(String? key) =>
    tutorialCategories[key] ?? tutorialCategories['general']!;

/// «2:40» o «1:05:10».
String formatTutorialDuration(int? seconds) {
  if (seconds == null || seconds < 0) return '';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  final ss = s.toString().padLeft(2, '0');
  if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
  return '$m:$ss';
}

class DriverTutorial {
  final String id;
  final String title;
  final String description;
  final List<String> steps;
  final String category;
  final String videoPath;
  final String? thumbnailPath;
  final int? durationSeconds;
  final int progressSeconds;
  final bool completed;
  final bool isNew;
  final bool required;
  final int sortOrder;
  final String? createdAt;

  const DriverTutorial({
    required this.id,
    required this.title,
    required this.description,
    required this.steps,
    required this.category,
    required this.videoPath,
    required this.thumbnailPath,
    required this.durationSeconds,
    required this.progressSeconds,
    required this.completed,
    required this.isNew,
    this.required = false,
    this.sortOrder = 0,
    this.createdAt,
  });

  factory DriverTutorial.fromJson(Map<String, dynamic> j) {
    int? asInt(Object? v) => v is num ? v.toInt() : int.tryParse('$v');
    return DriverTutorial(
      id: '${j['id']}',
      title: '${j['title'] ?? ''}',
      description: '${j['description'] ?? ''}'.trim(),
      steps: (j['steps'] is List)
          ? (j['steps'] as List).map((e) => '$e').toList()
          : const <String>[],
      category: '${j['category'] ?? 'general'}',
      videoPath: '${j['video_path'] ?? ''}',
      thumbnailPath: j['thumbnail_path']?.toString(),
      durationSeconds: asInt(j['duration_seconds']),
      progressSeconds: asInt(j['progress_seconds']) ?? 0,
      completed: j['completed'] == true,
      isNew: j['is_new'] == true,
      required: j['required'] == true,
      sortOrder: asInt(j['sort_order']) ?? 0,
      createdAt: j['created_at']?.toString(),
    );
  }

  /// Fracción vista (0 a 1) para la barra de progreso.
  double get progressFraction {
    final d = durationSeconds;
    if (completed) return 1;
    if (d == null || d <= 0) return 0;
    return (progressSeconds / d).clamp(0.0, 1.0);
  }
}

/// Secuencia que ve el conductor: filtrada por categoría y en el orden que
/// fija el propietario en el panel (`sort_order`); desempate por fecha de
/// creación (más reciente primero), título y posición original.
List<DriverTutorial> driverTutorialSequence(
  List<DriverTutorial> all,
  String category,
) {
  final indexed = <MapEntry<int, DriverTutorial>>[
    for (var i = 0; i < all.length; i++)
      if (category == 'all' || all[i].category == category) MapEntry(i, all[i]),
  ];
  indexed.sort((a, b) {
    final x = a.value, y = b.value;
    if (x.required != y.required) return x.required ? -1 : 1;
    var c = x.sortOrder.compareTo(y.sortOrder);
    if (c != 0) return c;
    // createdAt descendente; null = el más antiguo (va después).
    final xd = x.createdAt, yd = y.createdAt;
    if (xd != null && yd != null) {
      c = yd.compareTo(xd);
      if (c != 0) return c;
    } else if (xd != null) {
      return -1;
    } else if (yd != null) {
      return 1;
    }
    c = x.title.compareTo(y.title);
    if (c != 0) return c;
    return a.key.compareTo(b.key);
  });
  return [for (final e in indexed) e.value];
}

/// Contador de videos nuevos que comparten el botón flotante y el menú.
class DriverTutorialsBadge {
  static final ValueNotifier<int> newCount = ValueNotifier<int>(0);
  static final ValueNotifier<int> total = ValueNotifier<int>(0);

  static Future<void> refresh(ExpressService service) async {
    try {
      final data = await service.driverTutorials();
      final items = data['items'];
      total.value = items is List ? items.length : 0;
      final n = data['new_count'];
      newCount.value = n is num ? n.toInt() : 0;
    } catch (_) {
      // Sin red o sin sesión: el botón simplemente no aparece.
    }
  }
}

void openDriverTutorials(BuildContext context, ExpressService service,
    {bool mustWatch = false}) {
  Navigator.push(
    context,
    MaterialPageRoute<void>(
      builder: (_) =>
          DriverTutorialsPage(service: service, mustWatch: mustWatch),
    ),
  ).then((_) => DriverTutorialsBadge.refresh(service));
}

/// Compuerta al conectarse: true si el conductor puede conectarse. Si faltan
/// videos obligatorios, abre Tutoriales y devuelve false. Si no se puede
/// verificar (sin red o función no disponible) no bloquea.
Future<bool> driverTutorialGateAllows(
    BuildContext context, ExpressService service) async {
  Map<String, dynamic> gate;
  try {
    gate = await service.driverTutorialGate();
  } catch (_) {
    return true;
  }
  if (gate['blocked'] != true) return true;
  if (!context.mounted) return false;
  final pending = gate['pending'];
  final missing = pending is List ? pending.length : 0;
  final open = await showDriverNotice(
    context,
    icon: Icons.school_rounded,
    title: 'Te faltan videos obligatorios',
    message: 'Para conectarte debes ver completos los videos obligatorios.'
        '${missing == 0 ? '' : missing == 1 ? ' Te falta 1.' : ' Te faltan $missing.'}',
    primaryLabel: 'Ver tutoriales',
  );
  if (open && context.mounted) {
    openDriverTutorials(context, service, mustWatch: true);
  }
  return false;
}

/// Botón flotante del inicio del conductor. Solo aparece si hay videos para su zona.
class DriverTutorialsFab extends StatefulWidget {
  final ExpressService service;
  const DriverTutorialsFab({super.key, required this.service});

  @override
  State<DriverTutorialsFab> createState() => _DriverTutorialsFabState();
}

class _DriverTutorialsFabState extends State<DriverTutorialsFab> {
  @override
  void initState() {
    super.initState();
    unawaited(DriverTutorialsBadge.refresh(widget.service));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<int>(
      valueListenable: DriverTutorialsBadge.total,
      builder: (context, total, _) {
        if (total == 0) return const SizedBox.shrink();
        return ValueListenableBuilder<int>(
          valueListenable: DriverTutorialsBadge.newCount,
          builder: (context, fresh, _) {
            return DriverFloatPill(
              key: const ValueKey('driver-tutorials-fab'),
              padding: const EdgeInsets.fromLTRB(12, 0, 8, 0),
              onTap: () => openDriverTutorials(context, widget.service),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.school_rounded,
                      size: 22, color: PassengerPalette.accent(context)),
                  const SizedBox(width: 7),
                  Text(
                    'Tutoriales',
                    style: TextStyle(
                      color: PassengerPalette.text(context),
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (fresh > 0) ...[
                    const SizedBox(width: 7),
                    Container(
                      constraints:
                          const BoxConstraints(minWidth: 24, minHeight: 24),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: PassengerPalette.red,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '$fresh',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ] else
                    const SizedBox(width: 6),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

typedef TutorialsLoader = Future<List<DriverTutorial>> Function();
typedef TutorialUrlResolver = Future<Map<String, String>> Function(
    List<String> paths);

class DriverTutorialsPage extends StatefulWidget {
  final ExpressService? service;
  // Para pruebas: permiten no depender del servidor.
  final TutorialsLoader? loader;
  final TutorialUrlResolver? urlResolver;
  // Viene de intentar conectarse sin haber visto los videos obligatorios.
  final bool mustWatch;

  const DriverTutorialsPage({
    super.key,
    this.service,
    this.loader,
    this.urlResolver,
    this.mustWatch = false,
  });

  @override
  State<DriverTutorialsPage> createState() => _DriverTutorialsPageState();
}

class _DriverTutorialsPageState extends State<DriverTutorialsPage> {
  late Future<List<DriverTutorial>> _future = _load();
  Map<String, String> _thumbs = const <String, String>{};
  String _category = 'all';

  Future<List<DriverTutorial>> _load() async {
    final loader = widget.loader;
    final list = loader != null
        ? await loader()
        : await _fromService();
    final paths = <String>[
      for (final t in list)
        if (t.thumbnailPath != null && t.thumbnailPath!.isNotEmpty)
          t.thumbnailPath!,
    ];
    if (paths.isNotEmpty) {
      try {
        final resolver = widget.urlResolver ??
            (List<String> p) => widget.service!.tutorialSignedUrls(p);
        final urls = await resolver(paths);
        if (mounted) setState(() => _thumbs = urls);
      } catch (_) {}
    }
    return list;
  }

  Future<List<DriverTutorial>> _fromService() async {
    final data = await widget.service!.driverTutorials();
    final items = data['items'];
    if (items is! List) return const <DriverTutorial>[];
    return items
        .whereType<Map>()
        .map((e) => DriverTutorial.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// Abre el reproductor y encadena «Siguiente» (el reproductor se cierra
  /// devolviendo el índice siguiente). Al terminar la cadena se recarga la lista.
  Future<void> _open(List<DriverTutorial> seq, int index) async {
    var i = index;
    while (true) {
      final r = await Navigator.push<int>(
        context,
        MaterialPageRoute<int>(
          builder: (_) => DriverTutorialPlayerPage(
            service: widget.service,
            tutorial: seq[i],
            sequence: seq,
            index: i,
          ),
        ),
      );
      if (!mounted) return;
      if (r != null && r >= 0 && r < seq.length) {
        i = r;
        continue;
      }
      break;
    }
    setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Tutoriales')),
      body: FutureBuilder<List<DriverTutorial>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const ExpressSkeleton(ExpressSkeletonKind.cards);
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(friendlyAppError(snap.error!),
                        textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => setState(() => _future = _load()),
                      child: const Text('Reintentar'),
                    ),
                  ],
                ),
              ),
            );
          }
          final all = snap.data ?? const <DriverTutorial>[];
          if (all.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'Todavía no hay tutoriales para tu zona.',
                  textAlign: TextAlign.center,
                ),
              ),
            );
          }
          final cats = <String>[
            for (final k in tutorialCategories.keys)
              if (all.any((t) => t.category == k)) k,
          ];
          final shown = driverTutorialSequence(all, _category);
          final pendingRequired =
              all.where((t) => t.required && !t.completed).length;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            children: [
              if (pendingRequired > 0)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    widget.mustWatch
                        ? 'Para conectarte debes ver completos los videos '
                            'obligatorios. Te faltan $pendingRequired.'
                        : 'Tienes $pendingRequired video(s) obligatorio(s) '
                            'pendiente(s) de ver completo.',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onErrorContainer,
                    ),
                  ),
                ),
              SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    _chip('Todos', 'all'),
                    for (final k in cats) _chip(tutorialCategoryLabel(k), k),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              for (var i = 0; i < shown.length; i++)
                _card(context, shown[i], shown, i),
            ],
          );
        },
      ),
    );
  }

  Widget _chip(String label, String key) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: _category == key,
          onSelected: (_) => setState(() => _category = key),
        ),
      );

  Widget _card(
      BuildContext context, DriverTutorial t, List<DriverTutorial> seq, int index) {
    final scheme = Theme.of(context).colorScheme;
    final thumb = t.thumbnailPath == null ? null : _thumbs[t.thumbnailPath];
    return Card(
      key: ValueKey('tutorial-${t.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(seq, index),
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            children: [
              SizedBox(
                width: 120,
                child: AspectRatio(
                  aspectRatio: 16 / 10,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Container(
                          color: scheme.primaryContainer,
                          child: thumb == null
                              ? (widget.service != null &&
                                      (t.thumbnailPath == null ||
                                          t.thumbnailPath!.isEmpty)
                                  ? _VideoFrameCover(
                                      service: widget.service!,
                                      videoPath: t.videoPath,
                                      fallbackColor:
                                          scheme.onPrimaryContainer,
                                    )
                                  : Icon(Icons.play_circle_fill_rounded,
                                      size: 34,
                                      color: scheme.onPrimaryContainer))
                              : Image.network(thumb,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, __, ___) => Icon(
                                      Icons.play_circle_fill_rounded,
                                      size: 34,
                                      color: scheme.onPrimaryContainer)),
                        ),
                        if (t.durationSeconds != null)
                          Positioned(
                            right: 4,
                            bottom: 4,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: Colors.black87,
                                borderRadius: BorderRadius.circular(5),
                              ),
                              child: Text(
                                formatTutorialDuration(t.durationSeconds),
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 10),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(t.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 14)),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _pill(
                            t.required ? 'Obligatorio' : 'Opcional',
                            t.required
                                ? scheme.errorContainer
                                : scheme.surfaceContainerHighest,
                            t.required
                                ? scheme.onErrorContainer
                                : scheme.onSurfaceVariant),
                        if (t.isNew)
                          _pill('Nuevo', scheme.primaryContainer,
                              scheme.onPrimaryContainer),
                        if (t.completed)
                          _pill('Visto', scheme.secondaryContainer,
                              scheme.onSecondaryContainer)
                        else
                          _pill('Pendiente', scheme.tertiaryContainer,
                              scheme.onTertiaryContainer),
                        Text(tutorialCategoryLabel(t.category),
                            style: TextStyle(
                                fontSize: 12, color: scheme.onSurfaceVariant)),
                      ],
                    ),
                    if (t.progressFraction > 0) ...[
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                          value: t.progressFraction, minHeight: 3),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _pill(String text, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
        decoration:
            BoxDecoration(color: bg, borderRadius: BorderRadius.circular(99)),
        child: Text(text,
            style: TextStyle(
                color: fg, fontSize: 10, fontWeight: FontWeight.w800)),
      );
}

class DriverTutorialPlayerPage extends StatefulWidget {
  final ExpressService? service;
  final DriverTutorial tutorial;

  /// Lista mostrada (filtrada y ordenada) e índice de este video en ella.
  final List<DriverTutorial> sequence;
  final int index;

  const DriverTutorialPlayerPage({
    super.key,
    required this.service,
    required this.tutorial,
    this.sequence = const <DriverTutorial>[],
    this.index = 0,
  });

  DriverTutorial? get next =>
      index >= 0 &&
          index + 1 < sequence.length &&
          sequence[index].id == tutorial.id
      ? sequence[index + 1]
      : null;

  @override
  State<DriverTutorialPlayerPage> createState() =>
      _DriverTutorialPlayerPageState();
}

class _DriverTutorialPlayerPageState extends State<DriverTutorialPlayerPage> {
  void _goNext() {
    if (_popping) return;
    _popping = true;
    Navigator.pop(context, widget.index + 1);
  }

  VideoPlayerController? _controller;
  String? _error;
  bool _completed = false;
  bool _popping = false;
  int _lastSent = 0;
  DateTime _lastSentAt = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    _completed = widget.tutorial.completed;
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      final url = await widget.service!.tutorialSignedUrl(widget.tutorial.videoPath);
      final c = VideoPlayerController.networkUrl(Uri.parse(url));
      await c.initialize();
      final resume = widget.tutorial.progressSeconds;
      final total = c.value.duration.inSeconds;
      if (!_completed && resume > 3 && resume < total - 3) {
        await c.seekTo(Duration(seconds: resume));
      }
      c.addListener(_onTick);
      if (!mounted) {
        await c.dispose();
        return;
      }
      setState(() => _controller = c);
      await c.play();
    } catch (e) {
      if (mounted) setState(() => _error = friendlyAppError(e));
    }
  }

  void _onTick() {
    final c = _controller;
    if (c == null) return;
    final v = c.value;
    final pos = v.position.inSeconds;
    final total = v.duration.inSeconds;
    if (total > 0 && pos >= total - 1 && !_completed) {
      _completed = true;
      unawaited(_report(pos, true));
      if (mounted) setState(() {});
      return;
    }
    if (v.isPlaying &&
        DateTime.now().difference(_lastSentAt) > const Duration(seconds: 15)) {
      unawaited(_report(pos, false));
    }
  }

  Future<void> _report(int seconds, bool completed) async {
    _lastSent = seconds;
    _lastSentAt = DateTime.now();
    try {
      await widget.service?.driverTutorialProgress(
        widget.tutorial.id,
        seconds,
        completed,
      );
    } catch (_) {}
  }

  Future<void> _openFullscreen(VideoPlayerController c) async {
    if (!c.value.isInitialized) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) =>
            _TutorialFullscreenPage(controller: c, title: widget.tutorial.title),
      ),
    );
  }

  @override
  void dispose() {
    final c = _controller;
    if (c != null) {
      final pos = c.value.position.inSeconds;
      if (pos != _lastSent) unawaited(_report(pos, _completed));
      c.removeListener(_onTick);
      unawaited(c.dispose());
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.tutorial;
    final c = _controller;
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Tutorial')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: AspectRatio(
              aspectRatio: c != null && c.value.isInitialized
                  ? c.value.aspectRatio
                  : 16 / 9,
              child: Container(
                color: Colors.black,
                child: _error != null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(_error!,
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.white)),
                        ),
                      )
                    : c == null
                        ? const Center(child: CircularProgressIndicator())
                        : Stack(
                            alignment: Alignment.center,
                            children: [
                              VideoPlayer(c),
                              ValueListenableBuilder<VideoPlayerValue>(
                                valueListenable: c,
                                builder: (context, v, _) => GestureDetector(
                                  behavior: HitTestBehavior.opaque,
                                  onTap: () =>
                                      v.isPlaying ? c.pause() : c.play(),
                                  child: AnimatedOpacity(
                                    opacity: v.isPlaying ? 0 : 1,
                                    duration: const Duration(milliseconds: 150),
                                    child: const CircleAvatar(
                                      radius: 28,
                                      backgroundColor: Colors.white70,
                                      child: Icon(Icons.play_arrow_rounded,
                                          size: 34, color: Colors.black),
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 0,
                                child: VideoProgressIndicator(
                                  c,
                                  allowScrubbing: true,
                                  padding: const EdgeInsets.only(top: 12),
                                ),
                              ),
                              Positioned(
                                right: 4,
                                bottom: 6,
                                child: Tooltip(
                                  message: 'Pantalla completa',
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => _openFullscreen(c),
                                    child: Padding(
                                      padding: const EdgeInsets.all(4),
                                      child: Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: Colors.black
                                              .withValues(alpha: 0.55),
                                          borderRadius:
                                              BorderRadius.circular(9),
                                        ),
                                        child: const Icon(
                                            Icons.fullscreen_rounded,
                                            color: Colors.white),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(t.title,
              style:
                  const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 4),
          Text(tutorialCategoryLabel(t.category),
              style: TextStyle(color: scheme.onSurfaceVariant)),
          if (t.description.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(t.description),
          ],
          if (t.steps.isNotEmpty) ...[
            const SizedBox(height: 14),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('En este video',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    for (var i = 0; i < t.steps.length; i++)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2),
                        child: Text('${i + 1}. ${t.steps[i]}'),
                      ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          // El video se marca como visto solo al terminar; no hay botón manual.
          Chip(
            avatar: Icon(
              _completed
                  ? Icons.check_circle_rounded
                  : Icons.hourglass_bottom_rounded,
              size: 18,
            ),
            label: Text(_completed
                ? 'Visto completo'
                : 'Pendiente: se marca solo al terminar el video'),
          ),
          if (widget.next != null) ...[
            const SizedBox(height: 8),
            if (_completed)
              FilledButton(
                onPressed: _goNext,
                child: Text('Siguiente: ${widget.next!.title}'),
              )
            else ...[
              OutlinedButton(
                onPressed: _goNext,
                child: Text('Saltar a: ${widget.next!.title}'),
              ),
              const SizedBox(height: 4),
              Text(
                'Este video cuenta como visto solo si lo terminas',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
              ),
            ],
          ],
        ],
      ),
    );
  }
}


/// Pantalla completa del video. Usa el MISMO controlador del reproductor
/// (no lo crea ni lo libera) para que el progreso y el marcado de «visto»
/// del estado padre sigan funcionando.
class _TutorialFullscreenPage extends StatefulWidget {
  final VideoPlayerController controller;
  final String title;
  const _TutorialFullscreenPage({required this.controller, required this.title});

  @override
  State<_TutorialFullscreenPage> createState() =>
      _TutorialFullscreenPageState();
}

class _TutorialFullscreenPageState extends State<_TutorialFullscreenPage> {
  bool _showControls = true;
  bool _closing = false;
  Timer? _hideTimer;

  VideoPlayerController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    if (!kIsWeb) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      SystemChrome.setPreferredOrientations(
        _c.value.aspectRatio > 1
            ? <DeviceOrientation>[
                DeviceOrientation.landscapeLeft,
                DeviceOrientation.landscapeRight,
              ]
            : <DeviceOrientation>[DeviceOrientation.portraitUp],
      );
    }
    _c.addListener(_onVideoTick);
    _scheduleHide();
  }

  void _onVideoTick() {
    final v = _c.value;
    final total = v.duration.inSeconds;
    if (!_closing && total > 0 && v.position.inSeconds >= total - 1) {
      _close();
    }
  }

  void _close() {
    if (_closing) return;
    _closing = true;
    if (mounted) Navigator.of(context).maybePop();
  }

  void _scheduleHide() {
    _hideTimer?.cancel();
    if (_showControls && _c.value.isPlaying) {
      _hideTimer = Timer(const Duration(seconds: 3), () {
        if (mounted) setState(() => _showControls = false);
      });
    }
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    _scheduleHide();
  }

  void _togglePlay() {
    if (_c.value.isPlaying) {
      _c.pause();
      _hideTimer?.cancel();
    } else {
      _c.play();
      _scheduleHide();
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _c.removeListener(_onVideoTick);
    if (!kIsWeb) {
      // La app no fija orientación al arrancar: lista vacía = valor del sistema.
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      SystemChrome.setPreferredOrientations(<DeviceOrientation>[]);
    }
    super.dispose();
  }

  String _fmt(Duration d) {
    final s = d.inSeconds;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggleControls,
              child: Center(
                child: AspectRatio(
                  aspectRatio: c.value.aspectRatio,
                  child: VideoPlayer(c),
                ),
              ),
            ),
          ),
          if (_showControls) ...[
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.black87, Colors.transparent],
                  ),
                ),
                child: SafeArea(
                  bottom: false,
                  child: Row(
                    children: [
                      IconButton(
                        tooltip: 'Salir de pantalla completa',
                        icon: const Icon(Icons.close_rounded,
                            color: Colors.white),
                        onPressed: _close,
                      ),
                      Expanded(
                        child: Text(
                          widget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 16),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.bottomCenter,
                    end: Alignment.topCenter,
                    colors: [Colors.black87, Colors.transparent],
                  ),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 24, 12, 4),
                    child: ValueListenableBuilder<VideoPlayerValue>(
                      valueListenable: c,
                      builder: (context, v, _) => Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          VideoProgressIndicator(
                            c,
                            allowScrubbing: true,
                            colors: const VideoProgressColors(
                              playedColor: Colors.red,
                              bufferedColor: Colors.white38,
                              backgroundColor: Colors.white24,
                            ),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                          ),
                          Row(
                            children: [
                              IconButton(
                                tooltip: v.isPlaying ? 'Pausar' : 'Reproducir',
                                icon: Icon(
                                  v.isPlaying
                                      ? Icons.pause_rounded
                                      : Icons.play_arrow_rounded,
                                  color: Colors.white,
                                  size: 30,
                                ),
                                onPressed: _togglePlay,
                              ),
                              Text(
                                '${_fmt(v.position)} / ${_fmt(v.duration)}',
                                style: const TextStyle(color: Colors.white),
                              ),
                              const Spacer(),
                              IconButton(
                                tooltip: 'Salir de pantalla completa',
                                icon: const Icon(
                                    Icons.fullscreen_exit_rounded,
                                    color: Colors.white),
                                onPressed: _close,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}


/// Portada automática: si el tutorial no tiene foto de portada, se muestra un
/// cuadro del propio video (alrededor del segundo 1) con el botón de play.
class _VideoFrameCover extends StatefulWidget {
  final ExpressService service;
  final String videoPath;
  final Color fallbackColor;
  const _VideoFrameCover({
    required this.service,
    required this.videoPath,
    required this.fallbackColor,
  });

  @override
  State<_VideoFrameCover> createState() => _VideoFrameCoverState();
}

class _VideoFrameCoverState extends State<_VideoFrameCover> {
  VideoPlayerController? _controller;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    try {
      final urls = await widget.service.tutorialSignedUrls([widget.videoPath]);
      final url = urls[widget.videoPath];
      if (url == null || !mounted) return;
      final c = VideoPlayerController.networkUrl(
        Uri.parse(url),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
      _controller = c;
      await c.initialize();
      await c.setVolume(0);
      final total = c.value.duration;
      final at = total > const Duration(seconds: 2)
          ? const Duration(seconds: 1)
          : Duration.zero;
      await c.seekTo(at);
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      // Sin portada: queda el botón de play.
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    return Stack(
      fit: StackFit.expand,
      alignment: Alignment.center,
      children: [
        if (_ready && c != null)
          FittedBox(
            fit: BoxFit.cover,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: c.value.size.width,
              height: c.value.size.height,
              child: VideoPlayer(c),
            ),
          ),
        Center(
          child: Icon(
            Icons.play_circle_fill_rounded,
            size: 34,
            color: _ready ? Colors.white : widget.fallbackColor,
            shadows: _ready
                ? const [Shadow(blurRadius: 6, color: Colors.black54)]
                : null,
          ),
        ),
      ],
    );
  }
}
