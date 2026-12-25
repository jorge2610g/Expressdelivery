import 'sales_code_intake.dart';
import 'sales_advisor.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'design/express_tokens.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_error_reporter.dart';
import 'auth_entry.dart';
import 'connected_shell.dart';
import 'account_memory_reset.dart';
import 'core/account_device_cache.dart';
import 'core/express_supabase_bootstrap.dart';
import 'core/runtime_access.dart';
import 'core/runtime_channel.dart';
import 'core/session_closed_guard.dart';
import 'core/supabase_client.dart';
import 'express_motion.dart';
import 'express_splash.dart';
import 'maintenance_gate.dart';
import 'whatsapp_verification_gate.dart';
import 'mobile_update_gate.dart';
import 'map_provider.dart';
import 'push_notifications.dart';
import 'private_voice_call.dart';
import 'call_overlay_sync.dart';
import 'startup_permission_gate.dart';

// Signed Android entry point for Express. Administrative UI lives only in Adminexpress.

final GlobalKey<NavigatorState> expressNavigatorKey =
    GlobalKey<NavigatorState>();
const _officialAndroidPackage = 'com.express.usuario1';

Future<void> initializeExpressOptionalMobileServices({
  required String packageName,
}) async {
  // Voice calling is session-scoped and initializes through syncForSession()
  // only after auth exists. Keep startup free of parallel ZEGOCLOUD setup.
  try {
    await initializePushPlatform(packageName: packageName);
  } catch (error, stack) {
    debugPrint('Express optional push bootstrap failed: $error');
    unawaited(
      AppErrorReporter.capture(
        error,
        stack,
        source: 'push_platform_startup',
        screen: 'startup',
        fatal: false,
      ),
    );
  }

}

Future<void> _syncPrivateVoiceCallSafely() async {
  try {
    await ExpressPrivateVoiceCall.instance.syncForSession();
  } catch (error, stack) {
    debugPrint('Express private voice session sync failed: $error');
    unawaited(
      AppErrorReporter.capture(
        error,
        stack,
        source: 'private_voice_session_sync',
        screen: 'global',
        fatal: false,
      ),
    );
  }
}

// Only the official signed Android package is permitted.
void main() => runExpressMobile();

/// Single official Android entrypoint.
/// Runtime data permissions are resolved by the authenticated account.
void runExpressMobile() {
  runZonedGuarded(() async {
    WidgetsFlutterBinding.ensureInitialized();
    // Solo vertical. El único que gira es el video de tutoriales a pantalla
    // completa, y al cerrarlo vuelve a vertical.
    unawaited(SystemChrome.setPreferredOrientations(
      const <DeviceOrientation>[DeviceOrientation.portraitUp],
    ));
    await AppErrorReporter.configure(previewMode: false);


    Object? startupError;
    try {
      await initializeExpressSupabase();
    } catch (error, stack) {
      startupError = error;
      debugPrint('Express Supabase bootstrap failed: $error');
      unawaited(
        AppErrorReporter.capture(
          error,
          stack,
          source: 'mobile_startup',
          screen: 'startup',
          eventName: 'SUPABASE_BOOTSTRAP_FAILED',
          fatal: false,
        ),
      );
    }

    if (startupError == null) {
      // Antes de leer ninguna caché: si el teléfono guardó datos de otra
      // cuenta, se borran aquí y no llegan a pintarse.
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
    if (startupError == null) {
      unawaited(SalesCodeIntake.start());
    }

    runApp(
      ExpressMobileApp(startupError: startupError),
    );

  }, (error, stack) {
    debugPrint('Express uncaught startup/runtime error: $error');
    unawaited(
      AppErrorReporter.capture(
        error,
        stack,
        source: 'mobile_zone',
        screen: 'global',
        fatal: true,
      ),
    );
  });
}

class ExpressMobileApp extends StatefulWidget {
  final Object? startupError;
  const ExpressMobileApp({super.key, this.startupError});

  @override
  State<ExpressMobileApp> createState() => _ExpressMobileAppState();
}

class _ExpressMobileAppState extends State<ExpressMobileApp> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = expressNavigatorKey;
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  StreamSubscription<AuthState>? _authSubscription;
  bool _passwordRecoveryMode = false;
  bool _startupServicesReady = false;

  void _onStartupPermissionsReady() {
    if (!mounted || widget.startupError != null || _startupServicesReady) {
      return;
    }
    _startupServicesReady = true;
    unawaited(
      initializeExpressOptionalMobileServices(
        packageName: _officialAndroidPackage,
      ),
    );
    unawaited(_syncPrivateVoiceCallSafely());
    unawaited(ExpressPrivateVoiceCall.instance.consumeCallAction());
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ExpressPrivateVoiceCall.instance.attachNavigator(_navigatorKey);
    if (widget.startupError == null) {
      SessionClosedGuard.instance.attach(
        navigatorKey: _navigatorKey,
        messengerKey: _messengerKey,
        // Lo mismo que [_logout].
        beforeSignOut: const [
          clearDriverPushOverlayStateWith,
          stopPushBeforeSignOut,
        ],
      );
      _authSubscription = supabase.auth.onAuthStateChange.listen((state) {
        if (!mounted) return;
        if (state.event == AuthChangeEvent.passwordRecovery) {
          setState(() => _passwordRecoveryMode = true);
        } else if (state.event == AuthChangeEvent.signedOut) {
          _startupServicesReady = false;
          unawaited(_syncPrivateVoiceCallSafely());
          ExpressRuntimeChannel.resetForSignedOutUser();
          unawaited(clearAccountDeviceCaches(clearMemory: forgetAccountMemory));
          setState(() => _passwordRecoveryMode = false);
        } else if (state.event == AuthChangeEvent.signedIn) {
          unawaited(switchAccountDeviceCachesIfNeeded(
            state.session?.user.id,
            clearMemory: forgetAccountMemory,
          ));
        }
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        widget.startupError == null &&
        _startupServicesReady &&
        supabase.auth.currentSession != null) {
      // Android can leave ZIM disconnected after a background/foreground cycle.
      // The sync operation is serialized; it never blocks normal Taxi UI.
      unawaited(_syncPrivateVoiceCallSafely());
      unawaited(ExpressPrivateVoiceCall.instance.consumeCallAction());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SessionClosedGuard.instance.detach();
    _authSubscription?.cancel();
    unawaited(ExpressPrivateVoiceCall.instance.uninitialize());
    super.dispose();
  }

  void _finishPasswordRecovery() {
    if (mounted) {
      setState(() => _passwordRecoveryMode = false);
    }
  }

  Future<void> _logout() async {
    if (supabase.auth.currentSession != null) {
      // El token de este dispositivo deja de tener barra antes de cerrar la sesión.
      await clearDriverPushOverlayStateWith();
      // Y deja de recibir avisos hasta que se entre con una cuenta.
      await stopPushBeforeSignOut();
      await supabase.auth.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _messengerKey,
      title: 'Express',
      debugShowCheckedModeBanner: false,
      builder: (context, child) {
        return MaintenanceGate(
          onSignOut: _logout,
          child: WhatsAppVerificationGate(
            onSignOut: _logout,
            child: AndroidReleaseUpdateGate(child: child ?? const SizedBox.shrink()),
          ),
        );
      },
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
      home: ExpressLaunchGate(
        child: widget.startupError != null
            ? _MobileStartupError(
                error: widget.startupError!,
                showTechnicalDetails: ExpressRuntimeChannel.previewMode,
              )
            : StreamBuilder<AuthState>(
                stream: supabase.auth.onAuthStateChange,
                builder: (context, snapshot) {
                  if (snapshot.data?.event == AuthChangeEvent.passwordRecovery ||
                      _passwordRecoveryMode) {
                    return ExpressPasswordRecoveryPage(
                      onDone: _finishPasswordRecovery,
                    );
                  }
                  final session = supabase.auth.currentSession;
                  if (session == null) {
                    return const ExpressAuthPage();
                  }
                  return ExpressStartupPermissionGate(
                    onReady: _onStartupPermissionsReady,
                    child: _RuntimeAccessGate(
                      key: ValueKey(
                        'runtime-${session.user.id}-${ExpressRuntimeChannel.name}',
                      ),
                      onExit: _logout,
                      child: SalesVerificationOverlay(
                        child: ConnectedAppShell(onExit: _logout),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

class _RuntimeAccessGate extends StatefulWidget {
  final Widget child;
  final VoidCallback onExit;

  const _RuntimeAccessGate({
    super.key,
    required this.child,
    required this.onExit,
  });

  @override
  State<_RuntimeAccessGate> createState() => _RuntimeAccessGateState();
}

class _RuntimeAccessGateState extends State<_RuntimeAccessGate> {
  late Future<Map<String, dynamic>> _accessFuture;

  @override
  void initState() {
    super.initState();
    _accessFuture = _loadAccess();
  }

  Future<Map<String, dynamic>> _loadAccess() async {
    // Keep the server-authoritative account/environment check before the
    // operational shell, but never make the first GPS permission wait behind
    // network calls. A timeout exposes a retry state instead of an endless
    // splash; it never grants access on failure.
    final access = await resolveExpressRuntimeAccess().timeout(
      const Duration(seconds: 15),
      onTimeout: () => throw TimeoutException(
        'La validación de la cuenta tardó demasiado. Revisa tu conexión y reintenta.',
        const Duration(seconds: 15),
      ),
    );
    if (access['allowed'] == true) {
      // Quota state has a safe cached/provider fallback and is not an access
      // control. Refresh it after the authenticated shell can start.
      unawaited(
        ExpressMapProvider.initializeQuotaGuard().catchError(
          (Object error, StackTrace stack) {
            debugPrint('Express map quota bootstrap failed: $error');
          },
        ),
      );
    }
    return access;
  }

  void _retry() {
    setState(() { _accessFuture = _loadAccess(); });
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
            body: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Card(
                    margin: const EdgeInsets.all(24),
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.sync_problem_rounded, size: 54),
                          const SizedBox(height: 14),
                          const Text(
                            'No pudimos validar tu sesión',
                            style: TextStyle(
                              fontSize: 23,
                              fontWeight: FontWeight.w900,
                            ),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 10),
                          const Text(
                            'Estamos verificando tu cuenta. Inténtalo nuevamente en unos segundos.',
                            textAlign: TextAlign.center,
                          ),
                          if (ExpressRuntimeChannel.previewMode) ...[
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
                              onPressed: _retry,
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
            ),
          );
        }

        final access = snapshot.data ?? const <String, dynamic>{};
        if (access['allowed'] == true) {
          return widget.child;
        }

        final boundEnvironment = access['bound_environment']?.toString();
        final preview = ExpressRuntimeChannel.previewMode;
        final title = 'Cuenta no disponible';
        final message = boundEnvironment == null
            ? 'No pudimos verificar tu cuenta. Inténtalo nuevamente.'
            : 'Esta cuenta no está habilitada para esta aplicación. Usa otra cuenta.';

        return Scaffold(
          body: SafeArea(
            child: Center(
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
                          preview
                              ? Icons.science_outlined
                              : Icons.verified_user_outlined,
                          size: 58,
                        ),
                        const SizedBox(height: 14),
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          message,
                          textAlign: TextAlign.center,
                          style: const TextStyle(height: 1.45),
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: widget.onExit,
                            icon: const Icon(Icons.logout_rounded),
                            label: const Text('Cerrar sesión'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MobileStartupError extends StatelessWidget {
  final Object error;
  final bool showTechnicalDetails;

  const _MobileStartupError({
    required this.error,
    required this.showTechnicalDetails,
  });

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
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    showTechnicalDetails
                        ? 'No se pudo completar el inicio de Express. Código: E-START-AUTH. Revisa los detalles de QA.'
                        : 'No se pudo completar el inicio de Express. Cierra y abre la aplicación nuevamente. Código: E-START-AUTH.',
                    textAlign: TextAlign.center,
                  ),
                  if (showTechnicalDetails) ...[
                    const SizedBox(height: 10),
                    Text(
                      error.toString(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 10,
                        color: Color(0xFF98A2B3),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
