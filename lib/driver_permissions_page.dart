import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

import 'design/express_skeleton.dart';
import 'driver_notice_sheet.dart';
import 'driver_page_kit.dart';
import 'call_overlay_sync.dart';
import 'driver_floating_offers.dart';
import 'driver_background_location.dart';
import 'friendly_app_error.dart';
import 'core/supabase_client.dart';
import 'services/express_service.dart';
import 'platform_support.dart';

/// Un servicio que el conductor puede tener activo o pendiente. La pantalla solo
/// informa: nada se activa al abrirla, y cada acción requiere un toque del usuario.
class _ServiceStatus {
  const _ServiceStatus({
    required this.title,
    required this.active,
    required this.activeText,
    required this.pendingText,
    required this.actionLabel,
    required this.onActivate,
    this.alwaysShowAction = false,
  });

  final String title;
  final bool active;
  final String activeText;
  final String pendingText;
  final String actionLabel;
  final Future<void> Function() onActivate;
  // Permite desactivar un servicio activo desde su propia fila.
  final bool alwaysShowAction;
}

/// Permisos y servicios del conductor: GPS, notificaciones, llamadas y ventana
/// flotante. Cada servicio muestra si está activo o pendiente, y el botón lleva a
/// los ajustes del servicio indicado.
class DriverPermissionsPage extends StatefulWidget {
  const DriverPermissionsPage({super.key, required this.service});

  final ExpressService service;

  @override
  State<DriverPermissionsPage> createState() => _DriverPermissionsPageState();
}

class _DriverPermissionsPageState extends State<DriverPermissionsPage>
    with WidgetsBindingObserver {
  List<_ServiceStatus>? items;
  // Solo se publica la lectura más reciente: una lectura anterior no pisa el estado nuevo.
  int _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Al volver de los ajustes del sistema se vuelve a leer cada permiso real.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_load());
  }

  // Interruptor del panel: app_settings.driver_phone_test_enabled.
  bool _phoneTestEnabled = false;

  Future<void> _load() async {
    final seq = ++_loadSeq;
    final statuses = await _readStatuses();
    var testEnabled = false;
    try {
      final settings = await widget.service.appSettings(forceRefresh: true);
      testEnabled = settings['driver_phone_test_enabled'] == true;
    } catch (_) {}
    if (!mounted || seq != _loadSeq) return;
    setState(() {
      items = statuses;
      _phoneTestEnabled = testEnabled;
    });
  }

  Future<void> _activate(_ServiceStatus item) async {
    await item.onActivate();
    if (mounted) await _load();
  }

  Future<List<_ServiceStatus>> _readStatuses() async {
    final locationOn = await Geolocator.isLocationServiceEnabled();
    final locationPermission = await Geolocator.checkPermission();
    final android = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final gpsPermitted = locationPermission == LocationPermission.always ||
        locationPermission == LocationPermission.whileInUse;
    final notifications = await Permission.notification.status;
    final microphone = await Permission.microphone.status;
    final overlay = await isOverlayGranted();
    final bubbleOn =
        await DriverFloatingOfferSettings(accountId: widget.service.userId).isEnabled();

    return [
      _ServiceStatus(
        title: 'Ubicación (GPS)',
        active: locationOn && gpsPermitted,
        activeText: android
            ? 'Permiso activo. Al estar En línea, Express mantiene un servicio de ubicación visible con notificación.'
            : expressIsIOS
                ? 'Activo. Al estar En línea, Express comparte tu ubicación aunque cambies de app.'
                : 'Activo. Express usa tu ubicación para ofrecerte viajes cercanos.',
        pendingText: !locationOn
            ? 'Pendiente. El GPS del teléfono está apagado. Se necesita activarlo para recibir viajes cercanos.'
            : 'Pendiente. Permite la ubicación de Express mientras usas la app para recibir viajes cercanos.',
        actionLabel: !locationOn
            ? 'Activar GPS'
            : 'Permitir ubicación',
        onActivate: () async {
          if (!locationOn) {
            await Geolocator.openLocationSettings();
          } else if (locationPermission == LocationPermission.denied) {
            await ensureDriverBackgroundLocation(context);
          } else if (locationPermission == LocationPermission.deniedForever) {
            await Geolocator.openAppSettings();
          } else {
            await Geolocator.requestPermission();
          }
        },
      ),
      _ServiceStatus(
        title: 'Notificaciones',
        active: notifications.isGranted,
        activeText: 'Activo. Te avisamos de las nuevas solicitudes.',
        pendingText: 'Pendiente. Sin notificaciones no verás los avisos de nuevas solicitudes.',
        actionLabel: 'Permitir notificaciones',
        onActivate: () async {
          final result = await Permission.notification.request();
          if (result.isPermanentlyDenied) await openAppSettings();
        },
      ),
      _ServiceStatus(
        title: 'Llamadas',
        active: microphone.isGranted,
        activeText: 'Activo. Tienes el micrófono para llamar y recibir llamadas dentro de la app.',
        pendingText: 'Pendiente. Se necesita el micrófono para llamar a tus clientes.',
        actionLabel: 'Permitir micrófono',
        onActivate: () async {
          final result = await Permission.microphone.request();
          if (result.isPermanentlyDenied) await openAppSettings();
        },
      ),
      // iPhone no permite dibujar sobre otras apps: la fila no existe.
      if (!expressIsIOS)
      _ServiceStatus(
        title: 'Ventana flotante',
        active: overlay && bubbleOn,
        activeText: 'Activo. Puede mostrar la burbuja sobre otras aplicaciones cuando Express está en segundo plano.',
        pendingText: overlay
            ? 'Permiso concedido. La burbuja está apagada: actívala si quieres verla.'
            : 'Pendiente. Puede mostrar la burbuja sobre otras aplicaciones cuando Express está en segundo plano. Es opcional y depende de los permisos del teléfono.',
        actionLabel: !overlay
            ? 'Acceso a la burbuja flotante'
            : bubbleOn
                ? 'Desactivar burbuja'
                : 'Activar burbuja',
        alwaysShowAction: true,
        onActivate: () async {
          // Abrir Ajustes de Android no registra nada: solo la elección del interruptor
          // (Activar/Desactivar) cambia la preferencia de Express.
          if (!overlay) {
            await openOverlayPermissionSettings();
          } else {
            await setBubbleEnabledByDriver(widget.service, !bubbleOn);
          }
        },
      ),
    ];
  }

  static const _icons = <String, IconData>{
    'Ubicación (GPS)': Icons.location_on_rounded,
    'Notificaciones': Icons.notifications_rounded,
    'Llamadas': Icons.mic_rounded,
    'Ventana flotante': Icons.layers_rounded,
  };

  /// Lo opcional se explica antes de encender o apagar nada.
  Future<void> _configure(_ServiceStatus item) async {
    final go = await showDriverSheet<bool>(
      context,
      builder: (context) => [
        DriverBadgeMessage(
          icon: _icons[item.title] ?? Icons.settings_rounded,
          title: item.title,
          text: item.active ? item.activeText : item.pendingText,
        ),
        const SizedBox(height: 8),
        DriverSheetButton(
          label: item.actionLabel,
          onPressed: () => Navigator.pop(context, true),
        ),
        const SizedBox(height: 10),
        DriverSheetButton(
          label: 'Cerrar',
          outlined: true,
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    );
    if (go == true && mounted) await _activate(item);
  }

  Widget _row(_ServiceStatus item) {
    final optional = item.alwaysShowAction;
    final onActivate = optional ? () => _configure(item) : () => _activate(item);
    // El estado ya lo dice la etiqueta.
    final text = (item.active ? item.activeText : item.pendingText)
        .replaceFirst(RegExp(r'^(Activo|Pendiente)\. '), '');
    return DriverRow(
      icon: _icons[item.title] ?? Icons.settings_rounded,
      tone: item.active || optional ? DriverTone.blue : DriverTone.wait,
      title: item.title,
      subtitle: text,
      fullText: true,
      chip: item.active
          ? 'Activo'
          : optional
              ? 'Configurar'
              : item.actionLabel.startsWith('Activar')
                  ? 'Activar'
                  : 'Permitir',
      chipTone: item.active ? DriverTone.ok : DriverTone.blue,
      chevron: !item.active || optional,
      onTap: item.active && !optional ? null : onActivate,
    );
  }

  @override
  Widget build(BuildContext context) {
    final rows = items;
    return DriverPage(
      title: 'Permisos y servicios',
      tabBar: false,
      body: rows == null ? const ExpressSkeleton(ExpressSkeletonKind.list) : null,
      children: [
        const DriverText(
          'Aquí ves qué servicios de Express están activos. Nada se activa solo: '
          'tú decides cuándo cambiar cada uno.',
        ),
        if (rows != null)
          DriverSheetCard(children: [for (final item in rows) _row(item)]),
        if (_phoneTestEnabled) const DriverPhoneTest(),
      ],
    );
  }
}

/// Prueba de teléfono: el conductor se manda un aviso de prueba y confirma si le
/// llegó y sonó. Cada prueba queda en el historial del panel.
class DriverPhoneTest extends StatefulWidget {
  /// Solo para pruebas: reemplaza la llamada al servidor.
  final Future<Object?> Function(String fn, Map<String, dynamic>? params)? call;
  const DriverPhoneTest({super.key, this.call});

  @override
  State<DriverPhoneTest> createState() => _DriverPhoneTestState();
}

class _DriverPhoneTestState extends State<DriverPhoneTest> {
  bool _busy = false;
  String? _testId;
  String? _message;
  DriverTone _tone = DriverTone.blue;

  Future<Object?> _call(String fn, [Map<String, dynamic>? params]) {
    final call = widget.call;
    return call != null ? call(fn, params) : supabase.rpc(fn, params: params);
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final raw = await _call('driver_phone_test_start_v1');
      final id = (raw is Map ? raw['test_id'] : null)?.toString();
      if (!mounted) return;
      setState(() => _testId = id);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _message = friendlyAppError(e);
        _tone = DriverTone.bad;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (mounted && _testId != null) await _ask();
  }

  /// Si se cierra sin contestar, el botón vuelve a abrir la pregunta.
  Future<void> _ask() async {
    final heard = await showDriverSheet<bool>(
      context,
      builder: (context) => [
        const DriverSheetTitle('Probar mi teléfono'),
        const DriverText('Enviamos el aviso de prueba. Debería llegar en unos '
            'segundos y sonar. Cuando llegue, dinos qué pasó.'),
        const SizedBox(height: 14),
        DriverSheetButton(
          label: 'Sí, me llegó y sonó',
          onPressed: () => Navigator.pop(context, true),
        ),
        const SizedBox(height: 10),
        DriverSheetButton(
          label: 'No me llegó o no sonó',
          outlined: true,
          onPressed: () => Navigator.pop(context, false),
        ),
      ],
    );
    if (heard != null && mounted) await _answer(heard);
  }

  Future<void> _answer(bool heard) async {
    final id = _testId;
    if (id == null) return;
    setState(() => _busy = true);
    try {
      await _call(
          'driver_phone_test_answer_v1', {'p_test_id': id, 'p_heard': heard});
      if (!mounted) return;
      setState(() {
        _testId = null;
        _tone = heard ? DriverTone.ok : DriverTone.wait;
        _message = heard
            ? 'Perfecto: tu teléfono recibe y suena las solicitudes.'
            : 'Revisa que las notificaciones de Express estén activas, que el '
                'teléfono no esté en silencio ni en ahorro de batería, y vuelve '
                'a probar. Si sigue igual, escribe a soporte.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _message = friendlyAppError(e);
        _tone = DriverTone.bad;
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const DriverHeading('Probar mi teléfono'),
          const SizedBox(height: 8),
          const DriverText('Te mandamos un aviso de prueba para comprobar que te '
              'llega y suena como una solicitud real.'),
          if (_message != null) ...[
            const SizedBox(height: 12),
            DriverBanner(
              tone: _tone,
              icon: _tone == DriverTone.ok
                  ? Icons.check_circle_rounded
                  : Icons.info_rounded,
              title: _message!,
            ),
          ],
          const SizedBox(height: 12),
          DriverSheetButton(
            label: _busy
                ? 'Enviando…'
                : _testId != null
                    ? 'Contestar la prueba'
                    : 'Enviar aviso de prueba',
            onPressed: _busy ? null : (_testId != null ? _ask : _start),
          ),
        ],
      );
}
