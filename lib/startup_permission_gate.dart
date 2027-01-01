import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import 'express_splash.dart';
import 'location_service.dart';

const _startupPlatformTimeout = Duration(seconds: 8);

Future<T> _startupWait<T>(Future<T> operation, String message) {
  return operation.timeout(
    _startupPlatformTimeout,
    onTimeout: () => throw TimeoutException(message, _startupPlatformTimeout),
  );
}

/// Asks for location once before entering Express. Whoever says no, or has the
/// GPS off, enters anyway and picks the spot on the map (App Store 5.1.1).
///
/// Foreground location is resolved before entering the transport experience so
/// Express can load the correct zone, currency, fares and pickup location.
/// Notifications are initialized by the visible connected experience and must
/// never hold the user on the startup splash.
///
/// Camera, microphone and media permissions remain feature-scoped and are
/// requested only when the user opens the corresponding feature.
class ExpressStartupPermissionGate extends StatefulWidget {
  final Widget child;
  final VoidCallback? onReady;

  const ExpressStartupPermissionGate({
    super.key,
    required this.child,
    this.onReady,
  });

  @override
  State<ExpressStartupPermissionGate> createState() =>
      _ExpressStartupPermissionGateState();
}

class _ExpressStartupPermissionGateState
    extends State<ExpressStartupPermissionGate>
    with WidgetsBindingObserver {
  bool _running = false;
  bool _ready = false;
  bool _introShown = false;
  bool _readyCallbackSent = false;

  void _notifyReady() {
    if (_readyCallbackSent) return;
    _readyCallbackSent = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onReady?.call();
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_prepare());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_ready && !_running) {
      unawaited(_prepare(showIntro: false));
    }
  }

  Future<bool> _showIntroIfNeeded({
    required bool locationMissing,
    required bool notificationsMissing,
  }) async {
    if (_introShown || (!locationMissing && !notificationsMissing)) {
      return true;
    }
    _introShown = true;
    if (!mounted) return false;

    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.verified_user_outlined),
        title: const Text('Permisos de Express'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (locationMissing)
              const _PermissionReason(
                icon: Icons.location_on_outlined,
                title: 'Ubicación',
                text:
                    'Para detectar tu ciudad, moneda, tarifas, punto de recogida y servicios disponibles.',
              ),
            if (locationMissing && notificationsMissing)
              const SizedBox(height: 14),
            if (notificationsMissing)
              const _PermissionReason(
                icon: Icons.notifications_active_outlined,
                title: 'Notificaciones',
                text:
                    'Para avisarte de solicitudes, ofertas, cambios, cancelaciones y novedades de un viaje.',
              ),
            const SizedBox(height: 14),
            const Text(
              'Express no usa estos permisos para publicidad. Cámara, micrófono y fotos se pedirán solo cuando uses una función que los necesite.',
              style: TextStyle(height: 1.4),
            ),
          ],
        ),
        // Sin «Ahora no»: se rechaza en el aviso del teléfono y se entra igual.
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Continuar'),
          ),
        ],
      ),
    );

    return accepted == true;
  }

  Future<void> _prepare({bool showIntro = true}) async {
    if (_running || _ready) return;

    // Web has its own permission lifecycle. Browser geolocation and web push
    // must be requested by browser/user interaction and must never block the
    // authenticated shell during startup.
    if (kIsWeb) {
      if (!mounted) return;
      setState(() {
        _ready = true;
        _running = false;
      });
      _notifyReady();
      return;
    }

    setState(() {
      _running = true;
    });

    try {
      // Ask for location before touching FCM/notification plugins. Those
      // native services are optional to the GPS prompt and must not delay it.
      var locationPermission = await _startupWait(
        Geolocator.checkPermission(),
        'No se pudo revisar el permiso de ubicación. Vuelve a intentarlo.',
      );
      final locationMissing =
          locationPermission == LocationPermission.denied ||
          locationPermission == LocationPermission.deniedForever;

      if (showIntro) {
        final accepted = await _showIntroIfNeeded(
          locationMissing: locationMissing,
          notificationsMissing: false,
        );
        if (!accepted) return _enterWithoutLocation();
      }

      locationPermission = await _startupWait(
        Geolocator.checkPermission(),
        'No se pudo revisar el permiso de ubicación. Vuelve a intentarlo.',
      );
      if (locationPermission == LocationPermission.denied) {
        // Sin límite de tiempo: la persona puede estar leyendo el aviso.
        locationPermission = await Geolocator.requestPermission();
      }

      if (locationPermission == LocationPermission.denied ||
          locationPermission == LocationPermission.deniedForever) {
        return _enterWithoutLocation();
      }

      const locationService = ExpressLocationService();
      // A slow Android location service must not keep the user on the splash.
      // If its status channel times out, continue with the saved location (if
      // any) and let the map refresh GPS after the app is visible. A confirmed
      // disabled GPS still follows the explicit settings flow below.
      bool? locationServiceEnabled;
      try {
        locationServiceEnabled = await _startupWait(
          Geolocator.isLocationServiceEnabled(),
          'No se pudo comprobar el GPS.',
        );
      } on TimeoutException {
        locationServiceEnabled = null;
      }

      Position? position;
      if (locationServiceEnabled == false) {
        // GPS apagado/no disponible: Express puede iniciar únicamente si ya
        // existe una ubicación válida guardada del último uso.
        try {
          position = await _startupWait(
            locationService.fallbackPosition(),
            'La ubicación guardada tardó demasiado en cargarse.',
          );
        } on TimeoutException {
          position = null;
        }
        if (position == null) return _enterWithoutLocation();
      } else {
        // A valid permission + enabled location service is enough to enter.
        // Reuse a local fix immediately and refine GPS in the background so a
        // first-ever account never gets stuck on the splash waiting for a fix.
        try {
          position = await _startupWait(
            locationService.cachedPosition(
              maxAge: ExpressLocationService.persistentFallbackMaxAge,
            ),
            'La ubicación guardada tardó demasiado en cargarse.',
          );
        } on TimeoutException {
          // Location platform channels can be delayed during Android startup.
          // Keep the app usable and let its visible map request a fresh fix.
          position = null;
        }
        if (position == null) {
          unawaited(
            locationService.passivePosition().then((fresh) {
              if (fresh != null) {
                ExpressLocationService.primeStartupPosition(fresh);
              }
            }),
          );
        }
      }

      if (position != null) {
        ExpressLocationService.primeStartupPosition(position);
      }
      if (!mounted) return;
      setState(() {
        _ready = true;
        _running = false;
      });
      _notifyReady();
    } catch (_) {
      // Un fallo del teléfono al revisar permisos nunca deja a nadie afuera.
      _enterWithoutLocation();
    }
  }

  void _enterWithoutLocation() {
    ExpressLocationService.enteredWithoutLocation = true;
    if (!mounted) return;
    setState(() {
      _ready = true;
      _running = false;
    });
    _notifyReady();
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return widget.child;

    return const ExpressSplashPage();
  }
}

class _PermissionReason extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;

  const _PermissionReason({
    required this.icon,
    required this.title,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: const Color(0xFF0B57D0)),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(text, style: const TextStyle(height: 1.35)),
            ],
          ),
        ),
      ],
    );
  }
}
