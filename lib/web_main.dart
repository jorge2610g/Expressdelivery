import 'map_provider.dart';
import 'restaurant_login_intent.dart';
import 'sales_advisor.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'design/express_tokens.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_update_banner.dart';
import 'auth_entry.dart';
import 'connected_experience.dart' show ensureExpressContactPhone;
import 'connected_shell.dart';
import 'driver_registration_route_intent.dart';
import 'driver_registration_web_portal.dart';
import 'account_memory_reset.dart';
import 'core/account_device_cache.dart';
import 'core/runtime_access.dart';
import 'core/runtime_channel.dart';
import 'core/session_closed_guard.dart';
import 'core/supabase_client.dart';
import 'express_motion.dart';
import 'push_notifications.dart';
import 'whatsapp_verification_gate.dart';
import 'local_store_link.dart';
import 'local_store_login.dart';
import 'local_store_page.dart';
import 'local_store_session.dart';
import 'public_trip_share_page.dart';
import 'services/express_service.dart';
import 'startup_permission_gate.dart';
import 'express_splash.dart';
import 'whatsapp_ride_intent.dart';
import 'whatsapp_ride_preview_page.dart';

const _whatsAppPilotNumber = String.fromEnvironment(
  'EXPRESS_WHATSAPP_PILOT_NUMBER',
);

const expressPackageVersion = String.fromEnvironment(
  'EXPRESS_PACKAGE_VERSION',
  defaultValue: 'dev',
);
// Commit con el que se compiló esta copia de la web (lo pone el despliegue).
const expressWebCommit = String.fromEnvironment('EXPRESS_WEB_COMMIT');
const expressWebVersion = String.fromEnvironment(
  'EXPRESS_DISPLAY_VERSION',
  defaultValue: 'Express web',
);

String? expressTripShareTokenFromUri(Uri uri) {
  final raw = uri.queryParameters['trip_share']?.trim();
  if (raw == null || raw.isEmpty) return null;
  if (raw.length != 64) return null;
  if (raw.replaceAll(RegExp(r'[0-9a-fA-F]'), '').isNotEmpty) return null;
  return raw.toLowerCase();
}

bool expressIsDriverRegistrationUri(Uri uri) {
  final queryRequestsRegistration =
      uri.queryParameters['registro']?.trim().toLowerCase() == 'conductor';
  final pathSegments = uri.pathSegments
      .where((segment) => segment.trim().isNotEmpty)
      .map((segment) => segment.trim().toLowerCase())
      .toList(growable: false);
  final pathRequestsRegistration = pathSegments.length == 2 &&
      pathSegments[0] == 'registro' &&
      pathSegments[1] == 'conductor';
  return queryRequestsRegistration || pathRequestsRegistration;
}

bool expressShouldUseDriverRegistrationMode(
  Uri uri, {
  required bool hasPendingIntent,
}) =>
    hasPendingIntent || expressIsDriverRegistrationUri(uri);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final initialUri = Uri.base;
  final initialFragment = initialUri.fragment.toLowerCase();
  final initialQuery = initialUri.query.toLowerCase();
  final initialPasswordRecovery =
      initialFragment.contains('type=recovery') ||
      initialQuery.contains('type=recovery');

  final initialTripShareToken = expressTripShareTokenFromUri(initialUri);
  // Web propia de un local, o la vuelta de Google de quien empezó en ella.
  final storeLogin = takeLocalStoreLogin();
  final storeReturn = isAuthReturnUri(initialUri) ? storeLogin : null;
  final initialStoreSlug = localStoreSlugFromUri(initialUri) ?? storeReturn?.slug;
  // Antes de guardar nada: el menú no comparte sesión ni datos con la web.
  if (initialStoreSlug != null) isolateLocalStore(initialStoreSlug);

  // Enlace del QR de un asesor de ventas: se guarda el código para el registro.
  final initialSalesCode = salesCodeFromUri(initialUri);
  if (initialSalesCode != null) {
    await SalesCodeStore.save(initialSalesCode);
  }

  final initialWhatsAppRide = whatsAppRideRequestId(initialUri);
  final initialDriverRegistrationMode = expressShouldUseDriverRegistrationMode(
    initialUri,
    hasPendingIntent: hasPendingDriverRegistrationIntent,
  );
  if (expressIsDriverRegistrationUri(initialUri)) {
    rememberDriverRegistrationIntent();
  }

  // Retorno de OAuth de un acceso iniciado en /restaurantes/ (el verifier PKCE está en el
  // almacenamiento del portal): se completa allí, sin inicializar la sesión de pasajeros.
  if (initialStoreSlug == null && forwardRestaurantOAuthReturnIfPending()) return;

  Object? startupError;
  try {
    await Supabase.initialize(
      url: supabaseUrl,
      publishableKey: supabasePublishableKey,
      httpClient: SessionClosedHttpClient(http.Client()),
      authOptions: initialStoreSlug != null
          ? localStoreAuthOptions
          : const FlutterAuthClientOptions(),
    );
  } catch (e) {
    startupError = e;
  }

  if (startupError == null) {
    // Sesión restaurada desde el almacenamiento del navegador: si pertenece a
    // otra cuenta que la última usada, la caché anterior se borra antes de
    // pintar la primera pantalla.
    try {
      await switchAccountDeviceCachesIfNeeded(
        supabase.auth.currentUser?.id,
        clearMemory: forgetAccountMemory,
      );
    } catch (error) {
      debugPrint('Express account cache switch failed: $error');
    }
  }

  await ExpressMapProvider.primeVectorMapFlag();
  final initialAdvisorPortal = await SalesPortalIntent.wanted();

  runApp(
    ExpressWebApp(
      startupError: startupError,
      initialPasswordRecovery: initialPasswordRecovery,
      initialTripShareToken: initialTripShareToken,
      initialStoreSlug: initialStoreSlug,
      initialStoreCart: storeReturn?.cart ?? '',
      initialWhatsAppRide: initialWhatsAppRide,
      initialDriverRegistrationMode: initialDriverRegistrationMode,
      initialAdvisorPortal: initialAdvisorPortal,
    ),
  );
}

class ExpressWebApp extends StatefulWidget {
  final Object? startupError;
  final bool initialPasswordRecovery;
  final String? initialTripShareToken;
  final String? initialStoreSlug;
  final String initialStoreCart;
  final String? initialWhatsAppRide;
  final bool initialDriverRegistrationMode;
  final bool initialAdvisorPortal;

  const ExpressWebApp({
    super.key,
    this.startupError,
    this.initialPasswordRecovery = false,
    this.initialTripShareToken,
    this.initialStoreSlug,
    this.initialStoreCart = '',
    this.initialWhatsAppRide,
    this.initialDriverRegistrationMode = false,
    this.initialAdvisorPortal = false,
  });

  @override
  State<ExpressWebApp> createState() => _ExpressWebAppState();
}

class _ExpressWebAppState extends State<ExpressWebApp> {
  StreamSubscription<AuthState>? _authSubscription;
  late bool _passwordRecoveryMode;
  late bool _driverRegistrationMode;
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();

  static bool _uriIndicatesPasswordRecovery() {
    final uri = Uri.base;
    final fragment = uri.fragment.toLowerCase();
    final query = uri.query.toLowerCase();
    return fragment.contains('type=recovery') || query.contains('type=recovery');
  }

  @override
  void initState() {
    super.initState();
    _passwordRecoveryMode =
        widget.initialPasswordRecovery || _uriIndicatesPasswordRecovery();
    _driverRegistrationMode = widget.initialStoreSlug == null &&
        (widget.initialDriverRegistrationMode ||
            expressIsDriverRegistrationUri(Uri.base));

    if (_driverRegistrationMode && supabase.auth.currentSession != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) completeDriverRegistrationIntent();
      });
    }

    if (widget.startupError == null) {
      SessionClosedGuard.instance.attach(
        navigatorKey: _navigatorKey,
        messengerKey: _messengerKey,
        // Lo mismo que [_signOut] y [_exitExperience].
        beforeSignOut: [
          if (widget.initialStoreSlug == null) stopPushBeforeSignOut,
          SalesPortalIntent.clear,
        ],
        afterSignOut: [
          () async => ExpressRuntimeChannel.resetForSignedOutUser(),
        ],
      );
      _authSubscription = supabase.auth.onAuthStateChange.listen((state) {
        if (!mounted) return;
        if (state.event == AuthChangeEvent.passwordRecovery) {
          setState(() => _passwordRecoveryMode = true);
        } else if (state.event == AuthChangeEvent.signedOut) {
          clearDriverRegistrationIntent();
          unawaited(clearAccountDeviceCaches(clearMemory: forgetAccountMemory));
          setState(() => _passwordRecoveryMode = false);
        } else if (state.event == AuthChangeEvent.signedIn) {
          if (_driverRegistrationMode) {
            completeDriverRegistrationIntent();
          }
          unawaited(switchAccountDeviceCachesIfNeeded(
            state.session?.user.id,
            clearMemory: forgetAccountMemory,
          ));
        }
      });
    }
  }

  @override
  void dispose() {
    SessionClosedGuard.instance.detach();
    _authSubscription?.cancel();
    super.dispose();
  }

  void _finishPasswordRecovery() {
    if (mounted) {
      setState(() => _passwordRecoveryMode = false);
    }
  }

  Future<void> _exitExperience() async {
    await SalesPortalIntent.clear();
    if (widget.startupError != null) return;
    final session = supabase.auth.currentSession;
    if (session != null) await _signOut();
    ExpressRuntimeChannel.resetForSignedOutUser();
  }

  Future<void> _signOut() async {
    // El menú propio nunca registra avisos: la suscripción del navegador es de
    // la web de Express y salir del menú no la borra.
    if (widget.initialStoreSlug == null) await stopPushBeforeSignOut();
    await supabase.auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      debugShowCheckedModeBanner: false,
      title: 'Express · Viajes',
      theme: ExpressTheme.light().copyWith(
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: ExpressPageTransitionsBuilder(),
            TargetPlatform.iOS: ExpressPageTransitionsBuilder(),
            TargetPlatform.macOS: ExpressPageTransitionsBuilder(),
            TargetPlatform.windows: ExpressPageTransitionsBuilder(),
            TargetPlatform.linux: ExpressPageTransitionsBuilder(),
          },
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: ExpressColors.card,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(ExpressRadii.control),
            borderSide: const BorderSide(color: ExpressColors.border),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(ExpressRadii.control),
            borderSide: const BorderSide(color: ExpressColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(ExpressRadii.control),
            borderSide: const BorderSide(color: ExpressColors.blue, width: 1.5),
          ),
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0B57D0),
          brightness: Brightness.dark,
          surface: const Color(0xFF141414),
        ),
        scaffoldBackgroundColor: const Color(0xFF101114),
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: ExpressPageTransitionsBuilder(),
            TargetPlatform.iOS: ExpressPageTransitionsBuilder(),
            TargetPlatform.macOS: ExpressPageTransitionsBuilder(),
            TargetPlatform.windows: ExpressPageTransitionsBuilder(),
            TargetPlatform.linux: ExpressPageTransitionsBuilder(),
          },
        ),
        canvasColor: const Color(0xFF141414),
        cardColor: const Color(0xFF1B1B1B),
        appBarTheme: const AppBarTheme(
          backgroundColor: Color(0xFF141414),
          foregroundColor: Colors.white,
          surfaceTintColor: Color(0xFF141414),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF1E1E1E),
          hintStyle: const TextStyle(color: Color(0xFF9CA3AF)),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFF343434)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFF343434)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(
              color: Color(0xFF0B57D0),
              width: 1.5,
            ),
          ),
        ),
      ),
      themeMode: ThemeMode.system,
      builder: (context, child) {
        return WhatsAppVerificationGate(
          onSignOut: _signOut,
          child: Stack(
          children: [
            Positioned.fill(child: child ?? const SizedBox.shrink()),
            if (!expressIsDriverRegistrationUri(Uri.base))
              const Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: AppUpdateBanner(
                  currentPackageVersion: expressPackageVersion,
                  currentDisplayVersion: expressWebVersion,
                  currentCommit: expressWebCommit,
                ),
              ),
          ],
        ),
        );
      },
      home: ExpressLaunchGate(
        child: widget.startupError != null
            ? _StartupErrorPage(error: widget.startupError!)
            : widget.initialTripShareToken != null
                ? PublicTripSharePage(token: widget.initialTripShareToken!)
                : StreamBuilder<AuthState>(
                    stream: supabase.auth.onAuthStateChange,
                    builder: (context, snapshot) {
                      if (snapshot.data?.event ==
                              AuthChangeEvent.passwordRecovery ||
                          _passwordRecoveryMode ||
                          _uriIndicatesPasswordRecovery()) {
                        return ExpressPasswordRecoveryPage(
                          onDone: _finishPasswordRecovery,
                        );
                      }
                      final authenticated =
                          supabase.auth.currentSession != null;
                      final storeSlug = widget.initialStoreSlug;
                      if (storeSlug != null) {
                        final userId = supabase.auth.currentUser?.id;
                        return LocalStorePage(
                          slug: storeSlug,
                          initialCart: widget.initialStoreCart,
                          userId: authenticated ? userId : null,
                          authPage: (_) =>
                              ExpressAuthPage(localStoreSlug: storeSlug),
                          gate: (child) => _WebRuntimeAccessGate(
                            key: ValueKey('store-$userId'),
                            onExit: _exitExperience,
                            child: child,
                          ),
                          onSignOut: _exitExperience,
                          beforeCart: (context) =>
                              ensureExpressContactPhone(context, ExpressService()),
                        );
                      }
                      if (!authenticated) {
                        if (widget.initialWhatsAppRide != null) {
                          if (whatsAppPilotReturnUri(_whatsAppPilotNumber) == null) {
                            return const Scaffold(body: Center(
                              child: Text('El piloto de WhatsApp todavía no está disponible.'),
                            ));
                          }
                          return const WhatsAppRideSignInPage();
                        }
                        return ExpressAuthPage(
                          driverRegistrationMode:
                              _driverRegistrationMode ||
                                  expressIsDriverRegistrationUri(Uri.base),
                        );
                      }
                      final whatsAppRide = widget.initialWhatsAppRide;
                      if (whatsAppRide != null) {
                        final returnUri = whatsAppPilotReturnUri(_whatsAppPilotNumber);
                        if (returnUri == null) {
                          return const Scaffold(body: Center(
                            child: Text('El piloto de WhatsApp todavía no está disponible.'),
                          ));
                        }
                        return _WebRuntimeAccessGate(
                          key: ValueKey('wa-' + (supabase.auth.currentUser?.id ?? '')),
                          onExit: _exitExperience,
                          previewOnly: true,
                          child: WhatsAppRidePreviewPage(
                            requestId: whatsAppRide,
                            returnUri: returnUri,
                            onExit: _exitExperience,
                          ),
                        );
                      }
                      if (isSalesAdvisorPortalUri(Uri.base) ||
                          widget.initialAdvisorPortal) {
                        return SalesAdvisorPortalPage(onExit: _exitExperience);
                      }
                      final driverRegistrationMode =
                          _driverRegistrationMode ||
                              expressIsDriverRegistrationUri(Uri.base);
                      if (driverRegistrationMode) {
                        // The QR registration page is intentionally isolated
                        // from the customer app shell and its runtime gate.
                        return const ExpressDriverRegistrationWebPortal();
                      }
                      return _WebRuntimeAccessGate(
                        key: ValueKey(supabase.auth.currentUser?.id ?? ''),
                        onExit: _exitExperience,
                        child: ExpressStartupPermissionGate(
                          child: SalesVerificationOverlay(
                            child: ConnectedAppShell(onExit: _exitExperience),
                          ),
                        ),
                      );
                    },
                  ),
      ),
    );
  }
}

class _StartupErrorPage extends StatelessWidget {
  final Object error;
  const _StartupErrorPage({required this.error});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            margin: const EdgeInsets.all(24),
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.cloud_off_rounded, size: 54),
                  const SizedBox(height: 14),
                  const Text(
                    'Express no pudo iniciar',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'La interfaz cargó, pero no se pudo conectar con el backend. Recarga la página. Si vuelve a ocurrir, revisaremos la conexión de Supabase.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Color(0xFF667085), height: 1.45),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    error.toString(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 9,
                      color: Color(0xFF98A2B3),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Resuelve el canal de la cuenta antes de montar la app. Al recargar la web
/// con sesión iniciada, el canal no se calculaba y quedaba en Producción.
class _WebRuntimeAccessGate extends StatefulWidget {
  final Widget child;
  final Future<void> Function() onExit;
  final bool previewOnly;

  const _WebRuntimeAccessGate({
    super.key,
    required this.child,
    required this.onExit,
    this.previewOnly = false,
  });

  @override
  State<_WebRuntimeAccessGate> createState() => _WebRuntimeAccessGateState();
}

class _WebRuntimeAccessGateState extends State<_WebRuntimeAccessGate> {
  late Future<Map<String, dynamic>> _accessFuture;

  @override
  void initState() {
    super.initState();
    _accessFuture = resolveExpressRuntimeAccess();
  }

  void _retry() {
    setState(() { _accessFuture = resolveExpressRuntimeAccess(); });
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<Map<String, dynamic>>(
      future: _accessFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const ExpressSplashPage();
        }
        if (snapshot.hasError) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'No pudimos validar tu sesión',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Revisa tu conexión e inténtalo de nuevo.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton(onPressed: _retry, child: const Text('Reintentar')),
                  ],
                ),
              ),
            ),
          );
        }
        final allowed = snapshot.data?['allowed'] == true;
        if (!allowed) {
          // Cuenta sin acceso a este entorno: cerrar sesión y volver al acceso.
          WidgetsBinding.instance.addPostFrameCallback((_) async {
            await supabase.auth.signOut();
            ExpressRuntimeChannel.resetForSignedOutUser();
          });
          return const ExpressSplashPage();
        }
        if (widget.previewOnly &&
            snapshot.data?['resolved_environment'] != 'preview') {
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Este enlace es solo para cuentas de Prueba.'),
                  TextButton(
                    onPressed: widget.onExit,
                    child: const Text('Cambiar cuenta'),
                  ),
                ],
              ),
            ),
          );
        }
        return widget.child;
      },
    );
  }
}

