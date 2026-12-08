import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'call_overlay_sync.dart';
import 'driver_floating_offers.dart';
import 'driver_background_location.dart';
import 'friendly_app_error.dart';
import 'core/runtime_channel.dart';
import 'core/supabase_client.dart';
import 'document_read_card.dart';
import 'face_pilot_card.dart';
import 'services/express_service.dart';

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
    this.secondaryLabel,
    this.onSecondary,
  });

  final String title;
  final bool active;
  final String activeText;
  final String pendingText;
  final String actionLabel;
  final Future<void> Function() onActivate;
  // Permite desactivar un servicio activo desde su propia fila.
  final bool alwaysShowAction;
  // Acción extra, solo mientras el servicio está pendiente.
  final String? secondaryLabel;
  final Future<void> Function()? onSecondary;
}

/// Clave donde el conductor confirma a mano que dejó la batería de Express en
/// «Sin restricciones». Hay teléfonos (Honor, Xiaomi, Oppo...) cuyo ajuste propio
/// no figura en la lista de Android que la app puede leer.
String driverBatteryManualConfirmKey(String? accountId) =>
    'driver_battery_manual_confirm_v1_${accountId ?? 'anon'}';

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
  // Piloto de verificación facial: app_settings.luxand_face_pilot_enabled.
  bool _facePilotEnabled = false;

  Future<void> _load() async {
    final seq = ++_loadSeq;
    final statuses = await _readStatuses();
    var testEnabled = false;
    var facePilot = false;
    try {
      final settings = await widget.service.appSettings(forceRefresh: true);
      testEnabled = settings['driver_phone_test_enabled'] == true;
      facePilot = settings['luxand_face_pilot_enabled'] == true;
    } catch (_) {}
    if (!mounted || seq != _loadSeq) return;
    setState(() {
      items = statuses;
      _phoneTestEnabled = testEnabled;
      _facePilotEnabled = facePilot;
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
    // Android: la app está fuera de la lista de ahorro de batería (Sin restricciones).
    var batteryUnrestricted = false;
    if (android) {
      try {
        batteryUnrestricted =
            await Permission.ignoreBatteryOptimizations.isGranted;
      } catch (_) {}
    }
    var batteryManualConfirm = false;
    if (android) {
      try {
        final prefs = await SharedPreferences.getInstance();
        batteryManualConfirm = prefs.getBool(
                driverBatteryManualConfirmKey(widget.service.userId)) ==
            true;
      } catch (_) {}
    }
    final bubbleOn =
        await DriverFloatingOfferSettings(accountId: widget.service.userId).isEnabled();

    return [
      _ServiceStatus(
        title: 'Ubicación (GPS)',
        active: locationOn && gpsPermitted,
        activeText: android
            ? 'Permiso activo. Al estar En línea, Express mantiene un servicio de ubicación visible con notificación.'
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
      if (android)
        _ServiceStatus(
          title: 'Ubicación en segundo plano y batería',
          // Express no usa el permiso «Permitir siempre» (Google Play lo restringe):
          // sigue la ubicación con un servicio visible con notificación. Lo que sí
          // puede congelar el punto en el mapa es que la batería de Express esté
          // restringida, así que eso es lo que se revisa.
          active: gpsPermitted && (batteryUnrestricted || batteryManualConfirm),
          activeText: batteryUnrestricted
              ? 'Todo listo. La ubicación sigue activa con la pantalla bloqueada y la batería de Express está «Sin restricciones».'
              : 'Todo listo. Confirmaste que la batería de Express está «Sin restricciones». Si tu punto se congela al bloquear la pantalla, revisa ese ajuste.',
          pendingText: !gpsPermitted
              ? 'Pendiente. Primero permite la ubicación de Express (tarjeta de arriba).'
              : 'Pendiente. Pon la batería de Express en «Sin restricciones» para que tu punto en el mapa no se congele al bloquear la pantalla.',
          actionLabel: 'Abrir ajustes de Express',
          onActivate: () async {
            await openAppSettings();
          },
          // Si el teléfono no informa el cambio (p. ej. Honor, Xiaomi, Oppo), el
          // conductor puede confirmarlo él mismo. Solo se ofrece con el GPS listo.
          secondaryLabel: gpsPermitted && !batteryUnrestricted
              ? 'Ya la puse en «Sin restricciones»'
              : null,
          onSecondary: () async {
            try {
              final prefs = await SharedPreferences.getInstance();
              await prefs.setBool(
                driverBatteryManualConfirmKey(widget.service.userId),
                true,
              );
            } catch (_) {}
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

  @override
  Widget build(BuildContext context) {
    final rows = items;
    return Scaffold(
      appBar: AppBar(title: const Text('Permisos y servicios')),
      body: rows == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                const Text(
                  'Aquí ves qué servicios de Express están activos. Nada se activa solo: '
                  'tú decides cuándo cambiar cada uno.',
                ),
                const SizedBox(height: 16),
                for (final item in rows)
                  _ServiceCard(
                    item: item,
                    onActivate: () => _activate(item),
                    onSecondary: item.onSecondary == null
                        ? null
                        : () async {
                            await item.onSecondary!();
                            if (mounted) await _load();
                          },
                  ),
                if (_phoneTestEnabled) const _PhoneTestCard(),
                if (facePilotVisible(
                  enabled: _facePilotEnabled,
                  previewMode: ExpressRuntimeChannel.previewMode,
                ))
                  ...const [FacePilotCard(), DocumentReadCard()],
              ],
            ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({
    required this.item,
    required this.onActivate,
    this.onSecondary,
  });

  final _ServiceStatus item;
  final VoidCallback onActivate;
  final VoidCallback? onSecondary;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = item.active ? Colors.green.shade700 : Colors.orange.shade800;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  item.active ? Icons.check_circle_rounded : Icons.error_outline_rounded,
                  color: color,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text(
                  item.active ? 'Activo' : 'Pendiente',
                  style: TextStyle(color: color, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              item.active ? item.activeText : item.pendingText,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            if (!item.active || item.alwaysShowAction) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: onActivate,
                  child: Text(item.actionLabel),
                ),
              ),
            ],
            if (!item.active && item.secondaryLabel != null) ...[
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: onSecondary,
                  child: Text(item.secondaryLabel!),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Prueba de teléfono: el conductor se manda un aviso de prueba y confirma si le
/// llegó y sonó. Cada prueba queda en el historial del panel.
class _PhoneTestCard extends StatefulWidget {
  const _PhoneTestCard();

  @override
  State<_PhoneTestCard> createState() => _PhoneTestCardState();
}

class _PhoneTestCardState extends State<_PhoneTestCard> {
  bool _busy = false;
  String? _testId;
  String? _message;

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final raw = await supabase.rpc('driver_phone_test_start_v1');
      final id = (raw is Map ? raw['test_id'] : null)?.toString();
      if (!mounted) return;
      setState(() {
        _testId = id;
        _message = 'Enviamos el aviso de prueba. Debería llegar en unos segundos '
            'y sonar. Cuando llegue, dinos qué pasó.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _message = friendlyAppError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _answer(bool heard) async {
    final id = _testId;
    if (id == null) return;
    setState(() => _busy = true);
    try {
      await supabase.rpc('driver_phone_test_answer_v1',
          params: {'p_test_id': id, 'p_heard': heard});
      if (!mounted) return;
      setState(() {
        _testId = null;
        _message = heard
            ? 'Perfecto: tu teléfono recibe y suena las solicitudes.'
            : 'Revisa que las notificaciones de Express estén activas, que el '
                'teléfono no esté en silencio ni en ahorro de batería, y vuelve '
                'a probar. Si sigue igual, escribe a soporte.';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _message = friendlyAppError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              const Icon(Icons.notifications_active_rounded),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Probar mi teléfono',
                    style: Theme.of(context).textTheme.titleMedium),
              ),
            ]),
            const SizedBox(height: 8),
            Text(
              'Te mandamos un aviso de prueba para comprobar que te llega y suena '
              'como una solicitud real.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            if (_message != null) ...[
              const SizedBox(height: 8),
              Text(_message!),
            ],
            const SizedBox(height: 12),
            if (_testId != null)
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton(
                  onPressed: _busy ? null : () => _answer(true),
                  child: const Text('Sí, me llegó y sonó'),
                ),
                OutlinedButton(
                  onPressed: _busy ? null : () => _answer(false),
                  child: const Text('No me llegó o no sonó'),
                ),
              ])
            else
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: _busy ? null : _start,
                  child: Text(_busy ? 'Enviando…' : 'Enviar aviso de prueba'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
