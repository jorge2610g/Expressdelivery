import 'dart:async';

import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import 'design/express_skeleton.dart';
import 'design/express_tokens.dart';
import 'design/passenger_palette.dart';
import 'payment_tab.dart';
import 'socure_frame_stub.dart' if (dart.library.html) 'socure_frame_web.dart';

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

  /// El carnet ya quedó guardado con lo que leyó Socure: no hay nada que llenar.
  final bool saved;

  const SocureState(this.status, [this.photos, this.saved = false]);
}

Future<SocureState?> loadSocureState(String? zoneId) async {
  try {
    final data = await Supabase.instance.client
        .rpc('my_socure_docv_state_v1', params: {'p_zone': zoneId})
        .timeout(const Duration(seconds: 10));
    if (data is! Map || data['available'] != true) return null;
    return SocureState(
        data['status']?.toString(), SocurePhotos.from(data['photos']), data['saved'] == true);
  } catch (_) {
    return null;
  }
}

/// Página de Socure por abrir, o el mensaje de error.
class SocureStart {
  final Uri? url;
  final String? error;

  const SocureStart(this.url) : error = null;
  const SocureStart.failed(this.error) : url = null;
}

Future<SocureStart> startSocure(String? zoneId) async {
  try {
    final res = await Supabase.instance.client.functions
        .invoke('socure-docv-start', body: {'zone_id': zoneId})
        .timeout(const Duration(seconds: 30));
    final data = res.data;
    final uri = Uri.tryParse(data is Map ? data['capture_url']?.toString() ?? '' : '');
    if (uri == null || uri.scheme != 'https') {
      return SocureStart.failed(socureMessage(data is Map ? data['error']?.toString() : null));
    }
    return SocureStart(uri);
  } on FunctionException catch (e) {
    final d = e.details;
    return SocureStart.failed(socureMessage(d is Map ? d['error']?.toString() : null));
  } catch (_) {
    return SocureStart.failed(socureMessage(null));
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
    case 'finished':
      return 'Tu verificación ya terminó. Vuelve a la lista para ver el resultado.';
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
        text: 'Toma una foto de tu carnet y una selfie con Socure. Express las guarda en privado para comparar tu cara con la del carnet.',
      );
  }
}

/// Las fotos a mano (`manual`) solo salen si Socure no está disponible o falla, si no responde, si se acabó
/// el límite, o cuando ya terminó: ahí el conductor revisa su RUT con las fotos de Socure ya cargadas.
bool socureNeedsManual(SocureState? state, {bool fallback = false}) =>
    state == null ||
    fallback ||
    !(state.status == null || state.status!.isEmpty || state.status == 'pending');

/// Al tocar «Documento de identidad»: con Socure activo y sin resultado se abre Socure, sin pantallas en medio.
/// Mientras Socure da su enlace el conductor sigue donde estaba, con una barra fina arriba.
/// Devuelve `true` si toca abrir el formulario (Socure apagado, ya terminado, o fotos a mano) y `false` si el
/// conductor volvió atrás o su carnet ya quedó guardado.
Future<bool> socureFirst(
  BuildContext context,
  SocureState? state, {
  String? zoneId,
  Future<SocureState?> Function(String? zoneId) load = loadSocureState,
  Future<SocureStart> Function(String? zoneId) start = startSocure,
  Widget? Function(Uri url, VoidCallback onDone) frame = socureFrame,
}) async {
  if (state == null ||
      state.photos != null ||
      state.status == 'accepted' ||
      state.status == 'review') {
    return true;
  }
  final navigator = Navigator.of(context);
  final waiting = OverlayEntry(
    builder: (_) => const Stack(children: [
      ModalBarrier(dismissible: false),
      Align(
        alignment: Alignment.topCenter,
        child: SafeArea(child: LinearProgressIndicator(minHeight: 3)),
      ),
    ]),
  );
  Overlay.of(context).insert(waiting);
  SocureStart? first;
  try {
    final now = await load(zoneId);
    if (now == null) return true; // se apagó o ya no hay crédito: camino de siempre
    if (now.saved) return false; // terminó mientras tanto
    // Tras un rechazo lo decide el conductor en la página: cada verificación se paga.
    if (_socureStartsAlone(now.status)) first = await start(zoneId);
  } finally {
    waiting.remove();
  }
  if (!context.mounted) return false;
  final messenger = ScaffoldMessenger.maybeOf(context);
  var saved = false;
  final openForm = await navigator.push<bool>(MaterialPageRoute(
        builder: (_) =>
            SocureVerificationPage(
          zoneId: zoneId,
          load: load,
          start: start,
          first: first,
          frame: frame,
          onSaved: () => saved = true,
        ),
      )) ??
      false;
  if (saved) {
    messenger?.showSnackBar(
        const SnackBar(content: Text('Identidad verificada. Tu carnet ya quedó guardado.')));
  }
  return openForm && !saved;
}

bool _socureStartsAlone(String? status) =>
    status == null || status.isEmpty || status == 'pending' || status == 'error';

/// Entrada en el registro del conductor. Si no está disponible, solo muestra `manual`.
class SocureVerificationEntry extends StatefulWidget {
  final String? zoneId;
  final Future<SocureState?> Function(String? zoneId) load;
  final Future<SocureStart> Function(String? zoneId) start;
  final Widget manual;

  /// Avisa si las fotos a mano están a la vista.
  final ValueChanged<bool>? onManual;

  /// Fotos de Socure para rellenar el formulario, y si las aprobó.
  final void Function(SocurePhotos photos, bool accepted)? onPhotos;

  /// Muestra también las fotos a mano: Socure ya se ofreció antes de llegar aquí (`socureFirst`).
  final bool showManual;

  const SocureVerificationEntry({
    super.key,
    required this.zoneId,
    required this.manual,
    this.onManual,
    this.onPhotos,
    this.showManual = false,
    this.load = loadSocureState,
    this.start = startSocure,
  });

  @override
  State<SocureVerificationEntry> createState() => _SocureVerificationEntryState();
}

class _SocureVerificationEntryState extends State<SocureVerificationEntry> {
  SocureState? _state;
  bool _loaded = false;
  late bool _fallback = widget.showManual;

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
    if (photos != null) widget.onPhotos?.call(photos, state?.status == 'accepted');
    _notify();
  }

  bool get _manual => _loaded && socureNeedsManual(_state, fallback: _fallback);

  void _notify() => widget.onManual?.call(_manual);

  Future<void> _open() async {
    var saved = false;
    await Navigator.of(context).push<bool>(MaterialPageRoute(
      builder: (_) => SocureVerificationPage(
        zoneId: widget.zoneId,
        load: widget.load,
        start: widget.start,
        onFallback: () => _fallback = true,
        onSaved: () => saved = true,
      ),
    ));
    if (!mounted) return;
    // Ya guardado: el formulario de corrección sobra.
    if (saved && widget.showManual) {
      Navigator.of(context).pop();
      return;
    }
    await _load();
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
            elevation: 0,
            color: PassengerPalette.surface(context),
            surfaceTintColor: Colors.transparent,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: BorderSide(
                  color: PassengerPalette.isDark(context)
                      ? PassengerPalette.border(context)
                      : PassengerPalette.blueBorder),
            ),
            child: ListTile(
              leading: Icon(v.icon, color: v.color),
              title: Text(accepted ? 'Identidad verificada' : 'Verifica tu identidad',
                  style: const TextStyle(fontWeight: FontWeight.w900)),
              subtitle: Text(state.photos != null
                  ? 'Las fotos de tu carnet ya están cargadas. Revisa tu RUT y ${widget.showManual ? 'guarda' : 'continúa'}.'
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

/// Abre Socure sin pasos previos, dentro de Express, y vuelve sola al registro cuando hay resultado.
class SocureVerificationPage extends StatefulWidget {
  final String? zoneId;
  final Future<SocureState?> Function(String? zoneId) load;
  final Future<SocureStart> Function(String? zoneId) start;

  /// Socure ya iniciado antes de abrir la página (`socureFirst`).
  final SocureStart? first;

  /// Socure no se pudo iniciar o no respondió: quien abre muestra las fotos a mano.
  final VoidCallback? onFallback;

  /// Aprobado y con el carnet ya guardado por el servidor.
  final VoidCallback? onSaved;

  /// Marco dentro de Express (web); `null` = ventana integrada del teléfono (`openTab`).
  final Widget? Function(Uri url, VoidCallback onDone) frame;
  final Future<bool> Function(Uri url) openTab;

  /// Cierra esa ventana cuando ya hay resultado; en la web no hace nada.
  final Future<void> Function() closeTab;

  const SocureVerificationPage({
    super.key,
    required this.zoneId,
    this.load = loadSocureState,
    this.start = startSocure,
    this.first,
    this.onFallback,
    this.onSaved,
    this.frame = socureFrame,
    this.openTab = openPaymentTab,
    this.closeTab = closePaymentTab,
  });

  @override
  State<SocureVerificationPage> createState() => _SocureVerificationPageState();
}

class _SocureVerificationPageState extends State<SocureVerificationPage> {
  static const _pollEvery = Duration(seconds: 4);
  static const _maxWait = Duration(seconds: 90);

  String? _status;
  String? _error;
  bool _busy = true;
  Uri? _url;
  Widget? _frame;
  Timer? _poll;
  DateTime? _waitingSince;

  bool get _finished => _status == 'accepted' || _status == 'review';
  static bool _open(String? status) => status == null || status.isEmpty || status == 'pending';

  @override
  void initState() {
    super.initState();
    final first = widget.first;
    first == null ? _begin() : _show(first);
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  /// Sin resultado todavía (o si la anterior no terminó) abre Socure enseguida. Tras un rechazo, lo decide
  /// el conductor: cada verificación se paga.
  Future<void> _begin() async {
    final state = await widget.load(widget.zoneId);
    if (!mounted) return;
    if (state == null) {
      // Se apagó o ya no hay crédito: camino de siempre.
      widget.onFallback?.call();
      Navigator.of(context).pop(true);
      return;
    }
    final status = state.status;
    _status = status;
    if (_socureStartsAlone(status)) {
      await _start();
    } else {
      setState(() => _busy = false);
    }
  }

  Future<void> _start() async {
    _poll?.cancel();
    setState(() {
      _busy = true;
      _error = null;
      _waitingSince = null;
    });
    final result = await widget.start(widget.zoneId);
    if (mounted) await _show(result);
  }

  /// Con marco (web) se ve desde el primer cuadro.
  Future<void> _show(SocureStart result) async {
    final url = result.url;
    if (url == null) return _fail(result.error ?? socureMessage(null));
    final frame = widget.frame(url, _wait);
    if (frame == null && !await widget.openTab(url)) return _fail(socureMessage(null));
    if (!mounted) return;
    setState(() {
      _url = url;
      _frame = frame;
      _status = 'pending';
      _busy = false;
    });
    _poll = Timer.periodic(_pollEvery, (_) => _check());
  }

  void _fail(String message) {
    if (!mounted) return;
    _poll?.cancel();
    widget.onFallback?.call();
    setState(() {
      _error = message;
      _busy = false;
      _waitingSince = null;
    });
  }

  /// Ya tomó las fotos: se cierra el marco y se espera el resultado.
  void _wait() {
    if (!mounted || _waitingSince != null) return;
    setState(() {
      _frame = null;
      _waitingSince = DateTime.now();
    });
    _check();
  }

  Future<void> _check() async {
    final state = await widget.load(widget.zoneId);
    final status = state?.status;
    if (!mounted || _poll?.isActive != true) return;
    if (_open(status)) {
      final since = _waitingSince;
      if (since != null && DateTime.now().difference(since) >= _maxWait) {
        _fail('Todavía no hay respuesta. Puedes subir las fotos de tu carnet a mano.');
      }
      return;
    }
    _poll?.cancel();
    unawaited(widget.closeTab());
    setState(() {
      _status = status;
      _frame = null;
      _waitingSince = null;
    });
    if (state?.saved == true) widget.onSaved?.call();
    if (_finished && (ModalRoute.of(context)?.isCurrent ?? false)) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final frame = _frame;
    final url = _url;
    return Scaffold(
      backgroundColor: ExpressColors.surface,
      appBar: AppBar(
        backgroundColor: ExpressColors.surface,
        foregroundColor: ExpressColors.text,
        elevation: 0,
        title: Text('Verificar identidad', style: ExpressType.heading),
        actions: [
          if (frame != null && url != null)
            IconButton(
              tooltip: 'Abrir en el navegador',
              icon: const Icon(Icons.open_in_new_rounded),
              onPressed: () => launchUrl(url, mode: LaunchMode.externalApplication),
            ),
        ],
      ),
      body: SafeArea(child: frame ?? _content()),
    );
  }

  Widget _content() {
    final waiting = _busy || _waitingSince != null;
    final v = socureView(_status);
    final byHand = !waiting && (_error != null || _status == 'rejected');
    return ListView(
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
              if (waiting)
                const SizedBox(
                    width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2))
              else
                Icon(_error == null ? v.icon : Icons.error_outline_rounded,
                    color: _error == null ? v.color : ExpressColors.coral, size: 28),
              const SizedBox(width: ExpressSpace.md),
              Expanded(
                child: Text(
                  _waitingSince != null
                      ? 'Estamos revisando tu carnet. Puede tardar un momento.'
                      : _busy
                          ? 'Abriendo la cámara…'
                          : _error ?? v.text,
                  style: _finished ? ExpressType.bodyStrong : ExpressType.body,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: ExpressSpace.xxl),
        if (!waiting && !_finished) ...[
          SizedBox(
            height: 52,
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: ExpressColors.blue,
                foregroundColor: ExpressColors.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(ExpressRadii.control),
                ),
              ),
              onPressed: _start,
              child: Text(
                _status == 'pending' && _error == null ? 'Abrir otra vez' : 'Intentar otra vez',
                style: ExpressType.bodyStrong.copyWith(color: ExpressColors.surface),
              ),
            ),
          ),
          const SizedBox(height: ExpressSpace.md),
        ],
        // Ventana integrada del teléfono: no avisa cuando el conductor termina.
        if (!waiting && _url != null && _status == 'pending' && _error == null)
          SizedBox(
            height: 52,
            child: TextButton(
              onPressed: _wait,
              child: Text('Ya terminé, revisar resultado', style: ExpressType.bodyStrong),
            ),
          ),
        SizedBox(
          height: 52,
          child: TextButton(
            onPressed: () => Navigator.of(context).pop(_finished || byHand),
            child: Text(byHand ? 'Subir fotos a mano' : 'Volver a mi registro', style: ExpressType.bodyStrong),
          ),
        ),
      ],
    );
  }
}
