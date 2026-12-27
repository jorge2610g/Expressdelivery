import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'design/express_skeleton.dart';
import 'design/express_tokens.dart';

/// Verificación de identidad (carnet + selfie) con Socure DocV para conductores de Chile.
/// La base decide si está disponible (interruptor por alcance `socure_docv_enabled`, solo Chile);
/// si no lo está, o algo falla, el registro sigue igual que siempre.

/// Fotos tomadas en Socure y guardadas en la carpeta privada del conductor.
class SocurePhotos {
  final String front, back, selfie;
  final DateTime? expiresOn;

  const SocurePhotos(this.front, this.back, this.selfie, [this.expiresOn]);

  static SocurePhotos? from(Object? raw) {
    if (raw is! Map) return null;
    final paths = [
      for (final slot in ['front', 'back', 'selfie']) raw[slot]?.toString() ?? ''
    ];
    if (paths.any((path) => path.isEmpty)) return null;
    return SocurePhotos(paths[0], paths[1], paths[2],
        DateTime.tryParse(raw['expires_on']?.toString() ?? ''));
  }
}

/// `null` = no disponible. Con disponibilidad, `status` puede venir vacío (sin intentos).
class SocureState {
  final String? status;
  final SocurePhotos? photos;

  const SocureState(this.status, [this.photos]);
}

Future<SocureState?> loadSocureState(String? zoneId) async {
  try {
    final data = await Supabase.instance.client
        .rpc('my_socure_docv_state_v1', params: {'p_zone': zoneId})
        .timeout(const Duration(seconds: 10));
    if (data is! Map || data['available'] != true) return null;
    return SocureState(data['status']?.toString(), SocurePhotos.from(data['photos']));
  } catch (_) {
    return null;
  }
}

/// Inicia la verificación y abre la página de Socure. Devuelve el mensaje de error, o `null`.
Future<String?> startSocure(String? zoneId) async {
  try {
    final res = await Supabase.instance.client.functions
        .invoke('socure-docv-start', body: {'zone_id': zoneId})
        .timeout(const Duration(seconds: 30));
    final data = res.data;
    final url = data is Map ? data['capture_url']?.toString() : null;
    final uri = url == null ? null : Uri.tryParse(url);
    if (uri == null) {
      return socureMessage(data is Map ? data['error']?.toString() : null);
    }
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    return opened ? null : socureMessage(null);
  } on FunctionException catch (e) {
    final d = e.details;
    return socureMessage(d is Map ? d['error']?.toString() : null);
  } catch (_) {
    return socureMessage(null);
  }
}

String socureMessage(String? code) {
  switch (code) {
    case 'too_many':
      return 'Hiciste muchos intentos hoy. Puedes seguir con tu registro: revisaremos tus documentos.';
    case 'feature_off':
    case 'not_allowed':
    case 'not_configured':
    case 'monthly_cap':
      return 'Ahora no podemos hacer esta verificación. Sigue con tu registro: revisaremos tus documentos.';
    default:
      return 'No pudimos iniciar la verificación. Intenta de nuevo o sigue con tu registro.';
  }
}

({IconData icon, Color color, String text}) socureView(String? status) {
  switch (status) {
    case 'pending':
      return (
        icon: Icons.hourglass_top_rounded,
        color: ExpressColors.blue,
        text: 'Verificación en curso. Si ya terminaste, puede tardar unos minutos.',
      );
    case 'accepted':
      return (
        icon: Icons.check_circle_rounded,
        color: ExpressColors.mint,
        text: 'Identidad verificada',
      );
    case 'rejected':
      return (
        icon: Icons.cancel_rounded,
        color: ExpressColors.coral,
        text: 'No pudimos verificar tu identidad. Puedes intentarlo otra vez; si no, la revisará nuestro equipo.',
      );
    case 'review':
      return (
        icon: Icons.pending_actions_rounded,
        color: ExpressColors.blue,
        text: 'Tu verificación quedó en revisión.',
      );
    case 'error':
      return (
        icon: Icons.error_outline_rounded,
        color: ExpressColors.coral,
        text: 'La verificación no terminó. Intenta otra vez.',
      );
    default:
      return (
        icon: Icons.badge_outlined,
        color: ExpressColors.blue,
        text: 'Toma una foto de tu carnet y una selfie en la página de Socure. Express las guarda en privado para comparar tu cara con la del carnet.',
      );
  }
}

/// Las fotos a mano (`manual`) solo salen si Socure no está disponible o falla, si no responde, si se acabó
/// el límite, o cuando ya terminó: ahí el conductor revisa su RUT con las fotos de Socure ya cargadas.
bool socureNeedsManual(SocureState? state, {bool fallback = false}) =>
    state == null ||
    fallback ||
    !(state.status == null || state.status!.isEmpty || state.status == 'pending');

/// Entrada en el registro del conductor. Si no está disponible, solo muestra `manual`.
class SocureVerificationEntry extends StatefulWidget {
  final String? zoneId;
  final Future<SocureState?> Function(String? zoneId) load;
  final Future<String?> Function(String? zoneId) start;
  final Widget manual;

  /// Avisa si las fotos a mano están a la vista.
  final ValueChanged<bool>? onManual;

  /// Fotos de Socure para rellenar el formulario.
  final ValueChanged<SocurePhotos>? onPhotos;

  /// Al tocar «Corregir» o «Subir foto»: abre Socure directamente, sin pasar por la tarjeta.
  final bool openNow;

  const SocureVerificationEntry({
    super.key,
    required this.zoneId,
    required this.manual,
    this.onManual,
    this.onPhotos,
    this.openNow = false,
    this.load = loadSocureState,
    this.start = startSocure,
  });

  @override
  State<SocureVerificationEntry> createState() => _SocureVerificationEntryState();
}

class _SocureVerificationEntryState extends State<SocureVerificationEntry> {
  SocureState? _state;
  bool _loaded = false;
  bool _fallback = false;
  bool _opened = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SocureVerificationEntry old) {
    super.didUpdateWidget(old);
    if (old.zoneId != widget.zoneId) _load();
  }

  Future<void> _load() async {
    final zone = widget.zoneId;
    final state = await widget.load(zone);
    if (!mounted || zone != widget.zoneId) return;
    setState(() {
      _state = state;
      _loaded = true;
    });
    final photos = state?.photos;
    if (photos != null) widget.onPhotos?.call(photos);
    _notify();
    if (widget.openNow && !_opened && !_manual) await _open();
  }

  bool get _manual => _loaded && socureNeedsManual(_state, fallback: _fallback);

  void _notify() => widget.onManual?.call(_manual);

  Future<void> _open() async {
    _opened = true;
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => SocureVerificationPage(
        zoneId: widget.zoneId,
        load: widget.load,
        start: widget.start,
        onFallback: () => _fallback = true,
      ),
    ));
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const ExpressSkeleton(ExpressSkeletonKind.detail);
    final state = _state;
    if (state == null) return widget.manual;
    final v = socureView(state.status);
    final accepted = state.status == 'accepted';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: ExpressSpace.md),
          child: Card(
            key: const Key('socure-entry'),
            margin: EdgeInsets.zero,
            child: ListTile(
              leading: Icon(v.icon, color: v.color),
              title: Text(accepted ? 'Identidad verificada' : 'Verifica tu identidad',
                  style: const TextStyle(fontWeight: FontWeight.w900)),
              subtitle: Text(state.photos != null
                  ? 'Las fotos de tu carnet ya están cargadas. Revisa tu RUT y guarda.'
                  : accepted
                      ? 'Revisa abajo que tu RUT y las fotos de tu carnet estén completos.'
                      : v.text),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: _open,
            ),
          ),
        ),
        if (_manual) widget.manual,
      ],
    );
  }
}

class SocureVerificationPage extends StatefulWidget {
  final String? zoneId;
  final Future<SocureState?> Function(String? zoneId) load;
  final Future<String?> Function(String? zoneId) start;

  /// Socure no se pudo iniciar o no respondió: quien abre muestra las fotos a mano.
  final VoidCallback? onFallback;

  const SocureVerificationPage({
    super.key,
    required this.zoneId,
    this.load = loadSocureState,
    this.start = startSocure,
    this.onFallback,
  });

  @override
  State<SocureVerificationPage> createState() => _SocureVerificationPageState();
}

class _SocureVerificationPageState extends State<SocureVerificationPage>
    with WidgetsBindingObserver {
  String? _status;
  bool _loading = true;
  bool _starting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _loadStatus();
  }

  Future<void> _loadStatus() async {
    if (mounted) setState(() => _loading = true);
    final state = await widget.load(widget.zoneId);
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (state != null) _status = state.status;
    });
  }

  Future<void> _start() async {
    setState(() {
      _starting = true;
      _error = null;
    });
    final failure = await widget.start(widget.zoneId);
    if (!mounted) return;
    setState(() {
      _starting = false;
      _error = failure;
    });
    if (failure == null) {
      await _loadStatus();
    } else {
      widget.onFallback?.call();
    }
  }

  /// «Ya terminé»: si sigue sin respuesta, no se deja al conductor esperando.
  Future<void> _check() async {
    await _loadStatus();
    if (!mounted || _status != 'pending') return;
    widget.onFallback?.call();
    setState(() => _error =
        'Todavía no hay respuesta. Espera un momento o vuelve y carga las fotos de tu carnet.');
  }

  ButtonStyle _buttonStyle(Color background, Color foreground) =>
      FilledButton.styleFrom(
        backgroundColor: background,
        foregroundColor: foreground,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(ExpressRadii.control),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final v = socureView(_status);
    final accepted = _status == 'accepted';
    return Scaffold(
      backgroundColor: ExpressColors.surface,
      appBar: AppBar(
        backgroundColor: ExpressColors.surface,
        foregroundColor: ExpressColors.text,
        elevation: 0,
        title: Text('Verificar identidad', style: ExpressType.heading),
      ),
      body: SafeArea(
        child: _loading && _status == null && _error == null
            ? const ExpressSkeleton(ExpressSkeletonKind.detail)
            : ListView(
                padding: const EdgeInsets.all(ExpressSpace.xl),
                children: [
                  Container(
                    padding: const EdgeInsets.all(ExpressSpace.lg),
                    decoration: BoxDecoration(
                      color: ExpressColors.raised,
                      borderRadius: BorderRadius.circular(ExpressRadii.card),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(v.icon, color: v.color, size: 28),
                        const SizedBox(width: ExpressSpace.md),
                        Expanded(
                          child: Text(
                            v.text,
                            style: accepted
                                ? ExpressType.bodyStrong
                                : ExpressType.body,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: ExpressSpace.md),
                    Text(
                      _error!,
                      style: ExpressType.body.copyWith(color: ExpressColors.coral),
                    ),
                  ],
                  const SizedBox(height: ExpressSpace.xxl),
                  if (!accepted) ...[
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        style: _buttonStyle(ExpressColors.blue, ExpressColors.surface),
                        onPressed: _starting ? null : _start,
                        child: _starting
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: ExpressColors.surface,
                                ),
                              )
                            : Text(
                                'Empezar verificación',
                                style: ExpressType.bodyStrong
                                    .copyWith(color: ExpressColors.surface),
                              ),
                      ),
                    ),
                    const SizedBox(height: ExpressSpace.md),
                    SizedBox(
                      height: 52,
                      child: FilledButton(
                        style: _buttonStyle(ExpressColors.raised, ExpressColors.text),
                        onPressed: _loading ? null : _check,
                        child: Text(
                          'Ya terminé, revisar resultado',
                          style: ExpressType.bodyStrong,
                        ),
                      ),
                    ),
                    const SizedBox(height: ExpressSpace.md),
                  ],
                  SizedBox(
                    height: 52,
                    child: TextButton(
                      onPressed: () => Navigator.of(context).maybePop(),
                      child: Text('Volver a mi registro', style: ExpressType.bodyStrong),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
