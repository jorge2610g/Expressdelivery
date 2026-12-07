import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'driver_guided_camera_stub.dart'
    if (dart.library.html) 'driver_guided_camera_web.dart';
import 'driver_guided_camera_types.dart';

export 'driver_guided_camera_types.dart';

/// Qué foto se va a tomar.
enum DriverCaptureKind {
  /// Frente de un documento que también tiene reverso.
  documentFront,

  /// Reverso de un documento.
  documentBack,

  /// Documento de una sola foto.
  document,

  /// Foto de la cara (foto de perfil o selfie).
  face,
}

/// Por debajo de este brillo promedio (0 a 255) la foto se considera oscura.
const double kDriverDarkLumaThreshold = 50;

/// Brillo promedio (0 a 255) de una imagen en bytes RGBA.
double driverMeanLuma(Uint8List rgba) {
  final pixels = rgba.length ~/ 4;
  if (pixels == 0) return 0;
  var total = 0.0;
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    total += 0.299 * rgba[i] + 0.587 * rgba[i + 1] + 0.114 * rgba[i + 2];
  }
  return total / pixels;
}

bool driverPhotoIsTooDark(double luma) => luma < kDriverDarkLumaThreshold;

/// Brillo promedio de una foto (0 a 255), calculado sobre una miniatura.
/// Devuelve null si la imagen no se puede leer: en ese caso no se avisa nada.
Future<double?> driverPhotoBrightness(Uint8List bytes) async {
  try {
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 48);
    final frame = await codec.getNextFrame();
    final data = await frame.image.toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    frame.image.dispose();
    codec.dispose();
    if (data == null) return null;
    return driverMeanLuma(data.buffer.asUint8List());
  } catch (_) {
    return null;
  }
}

/// Abre el flujo de captura guiada y devuelve la foto elegida (ya reducida) o
/// null si el conductor salió sin tomarla.
Future<XFile?> showDriverGuidedCapture(
  BuildContext context, {
  required DriverCaptureKind kind,
  required String title,
  required String subject,
  required Future<XFile?> Function(ImageSource source) pickFallback,
  bool showPrep = true,
}) {
  return Navigator.of(context).push<XFile>(
    MaterialPageRoute<XFile>(
      fullscreenDialog: true,
      builder: (_) => DriverGuidedCapturePage(
        kind: kind,
        title: title,
        subject: subject,
        pickFallback: pickFallback,
        showPrep: showPrep,
      ),
    ),
  );
}

enum _Stage { prep, camera, review }

/// Captura guiada: preparación, cámara con marco y revisión de la foto.
/// La foto se saca con el botón (nunca sola).
class DriverGuidedCapturePage extends StatefulWidget {
  const DriverGuidedCapturePage({
    super.key,
    required this.kind,
    required this.title,
    required this.subject,
    required this.pickFallback,
    this.showPrep = true,
    this.openCamera,
    this.brightnessOf,
  });

  final DriverCaptureKind kind;

  /// Título de la pantalla («Frente del documento», «Foto de perfil»…).
  final String title;

  /// Nombre del documento que se muestra sobre la cámara.
  final String subject;

  /// Selector del sistema (cámara o galería). Se usa cuando la cámara en vivo
  /// no está disponible y para elegir de la galería.
  final Future<XFile?> Function(ImageSource source) pickFallback;

  /// Si es falso, abre la cámara directo (por ejemplo al subir de nuevo).
  final bool showPrep;

  /// Solo para pruebas: reemplaza la cámara del navegador.
  final DriverCameraOpener? openCamera;

  /// Solo para pruebas: reemplaza la lectura de brillo.
  final Future<double?> Function(Uint8List bytes)? brightnessOf;

  @override
  State<DriverGuidedCapturePage> createState() =>
      _DriverGuidedCapturePageState();
}

class _DriverGuidedCapturePageState extends State<DriverGuidedCapturePage> {
  late _Stage _stage;
  DriverCameraSession? _session;
  bool _opening = false;
  // La cámara en vivo no abrió: el botón usa la cámara del sistema (hace falta
  // un toque nuevo del conductor para que el navegador la deje abrir).
  bool _noLive = false;
  bool _shooting = false;
  XFile? _photo;
  Uint8List? _bytes;
  bool _dark = false;

  bool get _face => widget.kind == DriverCaptureKind.face;

  @override
  void initState() {
    super.initState();
    _stage = widget.showPrep ? _Stage.prep : _Stage.camera;
    if (!widget.showPrep) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openCamera());
    }
  }

  @override
  void dispose() {
    _session?.dispose();
    _session = null;
    super.dispose();
  }

  Future<void> _openCamera() async {
    if (!mounted) return;
    setState(() {
      _stage = _Stage.camera;
      _opening = true;
      _noLive = false;
    });
    _session?.dispose();
    _session = null;
    DriverCameraSession? session;
    try {
      session = await (widget.openCamera ?? openDriverBrowserCamera)(
        front: _face,
      );
    } catch (_) {
      session = null;
    }
    if (!mounted || _stage != _Stage.camera) {
      session?.dispose();
      return;
    }
    if (session == null) {
      // Sin cámara en vivo (permiso negado o no disponible): el botón abre la
      // cámara del sistema y la foto pasa igual a la revisión.
      setState(() {
        _opening = false;
        _noLive = true;
      });
      return;
    }
    setState(() {
      _session = session;
      _opening = false;
    });
  }

  Future<void> _useSystemPicker(ImageSource source) async {
    XFile? file;
    try {
      file = await widget.pickFallback(source);
    } catch (_) {
      file = null;
    }
    if (!mounted || file == null) return;
    await _review(file);
  }

  Future<void> _shoot() async {
    final session = _session;
    if (session == null || _shooting) return;
    setState(() => _shooting = true);
    XFile? file;
    try {
      file = await session.capture();
    } catch (_) {
      file = null;
    }
    if (!mounted) return;
    setState(() => _shooting = false);
    if (file == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo sacar la foto. Intenta de nuevo.'),
        ),
      );
      return;
    }
    await _review(file);
  }

  Future<void> _review(XFile file) async {
    Uint8List bytes;
    try {
      bytes = await file.readAsBytes();
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No se pudo abrir la foto. Intenta de nuevo.'),
        ),
      );
      return;
    }
    final luma = await (widget.brightnessOf ?? driverPhotoBrightness)(bytes);
    if (!mounted) return;
    _session?.dispose();
    setState(() {
      _session = null;
      _photo = file;
      _bytes = bytes;
      _dark = luma != null && driverPhotoIsTooDark(luma);
      _stage = _Stage.review;
    });
  }

  @override
  Widget build(BuildContext context) {
    switch (_stage) {
      case _Stage.prep:
        return _buildPrep(context);
      case _Stage.camera:
        return _buildCamera(context);
      case _Stage.review:
        return _buildReview(context);
    }
  }

  // ---- Preparación ----

  Widget _buildPrep(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final doc = !_face;
    final sub = switch (widget.kind) {
      DriverCaptureKind.documentFront ||
      DriverCaptureKind.documentBack => 'Vas a tomar el frente y el reverso.',
      DriverCaptureKind.document => 'Vas a tomar una foto de tu documento.',
      DriverCaptureKind.face => 'Vas a tomarte una foto de frente.',
    };
    final tips = doc
        ? const [
            (Icons.wb_sunny_outlined, 'Busca un lugar con buena luz'),
            (Icons.visibility_outlined, 'Que se lea todo el documento'),
            (Icons.do_not_disturb_alt_outlined, 'No uses capturas de pantalla'),
          ]
        : const [
            (Icons.wb_sunny_outlined, 'Busca un lugar con buena luz'),
            (Icons.face_retouching_off_outlined, 'Quítate gafas y gorra'),
            (Icons.sentiment_satisfied_alt_outlined, 'No cubras tu cara'),
          ];
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Volver',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                child: Column(
                  children: [
                    Container(
                      width: 120,
                      height: 120,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        doc
                            ? Icons.badge_outlined
                            : Icons.face_retouching_natural_rounded,
                        size: 60,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      doc ? 'Prepara tu documento' : 'Prepárate para la cámara',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      sub,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                    const SizedBox(height: 22),
                    for (final tip in tips)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Row(
                          children: [
                            Icon(tip.$1, color: scheme.primary),
                            const SizedBox(width: 14),
                            Expanded(child: Text(tip.$2)),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _openCamera,
                  child: const Padding(
                    padding: EdgeInsets.symmetric(vertical: 6),
                    child: Text('Continuar'),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Cámara ----

  Widget _buildCamera(BuildContext context) {
    final live = _session != null;
    final message = _opening
        ? 'Abriendo la cámara…'
        : _noLive
        ? 'No pudimos abrir la cámara. Toca el botón para tomar la foto.'
        : _face
        ? 'Coloca tu cara dentro del óvalo'
        : switch (widget.kind) {
            DriverCaptureKind.documentFront =>
              'Coloca el frente de tu documento en el marco',
            DriverCaptureKind.documentBack =>
              'Coloca el reverso de tu documento en el marco',
            _ => 'Coloca tu documento en el marco',
          };
    const white = Colors.white;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: white,
        elevation: 0,
        centerTitle: true,
        title: Text(widget.title),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Volver',
          onPressed: () {
            if (_photo != null) {
              _session?.dispose();
              _session = null;
              setState(() => _stage = _Stage.review);
            } else {
              Navigator.of(context).pop();
            }
          },
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, box) {
                  final room = (box.maxHeight - 170).clamp(80.0, 4000.0);
                  final Size frame;
                  if (_face) {
                    final h = room.clamp(120.0, 330.0);
                    frame = Size((h * 0.77).clamp(90.0, box.maxWidth - 48), h);
                  } else {
                    final w = (box.maxWidth - 48).clamp(120.0, 360.0);
                    final h = w / 1.586;
                    frame = h > room ? Size(room * 1.586, room) : Size(w, h);
                  }
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      if (live)
                        _session!.buildPreview()
                      else
                        const ColoredBox(color: Color(0xFF15151A)),
                      CustomPaint(
                        painter: _FramePainter(
                          oval: _face,
                          size: frame,
                          color: white,
                        ),
                      ),
                      Positioned(
                        top: 8,
                        left: 12,
                        right: 12,
                        child: Column(
                          children: [
                            if (!_face) _chip(widget.subject),
                            const SizedBox(height: 8),
                            if (_face)
                              const _CameraTips([
                                (Icons.wb_sunny_outlined, 'Buena luz'),
                                (
                                  Icons.face_retouching_off_outlined,
                                  'Sin gafas',
                                ),
                              ], row: true)
                            else
                              const _CameraTips([
                                (Icons.wb_sunny_outlined, 'Buena iluminación'),
                                (
                                  Icons.visibility_outlined,
                                  'Detalles legibles',
                                ),
                                (
                                  Icons.do_not_disturb_alt_outlined,
                                  'Sin capturas de pantalla',
                                ),
                              ]),
                          ],
                        ),
                      ),
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 10,
                        child: Center(child: _chip(message)),
                      ),
                    ],
                  );
                },
              ),
            ),
            Container(
              color: Colors.black,
              padding: const EdgeInsets.fromLTRB(22, 10, 22, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  SizedBox(
                    width: 64,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton.filledTonal(
                          tooltip: 'Elegir de la galería',
                          onPressed: _shooting
                              ? null
                              : () => _useSystemPicker(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined),
                        ),
                        const Text(
                          'Galería',
                          style: TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                      ],
                    ),
                  ),
                  Semantics(
                    button: true,
                    label: 'Tomar foto',
                    child: GestureDetector(
                      onTap: _shooting
                          ? null
                          : live
                          ? _shoot
                          : _noLive
                          ? () => _useSystemPicker(ImageSource.camera)
                          : null,
                      child: Opacity(
                        opacity: (live || _noLive) && !_shooting ? 1 : .45,
                        child: Container(
                          key: const Key('driver-guided-shutter'),
                          width: 68,
                          height: 68,
                          decoration: BoxDecoration(
                            color: white,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white38, width: 5),
                          ),
                          child: _shooting
                              ? const Padding(
                                  padding: EdgeInsets.all(20),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 3,
                                  ),
                                )
                              : const Icon(
                                  Icons.photo_camera_rounded,
                                  color: Colors.black87,
                                ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 64),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String text) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
    decoration: BoxDecoration(
      color: const Color(0xCC14141A),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(
        color: Colors.white,
        fontWeight: FontWeight.w600,
        fontSize: 13,
      ),
    ),
  );

  // ---- Revisión ----

  Widget _buildReview(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bytes = _bytes;
    final question = _face ? '¿Se ve bien tu cara?' : '¿Se lee todo?';
    final repeat = OutlinedButton(
      onPressed: _openCamera,
      child: const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text('Repetir'),
      ),
    );
    final use = FilledButton(
      onPressed: () => Navigator.of(context).pop(_photo),
      child: const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text('Usar esta foto'),
      ),
    );
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(widget.title),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Volver',
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Column(
            children: [
              Text(
                question,
                textAlign: TextAlign.center,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              if (_dark)
                Container(
                  key: const Key('driver-guided-dark-warning'),
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0x29F5A524),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFF5A524)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.wb_twilight_rounded,
                        color: Color(0xFFB54708),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Muy oscuro. Busca más luz y vuelve a tomarla.',
                          style: TextStyle(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  clipBehavior: Clip.antiAlias,
                  alignment: Alignment.center,
                  padding: const EdgeInsets.all(10),
                  child: bytes == null
                      ? const SizedBox.shrink()
                      : _face
                      ? AspectRatio(
                          aspectRatio: .77,
                          child: ClipOval(
                            child: Image.memory(
                              bytes,
                              fit: BoxFit.cover,
                              errorBuilder: (_, __, ___) =>
                                  const SizedBox.shrink(),
                            ),
                          ),
                        )
                      : ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.memory(
                            bytes,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) =>
                                const SizedBox.shrink(),
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    flex: 10,
                    child: _dark
                        ? FilledButton(
                            onPressed: _openCamera,
                            child: const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Text('Repetir'),
                            ),
                          )
                        : repeat,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 14,
                    child: _dark
                        ? OutlinedButton(
                            onPressed: () => Navigator.of(context).pop(_photo),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Text('Usar esta foto'),
                            ),
                          )
                        : use,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CameraTips extends StatelessWidget {
  const _CameraTips(this.tips, {this.row = false});

  final List<(IconData, String)> tips;
  final bool row;

  @override
  Widget build(BuildContext context) {
    final items = [
      for (final tip in tips)
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(tip.$1, size: 14, color: Colors.white),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                tip.$2,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  shadows: [Shadow(blurRadius: 4, color: Colors.black87)],
                ),
              ),
            ),
          ],
        ),
    ];
    if (row) {
      return Wrap(
        spacing: 14,
        runSpacing: 4,
        alignment: WrapAlignment.center,
        children: items,
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in items)
          Padding(padding: const EdgeInsets.only(bottom: 4), child: item),
      ],
    );
  }
}

/// Oscurece todo menos el marco y dibuja las esquinas (documento) o el óvalo.
class _FramePainter extends CustomPainter {
  const _FramePainter({
    required this.oval,
    required this.size,
    required this.color,
  });

  final bool oval;
  final Size size;
  final Color color;

  @override
  void paint(Canvas canvas, Size area) {
    final rect = Rect.fromCenter(
      center: Offset(area.width / 2, area.height / 2),
      width: size.width,
      height: size.height,
    );
    final hole = oval
        ? (Path()..addOval(rect))
        : (Path()..addRRect(
            RRect.fromRectAndRadius(rect, const Radius.circular(12)),
          ));
    final shade = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & area),
      hole,
    );
    canvas.drawPath(shade, Paint()..color = const Color(0x8C000000));
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.5
      ..strokeCap = StrokeCap.round;
    if (oval) {
      canvas.drawOval(rect, stroke);
      return;
    }
    const arm = 26.0;
    const r = 12.0;
    void corner(Offset c, double dx, double dy) {
      final p = Path()
        ..moveTo(c.dx + dx * arm, c.dy)
        ..lineTo(c.dx + dx * r, c.dy)
        ..quadraticBezierTo(c.dx, c.dy, c.dx, c.dy + dy * r)
        ..lineTo(c.dx, c.dy + dy * arm);
      canvas.drawPath(p, stroke);
    }

    corner(rect.topLeft, 1, 1);
    corner(rect.topRight, -1, 1);
    corner(rect.bottomLeft, 1, -1);
    corner(rect.bottomRight, -1, -1);
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      old.oval != oval || old.size != size || old.color != color;
}
