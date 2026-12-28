import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'design/passenger_palette.dart';
import 'driver_capture_analysis.dart';
import 'driver_face_cascade.dart';
import 'driver_face_detector.dart';
import 'driver_guided_camera_stub.dart'
    if (dart.library.html) 'driver_guided_camera_web.dart'
    if (dart.library.io) 'driver_guided_camera_native.dart';
import 'driver_guided_camera_types.dart';
import 'driver_page_kit.dart';
import 'driver_photo_check.dart';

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

  /// Un paquete, un vehículo o un local: la foto entera, sin marco.
  object,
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
/// null si el conductor salió sin tomarla. [theme] cambia solo los colores
/// (la foto del pasajero usa su paleta).
Future<XFile?> showDriverGuidedCapture(
  BuildContext context, {
  required DriverCaptureKind kind,
  required String title,
  required String subject,
  required Future<XFile?> Function(ImageSource source) pickFallback,
  bool showPrep = true,
  bool allowGallery = false,
  bool review = true,
  ThemeData? theme,
  Future<DriverPhotoVerdict> Function(XFile photo)? check,
}) {
  return Navigator.of(context).push<XFile>(
    MaterialPageRoute<XFile>(
      fullscreenDialog: true,
      builder: (_) {
        final page = DriverGuidedCapturePage(
          kind: kind,
          title: title,
          subject: subject,
          pickFallback: pickFallback,
          showPrep: showPrep,
          allowGallery: allowGallery,
          review: review,
          check: check,
        );
        return theme == null ? page : Theme(data: theme, child: page);
      },
    ),
  );
}

enum _Stage { prep, camera, review }

const Color _kOk = Color(0xFF3ECF8E);
const Color _kWarn = Color(0xFFF5A524);

/// Captura guiada: consejos, cámara con marco que reacciona en vivo y
/// revisión de la foto. La foto se saca con el botón (nunca sola) y el botón
/// siempre se puede tocar: la ayuda en vivo es un consejo, no un candado.
class DriverGuidedCapturePage extends StatefulWidget {
  const DriverGuidedCapturePage({
    super.key,
    required this.kind,
    required this.title,
    required this.subject,
    required this.pickFallback,
    this.showPrep = true,
    this.allowGallery = false,
    this.review = true,
    this.check,
    this.openCamera,
    this.brightnessOf,
    this.loadCascade,
    this.analysisInterval,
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

  /// Si es falso, no se ofrece elegir de la galería (el pasajero solo toma la foto en el momento).
  final bool allowGallery;

  /// Si es falso, la foto se devuelve apenas se toma: quien llama la revisa.
  final bool review;

  /// Revisa la foto al tocar «Usar esta foto» (foto de perfil del conductor).
  /// Si no cumple, dice por qué y se toma otra. Nulo = no se revisa.
  final Future<DriverPhotoVerdict> Function(XFile photo)? check;

  /// Solo para pruebas: reemplaza la cámara del navegador.
  final DriverCameraOpener? openCamera;

  /// Solo para pruebas: reemplaza la lectura de brillo.
  final Future<double?> Function(Uint8List bytes)? brightnessOf;

  /// Solo para pruebas: reemplaza la descarga de los datos del detector de caras.
  final Future<Float64List?> Function()? loadCascade;

  /// Cada cuánto se mira la cámara. Por defecto 400 ms (documento) o 500 ms (cara).
  final Duration? analysisInterval;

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
  bool _checking = false;
  String? _problem;

  /// Sin intentos por unos minutos: no se ofrece tomar otra.
  bool _wait = false;

  CaptureAssistant? _assistant;
  CaptureAssessment _assessment = CaptureAssessment.searching;
  Timer? _timer;
  bool _sampling = false;
  Size _stageSize = Size.zero;
  Rect _frameRect = Rect.zero;
  bool _torch = false;

  bool get _face => widget.kind == DriverCaptureKind.face;
  bool get _object => widget.kind == DriverCaptureKind.object;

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
    _stopAnalysis();
    _session?.dispose();
    _session = null;
    super.dispose();
  }

  void _stopAnalysis() {
    _timer?.cancel();
    _timer = null;
    _assistant = null;
  }

  void _startAnalysis(DriverCameraSession session) {
    _stopAnalysis();
    if (_object) return; // Sin marco no hay nada que encuadrar.
    final assistant = CaptureAssistant(face: _face);
    _assistant = assistant;
    _assessment = CaptureAssessment.searching;
    if (_face) _loadFaceFinder(assistant);
    final every =
        widget.analysisInterval ?? Duration(milliseconds: _face ? 500 : 400);
    _timer = Timer.periodic(every, (_) => _tick(session, assistant));
  }

  Future<void> _loadFaceFinder(CaptureAssistant assistant) async {
    Float64List? cascade;
    try {
      cascade = await (widget.loadCascade ?? loadFaceCascade)();
    } catch (_) {
      cascade = null;
    }
    // Sin datos del detector la ayuda sigue sin reconocer caras y no bloquea nada.
    if (cascade == null || !mounted || _assistant != assistant) return;
    final data = cascade;
    assistant.faceFinder = (rgba, w, h) => detectFaces(
      rgba,
      w,
      h,
      data,
      initialScale: kFaceDetectInitialScale,
      maxWindows: kFaceDetectMaxWindows,
    );
  }

  Future<void> _tick(
    DriverCameraSession session,
    CaptureAssistant assistant,
  ) async {
    if (_sampling ||
        !mounted ||
        _session != session ||
        _assistant != assistant) {
      return;
    }
    if (_stageSize.isEmpty || _frameRect.isEmpty) return;
    _sampling = true;
    try {
      final sample = await session.sample(
        stage: _stageSize,
        frame: _frameRect,
        face: _face,
      );
      if (sample == null || !mounted || _session != session) return;
      final next = assistant.update(sample);
      if (next != _assessment) setState(() => _assessment = next);
    } catch (_) {
      // La ayuda en vivo nunca debe romper ni frenar la captura.
    } finally {
      _sampling = false;
    }
  }

  Future<void> _openCamera() async {
    if (!mounted) return;
    setState(() {
      _stage = _Stage.camera;
      _opening = true;
      _noLive = false;
      _torch = false;
      _assessment = CaptureAssessment.searching;
    });
    _stopAnalysis();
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
    _startAnalysis(session);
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
      // Documentos: solo lo que quedó dentro del marco. La selfie queda entera.
      file = !_face && !_object && !_stageSize.isEmpty && !_frameRect.isEmpty
          ? await session.captureFramed(stage: _stageSize, frame: _frameRect)
          : await session.capture();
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

  Future<void> _toggleTorch() async {
    final session = _session;
    if (session == null) return;
    final want = !_torch;
    final ok = await session.setTorch(want);
    if (ok && mounted) setState(() => _torch = want);
  }

  Future<void> _review(XFile file) async {
    if (!widget.review) {
      Navigator.of(context).pop(file);
      return;
    }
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
    _stopAnalysis();
    _session?.dispose();
    setState(() {
      _session = null;
      _torch = false;
      _photo = file;
      _bytes = bytes;
      _dark = luma != null && driverPhotoIsTooDark(luma);
      _problem = null;
      _stage = _Stage.review;
    });
  }

  Future<void> _accept() async {
    final photo = _photo;
    final check = widget.check;
    if (photo == null || _checking) return;
    if (check == null) {
      Navigator.of(context).pop(photo);
      return;
    }
    setState(() => _checking = true);
    DriverPhotoVerdict verdict;
    try {
      verdict = await check(photo);
    } catch (_) {
      // Sin respuesta la foto sigue el camino de siempre.
      verdict = const DriverPhotoVerdict.accepted();
    }
    if (!mounted) return;
    if (!verdict.accepted) {
      setState(() {
        _checking = false;
        _wait = verdict.wait;
        _problem = verdict.message;
      });
      return;
    }
    Navigator.of(context).pop(photo);
  }

  @override
  Widget build(BuildContext context) => DriverFormTheme(
        child: Builder(
          builder: (context) => switch (_stage) {
            _Stage.prep => _buildPrep(context),
            _Stage.camera => _buildCamera(context),
            _Stage.review => _buildReview(context),
          },
        ),
      );

  // ---- Preparación ----

  Widget _buildPrep(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final doc = !_face;
    final sub = switch (widget.kind) {
      DriverCaptureKind.documentFront ||
      DriverCaptureKind.documentBack => 'Vas a tomar el frente y el reverso.',
      DriverCaptureKind.document => 'Vas a tomar una foto de tu documento.',
      DriverCaptureKind.face => 'Vas a tomarte una foto de frente.',
      DriverCaptureKind.object => widget.subject,
    };
    final tips = doc
        ? const [
            (Icons.wb_sunny_outlined, 'Busca un lugar con buena luz'),
            (Icons.visibility_outlined, 'Que se lea todo el documento'),
            (Icons.do_not_disturb_alt_outlined, 'No uses capturas de pantalla'),
          ]
        : widget.check != null
        ? const [
            (Icons.checkroom_outlined, 'Con polera o camisa'),
            (Icons.wb_sunny_outlined, 'Busca un lugar con buena luz'),
            (Icons.person_outline_rounded, 'De frente, que se vean tus hombros'),
            (
              Icons.face_retouching_off_outlined,
              'Sin audífonos, lentes, gorra ni mascarilla',
            ),
            (Icons.back_hand_outlined, 'Sin objetos en las manos ni delante'),
          ]
        : const [
            (Icons.wb_sunny_outlined, 'Busca un lugar con buena luz'),
            (Icons.face_retouching_off_outlined, 'Quítate gafas y gorra'),
            (Icons.sentiment_satisfied_alt_outlined, 'No cubras tu cara'),
          ];
    final text = Theme.of(context).textTheme;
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
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 150,
                          height: 170,
                          child: CustomPaint(
                            key: const Key('driver-guided-illustration'),
                            painter: widget.check != null
                                ? const _PortraitExamplePainter()
                                : _PrepIllustrationPainter(
                                    face: !doc,
                                    body: scheme.surfaceContainerHighest,
                                    line: scheme.primary,
                                  ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          doc
                              ? 'Prepara tu documento'
                              : 'Prepárate para la cámara',
                          textAlign: TextAlign.center,
                          style: text.headlineSmall?.copyWith(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          sub,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 24),
                        for (final tip in tips)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            child: Row(
                              children: [
                                Icon(tip.$1, size: 26, color: PassengerPalette.accent(context)),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Text(
                                    tip.$2,
                                    style: const TextStyle(fontSize: 17),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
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
                    padding: EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      'Continuar',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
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

  String get _baseMessage => _face
      ? 'Coloca tu cara dentro del óvalo'
      : switch (widget.kind) {
          DriverCaptureKind.documentFront =>
            'Coloca el frente de tu documento en el marco',
          DriverCaptureKind.documentBack =>
            'Coloca el reverso de tu documento en el marco',
          DriverCaptureKind.object => widget.subject,
          _ => 'Coloca tu documento en el marco',
        };

  Widget _buildCamera(BuildContext context) {
    final live = _session != null;
    final level = live ? _assessment.level : CaptureLevel.searching;
    final accent = switch (level) {
      CaptureLevel.ready => _kOk,
      CaptureLevel.warn => _kWarn,
      CaptureLevel.searching => Colors.white,
    };
    final message = _opening
        ? 'Abriendo la cámara…'
        : _noLive
        ? 'No pudimos abrir la cámara. Toca el botón para tomar la foto.'
        : (live ? _assessment.message : null) ?? _baseMessage;
    final torchShown = live && _session!.torchSupported;
    final torchHot = _torch || (live && _assessment.dark);
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.6);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        // El tema de la app pinta la flecha y el título de negro.
        iconTheme: const IconThemeData(color: Colors.white),
        elevation: 0,
        centerTitle: true,
        title: Text(
          widget.title,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Volver',
          onPressed: () {
            if (_photo != null) {
              _stopAnalysis();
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
                  final topH = (_face ? 52.0 : 150.0) * scale;
                  final bottomH = 74.0 * scale;
                  final area = Rect.fromLTRB(
                    0,
                    math.min(topH, box.maxHeight * 0.5),
                    box.maxWidth,
                    math.max(box.maxHeight - bottomH, box.maxHeight * 0.5),
                  );
                  final Size frame;
                  if (_face) {
                    final h = (area.height - 8).clamp(120.0, 340.0);
                    frame = Size((h * 0.77).clamp(90.0, box.maxWidth - 48), h);
                  } else {
                    final w = (box.maxWidth - 40).clamp(120.0, 380.0);
                    final h = w / 1.586;
                    frame = h > area.height - 8
                        ? Size((area.height - 8) * 1.586, area.height - 8)
                        : Size(w, h);
                  }
                  final rect = Rect.fromCenter(
                    center: area.center,
                    width: frame.width,
                    height: frame.height,
                  );
                  _stageSize = Size(box.maxWidth, box.maxHeight);
                  _frameRect = rect;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      if (live)
                        _session!.buildPreview()
                      else
                        const ColoredBox(color: Color(0xFF15151A)),
                      if (!_object) CustomPaint(
                        key: const Key('driver-guided-frame'),
                        painter: _FramePainter(
                          oval: _face,
                          rect: rect,
                          color: accent,
                        ),
                      ),
                      if (!_object) Positioned(
                        top: 8,
                        left: 12,
                        right: 12,
                        child: _cameraTop(),
                      ),
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 8,
                        child: Center(
                          child: _chip(
                            message,
                            key: const Key('driver-guided-message'),
                            color: switch (level) {
                              CaptureLevel.ready => _kOk,
                              CaptureLevel.warn => _kWarn,
                              CaptureLevel.searching => Colors.white,
                            },
                            size: 18,
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Container(
              color: Colors.black,
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  if (widget.allowGallery)
                  SizedBox(
                    width: 76,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton.filledTonal(
                          tooltip: 'Elegir de la galería',
                          iconSize: 26,
                          onPressed: _shooting
                              ? null
                              : () => _useSystemPicker(ImageSource.gallery),
                          icon: const Icon(Icons.photo_library_outlined),
                        ),
                        const Text(
                          'Galería',
                          style: TextStyle(color: Colors.white70, fontSize: 14),
                        ),
                      ],
                    ),
                  )
                  else
                    const SizedBox(width: 76),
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
                        opacity: !(live || _noLive) || _shooting
                            ? .45
                            : level == CaptureLevel.warn
                            ? .7
                            : 1,
                        child: Container(
                          key: const Key('driver-guided-shutter'),
                          width: 72,
                          height: 72,
                          decoration: BoxDecoration(
                            color: level == CaptureLevel.ready
                                ? _kOk
                                : Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color:
                                  (level == CaptureLevel.ready
                                          ? _kOk
                                          : Colors.white)
                                      .withValues(alpha: .35),
                              width: 5,
                            ),
                          ),
                          child: _shooting
                              ? const Padding(
                                  padding: EdgeInsets.all(22),
                                  child: CircularProgressIndicator(
                                    strokeWidth: 3,
                                  ),
                                )
                              : Icon(
                                  Icons.photo_camera_rounded,
                                  size: 30,
                                  color: level == CaptureLevel.ready
                                      ? const Color(0xFF05261A)
                                      : Colors.black87,
                                ),
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 76,
                    child: torchShown
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton.filled(
                                key: const Key('driver-guided-torch'),
                                tooltip: _torch
                                    ? 'Apagar la linterna'
                                    : 'Encender la linterna',
                                iconSize: 26,
                                style: IconButton.styleFrom(
                                  backgroundColor: torchHot
                                      ? _kWarn
                                      : const Color(0xFF2B2B33),
                                  foregroundColor: torchHot
                                      ? const Color(0xFF1A1200)
                                      : Colors.white,
                                ),
                                onPressed: _toggleTorch,
                                icon: Icon(
                                  _torch
                                      ? Icons.flash_on_rounded
                                      : Icons.flash_off_rounded,
                                ),
                              ),
                              const Text(
                                'Linterna',
                                style: TextStyle(
                                  color: Colors.white70,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          )
                        : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cameraTop() {
    if (_face) {
      return _panel(
        Wrap(
          spacing: 18,
          runSpacing: 4,
          alignment: WrapAlignment.center,
          children: [
            const _Tip(Icons.wb_sunny_outlined, 'Buena luz'),
            _Tip(
              Icons.face_retouching_off_outlined,
              widget.check != null
                  ? 'Sin audífonos, lentes ni gorra'
                  : 'Sin gafas ni gorra',
            ),
          ],
        ),
      );
    }
    return Column(
      children: [
        _chip(widget.subject, size: 16),
        const SizedBox(height: 8),
        _panel(
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              _Tip(Icons.wb_sunny_outlined, 'Buena iluminación'),
              SizedBox(height: 4),
              _Tip(Icons.visibility_outlined, 'Detalles legibles'),
              SizedBox(height: 4),
              _Tip(
                Icons.do_not_disturb_alt_outlined,
                'Sin capturas de pantalla',
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _panel(Widget child) => Center(
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xB314141A),
        borderRadius: BorderRadius.circular(14),
      ),
      child: child,
    ),
  );

  Widget _chip(
    String text, {
    Key? key,
    Color color = Colors.white,
    double size = 16,
  }) => Container(
    key: key,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
    decoration: BoxDecoration(
      color: const Color(0xCC14141A),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(
        color: color,
        fontWeight: FontWeight.w700,
        fontSize: size,
        height: 1.25,
      ),
    ),
  );

  // ---- Revisión ----

  Widget _buildReview(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bytes = _bytes;
    final question = _face
        ? '¿Se ve bien tu cara?'
        : _object
        ? '¿Se ve bien la foto?'
        : '¿Se lee todo?';
    Widget label(String t) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Text(
        t,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
    );
    final problem = _problem;
    final retake = _checking ? null : _openCamera;
    final accept = _checking ? null : _accept;
    final repeat = _dark || problem != null
        ? FilledButton(
            onPressed: _wait ? () => Navigator.of(context).pop() : retake,
            child: label(problem == null
                ? 'Repetir'
                : _wait
                ? 'Entendido'
                : 'Tomar otra foto'),
          )
        : OutlinedButton(onPressed: retake, child: label('Repetir'));
    final useLabel = label(_checking ? 'Revisando…' : 'Usar esta foto');
    final use = _dark
        ? OutlinedButton(onPressed: accept, child: useLabel)
        : FilledButton(onPressed: accept, child: useLabel);
    final warning = problem ??
        (_dark ? 'Muy oscuro. Busca más luz y vuelve a tomarla.' : null);
    return Scaffold(
      appBar: AppBar(
        centerTitle: true,
        title: Text(
          widget.title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
        ),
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
                problem == null
                    ? question
                    : _wait
                    ? 'Espera unos minutos'
                    : 'Necesitamos otra foto',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              if (_checking) ...[
                const LinearProgressIndicator(),
                const SizedBox(height: 12),
              ],
              if (warning != null)
                Container(
                  key: problem != null
                      ? const Key('driver-guided-photo-problem')
                      : const Key('driver-guided-dark-warning'),
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0x29F5A524),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _kWarn),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        problem != null
                            ? Icons.error_outline_rounded
                            : Icons.wb_twilight_rounded,
                        color: const Color(0xFFB54708),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          warning,
                          style: TextStyle(
                            fontSize: 16,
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
                      : _face && widget.check == null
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
                  Expanded(flex: 10, child: repeat),
                  if (problem == null) ...[
                    const SizedBox(width: 10),
                    Expanded(flex: 14, child: use),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  const _Tip(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: 20, color: Colors.white),
      const SizedBox(width: 8),
      Flexible(
        child: Text(
          text,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 16,
            height: 1.2,
          ),
        ),
      ),
    ],
  );
}

/// Oscurece todo menos el marco y dibuja las esquinas (documento) o el óvalo.
class _FramePainter extends CustomPainter {
  const _FramePainter({
    required this.oval,
    required this.rect,
    required this.color,
  });

  final bool oval;
  final Rect rect;
  final Color color;

  @override
  void paint(Canvas canvas, Size area) {
    // Relleno par-impar: el marco queda sin oscurecer.
    final shade = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & area);
    if (oval) {
      shade.addOval(rect);
    } else {
      shade.addRRect(RRect.fromRectAndRadius(rect, const Radius.circular(12)));
    }
    canvas.drawPath(shade, Paint()..color = const Color(0x8C000000));
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round;
    if (oval) {
      canvas.drawOval(rect, stroke);
      return;
    }
    const arm = 28.0;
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
      old.oval != oval || old.rect != rect || old.color != color;
}

/// Teléfono con el documento (o la cara) dentro del marco verde, como en la maqueta.
class _PrepIllustrationPainter extends CustomPainter {
  const _PrepIllustrationPainter({
    required this.face,
    required this.body,
    required this.line,
  });

  final bool face;
  final Color body;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 150;
    canvas.scale(k);
    final fill = Paint()..style = PaintingStyle.fill;
    final phone = RRect.fromRectAndRadius(
      const Rect.fromLTWH(30, 4, 90, 162),
      const Radius.circular(16),
    );
    canvas.drawRRect(phone, fill..color = body);
    canvas.drawRRect(
      phone,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = line,
    );
    final green = Paint()
      ..color = _kOk
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    if (!face) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(40, 40, 70, 44),
          const Radius.circular(6),
        ),
        fill..color = const Color(0xFFE8E4D8),
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(45, 47, 20, 26),
          const Radius.circular(3),
        ),
        fill..color = const Color(0xFF9A94A8),
      );
      fill.color = const Color(0xFFC9C4B4);
      canvas.drawRect(const Rect.fromLTWH(70, 50, 34, 4), fill);
      canvas.drawRect(const Rect.fromLTWH(70, 60, 28, 4), fill);
      canvas.drawRect(const Rect.fromLTWH(70, 70, 32, 4), fill);
      void corner(double x, double y, double dx, double dy) {
        canvas.drawPath(
          Path()
            ..moveTo(x, y + dy * 10)
            ..lineTo(x, y)
            ..lineTo(x + dx * 10, y),
          green,
        );
      }

      corner(36, 34, 1, 1);
      corner(114, 34, -1, 1);
      corner(40, 98, 1, -1);
      corner(110, 98, -1, -1);
    } else {
      const oval = Rect.fromLTWH(49, 42, 52, 68);
      for (var a = 0.0; a < 6.28; a += 0.62) {
        canvas.drawArc(oval, a, 0.34, false, green);
      }
      canvas.drawCircle(
        const Offset(75, 66),
        12,
        fill..color = const Color(0xFF6B6B86),
      );
      canvas.drawPath(
        Path()
          ..moveTo(52, 104)
          ..cubicTo(55, 90, 64, 86, 75, 86)
          ..cubicTo(86, 86, 95, 90, 98, 104)
          ..close(),
        fill..color = const Color(0xFF55556E),
      );
    }
    canvas.drawCircle(const Offset(75, 142), 11, fill..color = line);
  }

  @override
  bool shouldRepaint(_PrepIllustrationPainter old) =>
      old.face != face || old.body != body || old.line != line;
}

/// Ejemplo de una buena foto de perfil: de frente, sonriendo, con polera, los
/// hombros a la vista y fondo simple. Es un dibujo, no una persona real.
class _PortraitExamplePainter extends CustomPainter {
  const _PortraitExamplePainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 150);
    final fill = Paint()..isAntiAlias = true;
    const skin = Color(0xFFE9B48F);
    const hair = Color(0xFF2B211E);
    const shirt = Color(0xFF26324D);
    final card = RRect.fromRectAndRadius(
      const Rect.fromLTWH(8, 4, 134, 156),
      const Radius.circular(18),
    );
    canvas.save();
    canvas.clipRRect(card);
    canvas.drawRRect(card, fill..color = const Color(0xFFD9D0C3));
    // Hombros y polera con cuello.
    canvas.drawPath(
      Path()
        ..moveTo(12, 162)
        ..cubicTo(14, 130, 36, 122, 58, 116)
        ..lineTo(92, 116)
        ..cubicTo(114, 122, 136, 130, 138, 162)
        ..close(),
      fill..color = shirt,
    );
    // Cuello de la persona y abertura de la polera.
    canvas.drawPath(
      Path()
        ..moveTo(61, 94)
        ..lineTo(89, 94)
        ..lineTo(90, 117)
        ..lineTo(75, 136)
        ..lineTo(60, 117)
        ..close(),
      fill..color = const Color(0xFFD99F79),
    );
    final collar = fill..color = const Color(0xFF34436A);
    canvas.drawPath(
      Path()
        ..moveTo(59, 110)
        ..lineTo(75, 136)
        ..lineTo(60, 142)
        ..lineTo(49, 119)
        ..close(),
      collar,
    );
    canvas.drawPath(
      Path()
        ..moveTo(91, 110)
        ..lineTo(75, 136)
        ..lineTo(90, 142)
        ..lineTo(101, 119)
        ..close(),
      collar,
    );
    // Cabeza, orejas y pelo.
    fill.color = skin;
    canvas.drawCircle(const Offset(47, 72), 6, fill);
    canvas.drawCircle(const Offset(103, 72), 6, fill);
    canvas.drawOval(const Rect.fromLTWH(47, 32, 56, 74), fill);
    canvas.drawPath(
      Path()
        ..moveTo(46, 68)
        ..cubicTo(40, 34, 56, 22, 76, 22)
        ..cubicTo(98, 22, 110, 36, 104, 68)
        ..cubicTo(101, 56, 98, 50, 92, 46)
        ..cubicTo(80, 50, 66, 50, 57, 46)
        ..cubicTo(51, 52, 49, 58, 46, 68)
        ..close(),
      fill..color = hair,
    );
    // Cejas, ojos y sonrisa.
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 2.6
      ..color = hair;
    canvas.drawLine(const Offset(58, 62), const Offset(68, 61), line);
    canvas.drawLine(const Offset(82, 61), const Offset(92, 62), line);
    fill.color = hair;
    canvas.drawCircle(const Offset(63.5, 69), 2.6, fill);
    canvas.drawCircle(const Offset(86.5, 69), 2.6, fill);
    canvas.drawPath(
      Path()
        ..moveTo(75, 72)
        ..lineTo(72.5, 80)
        ..lineTo(77, 80.5),
      line
        ..strokeWidth = 1.8
        ..color = const Color(0xFFBF8560),
    );
    canvas.drawPath(
      Path()
        ..moveTo(64, 87)
        ..quadraticBezierTo(75, 91, 86, 87)
        ..quadraticBezierTo(75, 100, 64, 87)
        ..close(),
      fill..color = Colors.white,
    );
    canvas.drawPath(
      Path()
        ..moveTo(64, 87)
        ..quadraticBezierTo(75, 100, 86, 87),
      line..color = const Color(0xFFA8583F),
    );
    canvas.restore();
    canvas.drawRRect(
      card,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = _kOk,
    );
    // Visto bueno.
    canvas.drawCircle(const Offset(128, 150), 16, fill..color = _kOk);
    canvas.drawPath(
      Path()
        ..moveTo(120, 150)
        ..lineTo(126, 156)
        ..lineTo(136, 144),
      line
        ..strokeWidth = 3.4
        ..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(_PortraitExamplePainter old) => false;
}
