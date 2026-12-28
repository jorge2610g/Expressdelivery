import 'startup_profile.dart';
import 'core/supabase_client.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;

import 'package:flutter/material.dart';

import 'core/account_device_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'connected_experience.dart';
import 'core/runtime_channel.dart';
import 'driver_registration_web_portal.dart';
import 'express_splash.dart';
import 'location_service.dart';
import 'map_provider.dart';
import 'mode_chooser.dart';
import 'phone_verification_page.dart';
import 'services/express_service.dart';

class ConnectedAppShell extends StatefulWidget {
  final VoidCallback onExit;
  const ConnectedAppShell({super.key, required this.onExit});

  @override
  State<ConnectedAppShell> createState() => _ConnectedAppShellState();
}

class _ConnectedAppShellState extends State<ConnectedAppShell> {
  final service = ExpressService();
  int refresh = 0;
  StartupProfile? _onlineProfile;
  late Future<Map<String, dynamic>?> bootstrapFuture;
  Map<String, dynamic>? initialPassengerState;
  Map<String, dynamic>? initialPassengerLanding;
  double? initialPassengerLatitude;
  double? initialPassengerLongitude;
  bool passengerLandingRefreshInFlight = false;
  // Verificación por SMS (solo cuentas nuevas de Bolivia, si el servidor la pide).
  bool phoneVerificationRequired = false;
  String? phoneVerificationPhone;
  // Usuario nuevo sin modo elegido: se muestra «¿Cómo quieres usar Express?».
  bool modeChoiceRequired = false;
  bool startAsDriverRequest = false;

  @override
  void initState() {
    super.initState();
    bootstrapFuture = _bootstrap();
  }

  String get _accountBootstrapCacheKey =>
      'express_account_bootstrap_v1_' + service.userId;

  String get _passengerLandingCacheKey =>
      'express_passenger_landing_v1_' + service.userId;

  Future<void> _cacheAccountBootstrap(Map<String, dynamic> account) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _accountBootstrapCacheKey,
        jsonEncode(<String, dynamic>{
          'saved_at': DateTime.now().toUtc().toIso8601String(),
          'account': account,
        }),
      );
    } catch (_) {}
  }

  String get _localModeChosenKey => 'mode_chosen_v1_' + service.userId;

  Future<bool> _hasLocalModeMark() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(_localModeChosenKey) == true;
    } catch (_) {
      return false;
    }
  }

  /// Marca local por usuario + parche del caché de cuenta, para que la pantalla
  /// no se repita aunque el servidor tarde o falle al marcar.
  Future<void> _setLocalModeMark() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_localModeChosenKey, true);
      final raw = prefs.getString(_accountBootstrapCacheKey);
      if (raw != null) {
        final data = Map<String, dynamic>.from(jsonDecode(raw) as Map);
        final account = Map<String, dynamic>.from(data['account'] as Map);
        account['mode_chosen_at'] = DateTime.now().toUtc().toIso8601String();
        data['account'] = account;
        await prefs.setString(_accountBootstrapCacheKey, jsonEncode(data));
      }
    } catch (_) {}
  }

  Future<void> _recordModeChosen() async {
    await _setLocalModeMark();
    unawaited(service.markModeChosen());
  }

  Future<Map<String, dynamic>?> _readCachedAccountBootstrap() async {
    try {
      await awaitAccountDeviceCacheReady();
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_accountBootstrapCacheKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final savedAt =
          DateTime.tryParse(decoded['saved_at']?.toString() ?? '')?.toUtc();
      final account = decoded['account'];
      if (savedAt == null ||
          account is! Map ||
          DateTime.now().toUtc().difference(savedAt) >
              const Duration(days: 7)) {
        return null;
      }
      return Map<String, dynamic>.from(account);
    } catch (_) {
      return null;
    }
  }

  Future<void> _cachePassengerLanding(
    Map<String, dynamic> landing,
    double latitude,
    double longitude,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _passengerLandingCacheKey,
        jsonEncode(<String, dynamic>{
          'saved_at': DateTime.now().toUtc().toIso8601String(),
          'latitude': latitude,
          'longitude': longitude,
          'landing': landing,
        }),
      );
    } catch (_) {
      // El cache local nunca debe bloquear el splash.
    }
  }

  Future<Map<String, dynamic>?> _readCachedPassengerLanding() async {
    try {
      await awaitAccountDeviceCacheReady();
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_passengerLandingCacheKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;

      final savedAt =
          DateTime.tryParse(decoded['saved_at']?.toString() ?? '')?.toUtc();
      if (savedAt == null ||
          DateTime.now().toUtc().difference(savedAt) >
              const Duration(days: 30)) {
        return null;
      }

      final latitude = (decoded['latitude'] as num?)?.toDouble();
      final longitude = (decoded['longitude'] as num?)?.toDouble();
      final landing = decoded['landing'];
      if (latitude == null || longitude == null || landing is! Map) {
        return null;
      }

      initialPassengerLatitude = latitude;
      initialPassengerLongitude = longitude;
      return <String, dynamic>{
        ...Map<String, dynamic>.from(landing),
        '_local_cache': true,
        '_cache_saved_at': savedAt.toIso8601String(),
        '_cache_latitude': latitude,
        '_cache_longitude': longitude,
      };
    } catch (_) {
      return null;
    }
  }

  // Sin ubicación ni caché válida no inventamos cobertura ni zona: devolvemos
  // null y el pasajero resuelve su propio estado (ubicación requerida o zona no
  // disponible) en lugar de mostrar datos fabricados sin conexión.
  Future<Map<String, dynamic>?> _preparePassengerLanding({bool refreshZoneConfig = false}) async {
    final locationService = const ExpressLocationService();
    final cachedLanding = await _readCachedPassengerLanding();
    final cachedLatitude = initialPassengerLatitude;
    final cachedLongitude = initialPassengerLongitude;
    final cachedSavedAt = DateTime.tryParse(
      cachedLanding?['_cache_saved_at']?.toString() ?? '',
    )?.toUtc();

    // Normal navigation is cache-first. A fresh local landing does not need a
    // GPS request nor another zone RPC just to redraw the same city/currency.
    if (!refreshZoneConfig &&
        cachedLanding != null &&
        cachedSavedAt != null &&
        DateTime.now().toUtc().difference(cachedSavedAt) <=
            ExpressLocationService.passiveCacheMaxAge) {
      return cachedLanding;
    }

    final position = await locationService.passivePosition();
    if (position == null) {
      return cachedLanding;
    }

    initialPassengerLatitude = position.latitude;
    initialPassengerLongitude = position.longitude;

    // If the user is still essentially in the same place, refresh only the
    // device cache. This avoids backend zone/currency calls on routine opens.
    if (cachedLanding != null &&
        cachedLatitude != null &&
        cachedLongitude != null) {
      final movedMeters = locationService.distanceMeters(
        fromLatitude: cachedLatitude,
        fromLongitude: cachedLongitude,
        toLatitude: position.latitude,
        toLongitude: position.longitude,
      );
      if (!refreshZoneConfig && movedMeters < 750) {
        final stableLanding = Map<String, dynamic>.from(cachedLanding)
          ..removeWhere((key, _) => key.startsWith('_cache_') || key == '_local_cache');
        await _cachePassengerLanding(
          stableLanding,
          position.latitude,
          position.longitude,
        );
        return <String, dynamic>{
          ...stableLanding,
          '_local_cache': true,
          '_cache_saved_at': DateTime.now().toUtc().toIso8601String(),
          '_cache_latitude': position.latitude,
          '_cache_longitude': position.longitude,
        };
      }
    }

    try {
      final previous = await service
          .currentOperatingContext()
          .timeout(const Duration(seconds: 5));
      final detected = await service
          .zoneContext(
            latitude: position.latitude,
            longitude: position.longitude,
            audience: 'passenger',
            persistZone: false,
          )
          .timeout(const Duration(seconds: 8));

      var resolved = Map<String, dynamic>.from(detected);
      final zone = detected['zone'] is Map
          ? Map<String, dynamic>.from(detected['zone'] as Map)
          : <String, dynamic>{};
      final previousCountry =
          previous['country_code']?.toString().trim().toUpperCase() ?? '';
      final detectedCountry =
          zone['country_code']?.toString().trim().toUpperCase() ?? '';

      if (detected['inside_coverage'] == true &&
          detectedCountry.isNotEmpty) {
        if (previousCountry.isNotEmpty &&
            previousCountry != detectedCountry) {
          resolved = <String, dynamic>{
            ...resolved,
            'country_change_declined': true,
            'previous_context': previous,
          };
        } else {
          await service
              .setMyZoneFromLocation(
                latitude: position.latitude,
                longitude: position.longitude,
              )
              .timeout(const Duration(seconds: 5));
        }
      }

      await _cachePassengerLanding(
        resolved,
        position.latitude,
        position.longitude,
      );
      return <String, dynamic>{
        ...resolved,
        '_cache_saved_at': DateTime.now().toUtc().toIso8601String(),
        '_cache_latitude': position.latitude,
        '_cache_longitude': position.longitude,
      };
    } catch (_) {
      return cachedLanding;
    }
  }

  Future<void> _refreshPassengerLandingInBackground() async {
    if (passengerLandingRefreshInFlight) return;
    passengerLandingRefreshInFlight = true;
    try {
      final next = await _preparePassengerLanding(refreshZoneConfig: true);
      if (!mounted) return;
      setState(() => initialPassengerLanding = next);
    } finally {
      passengerLandingRefreshInFlight = false;
    }
  }

  Future<Map<String, dynamic>?> _bootstrap() async {
    Map<String, dynamic>? account;
    try {
      _onlineProfile = null;
      final session = supabase.auth.currentSession;
      account = await service.myUser(forceRefresh: true);
      if (account != null) {
        _onlineProfile = StartupProfile(
          account,
          () => session != null && identical(supabase.auth.currentSession, session),
          DateTime.now().toUtc(),
        );
        await _cacheAccountBootstrap(account);
      }
    } catch (_) {
      account = await _readCachedAccountBootstrap();
      if (account == null) rethrow;
    }

    if (account != null) {
      // The map has a safe fallback; quota refresh must not hold the shell.
      unawaited(ExpressMapProvider.initializeQuotaGuard().catchError((_) {}));
      // Falla en abierto: ante cualquier error no se bloquea a nadie.
      final sms = await service.phoneSignupVerification();
      phoneVerificationRequired = sms['required'] == true;
      phoneVerificationPhone = sms['phone']?.toString();
    }

    modeChoiceRequired = false;
    if (account != null) {
      try {
        if (modeChooserCandidate(account) && await _hasLocalModeMark()) {
          // Marca local sin marca en el servidor: reintento en segundo plano.
          unawaited(service.markModeChosen());
        } else if (modeChooserCandidate(account)) {
          final profile = await service.myDriverProfile();
          if (shouldShowModeChooser(account, hasDriverProfile: profile != null)) {
            // Registro de conductores cerrado en su ciudad: entra directo como pasajero, sin
            // marcar nada, por si se abre después.
            modeChoiceRequired = await service.canBecomeDriver();
          } else {
            unawaited(_recordModeChosen());
          }
        }
      } catch (_) {
        modeChoiceRequired = false; // sin red no se bloquea a nadie
      }
    }

    if (account != null &&
        account['account_status']?.toString() == 'active' &&
        account['active_mode']?.toString() != 'driver') {
      // Never make the first authenticated frame wait for a live GPS fix.
      // Show the last local landing (or a neutral ride shell) immediately and
      // improve location/zone in the background.
      initialPassengerLanding = await _readCachedPassengerLanding();
      unawaited(_refreshPassengerLandingInBackground());
      try {
        initialPassengerState = await service.preloadPassengerHomeState();
      } catch (_) {
        initialPassengerState = null;
        // PassengerMapHome continuará con el estado local/cacheado disponible.
      }
    } else {
      initialPassengerState = null;
      initialPassengerLanding = null;
      initialPassengerLatitude = null;
      initialPassengerLongitude = null;
    }

    return account;
  }

  void _retryBootstrap() {
    startAsDriverRequest = false;
    setState(() {
      refresh++;
      bootstrapFuture = _bootstrap();
    });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>?>(
      key: ValueKey('account-' + refresh.toString()),
      future: bootstrapFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const ExpressSplashPage();
        }

        if (snapshot.hasError || snapshot.data == null) {
          return Scaffold(
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Card(
                  margin: const EdgeInsets.all(24),
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.sync_problem_rounded, size: 52),
                        const SizedBox(height: 14),
                        const Text(
                          'No pudimos cargar tu perfil',
                          style: TextStyle(
                            fontSize: 23,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Tu sesión está abierta, pero la aplicación no pudo leer el perfil. Puedes reintentar sin cerrar sesión.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF667085),
                            height: 1.45,
                          ),
                        ),
                        if (snapshot.hasError &&
                            ExpressRuntimeChannel.previewMode) ...[
                          const SizedBox(height: 10),
                          Text(
                            snapshot.error.toString(),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Color(0xFF98A2B3),
                            ),
                          ),
                        ],
                        const SizedBox(height: 18),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _retryBootstrap,
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('Reintentar'),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: widget.onExit,
                          icon: const Icon(Icons.logout_rounded),
                          label: const Text('Cerrar sesión'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        final status = snapshot.data!['account_status']?.toString() ?? 'active';
        if (status != 'active') {
          return Scaffold(
            body: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Card(
                  margin: const EdgeInsets.all(24),
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          status == 'blocked'
                              ? Icons.block_rounded
                              : Icons.pause_circle_outline_rounded,
                          size: 56,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          status == 'blocked'
                              ? 'Cuenta bloqueada'
                              : 'Cuenta suspendida',
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Tu cuenta no puede usar viajes, delivery, chat ni pagos en este momento. Contacta a soporte de Express.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Color(0xFF667085),
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 20),
                        FilledButton.icon(
                          onPressed: widget.onExit,
                          icon: const Icon(Icons.logout_rounded),
                          label: const Text('Cerrar sesión'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        }

        final activeMode =
            snapshot.data!['active_mode']?.toString() ?? 'passenger';

        if (phoneVerificationRequired) {
          return PhoneVerificationGate(
            service: service,
            phone: phoneVerificationPhone,
            onSignOut: widget.onExit,
            onVerified: _retryBootstrap,
            // Si el proveedor de SMS falla no se deja a nadie sin entrar.
            onSkip: () => setState(() => phoneVerificationRequired = false),
          );
        }

        if (modeChoiceRequired &&
            snapshot.data!['account_status']?.toString() == 'active') {
          return ModeChooserPage(
            onPassenger: () {
              unawaited(_recordModeChosen());
              setState(() => modeChoiceRequired = false);
            },
            onDriver: () async {
              await _setLocalModeMark();
              unawaited(service.markModeChosen());
              if (kIsWeb && !ExpressRuntimeChannel.webDriverModeAllowed) {
                if (!mounted) return;
                await Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const ExpressDriverRegistrationWebPortal(),
                ));
                if (mounted) setState(() => modeChoiceRequired = false);
                return;
              }
              if (mounted) {
                setState(() {
                  modeChoiceRequired = false;
                  startAsDriverRequest = true;
                });
              }
            },
          );
        }

        // Se consume una sola vez: ConnectedExperience lo lee en initState.
        final startDriver = startAsDriverRequest;
        startAsDriverRequest = false;
        return ConnectedExperience(
          onExit: widget.onExit,
          startAsDriverRequest: startDriver,
          initialMode: activeMode,
          startupProfile: identical(snapshot.data, _onlineProfile?.row)
              ? _onlineProfile
              : null,
          initialPassengerState: initialPassengerState,
          initialPassengerLanding: initialPassengerLanding,
          initialPassengerLatitude: initialPassengerLatitude,
          initialPassengerLongitude: initialPassengerLongitude,
        );
      },
    );
  }
}

/// Pantalla intermedia: abre la verificación y, al terminar, reinicia el arranque.
class PhoneVerificationGate extends StatefulWidget {
  final ExpressService service;
  final String? phone;
  final VoidCallback onSignOut;
  final VoidCallback onVerified;
  final VoidCallback onSkip;

  const PhoneVerificationGate({
    super.key,
    required this.service,
    required this.phone,
    required this.onSignOut,
    required this.onVerified,
    required this.onSkip,
  });

  @override
  State<PhoneVerificationGate> createState() => _PhoneVerificationGateState();
}

class _PhoneVerificationGateState extends State<PhoneVerificationGate> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  Future<void> _open() async {
    if (!mounted) return;
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => PhoneVerificationPage(
          service: widget.service,
          initialPhone: widget.phone,
          onSignOut: widget.onSignOut,
        ),
      ),
    );
    if (!mounted) return;
    if (ok == true) {
      widget.onVerified();
    } else if (ok == false) {
      widget.onSkip();
    }
  }

  @override
  Widget build(BuildContext context) =>
      const Scaffold(body: Center(child: CircularProgressIndicator()));
}
