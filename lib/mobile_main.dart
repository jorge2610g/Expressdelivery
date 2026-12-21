import 'sales_code_intake.dart';
import 'sales_advisor.dart';
import 'dart:async';

import 'package:flutter/material.dart';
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
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ExpressPrivateVoiceCall.instance.attachNavigator(_navigatorKey);
    if (widget.startupError == null) {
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
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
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
      await supabase.auth.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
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
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        fontFamily: 'Inter',
        colorScheme: const ColorScheme(
          brightness: Brightness.dark,
          primary: ExpressColors.blue,
          onPrimary: Colors.white,
          secondary: ExpressDarkColors.control,
          onSecondary: ExpressColors.tile,
          surface: ExpressDarkColors.bg,
          onSurface: ExpressColors.tile,
          surfaceContainerHighest: ExpressDarkColors.card,
          outline: ExpressDarkColors.control,
          error: ExpressColors.danger,
          onError: Colors.white,
        ),
        scaffoldBackgroundColor: ExpressDarkColors.bg,
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: ExpressPageTransitionsBuilder(),
            TargetPlatform.iOS: ExpressPageTransitionsBuilder(),
            TargetPlatform.macOS: ExpressPageTransitionsBuilder(),
            TargetPlatform.windows: ExpressPageTransitionsBuilder(),
            TargetPlatform.linux: ExpressPageTransitionsBuilder(),
          },
        ),
        canvasColor: ExpressDarkColors.card,
        cardColor: ExpressDarkColors.card,
        dividerColor: ExpressDarkColors.control,
        iconTheme: const IconThemeData(size: 24, color: ExpressDarkColors.blue),
        textTheme: const TextTheme(
          headlineSmall: TextStyle(fontSize: 28, fontWeight: FontWeight.w700, color: ExpressColors.tile),
          titleLarge: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: ExpressColors.tile),
          bodyLarge: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: ExpressColors.tile),
          bodyMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: ExpressColors.tile),
          bodySmall: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: ExpressColors.textFaint),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: ExpressDarkColors.bg,
          foregroundColor: ExpressColors.tile,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            minimumSize: const Size(64, 52),
            backgroundColor: ExpressColors.blue,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ExpressRadii.button),
            ),
            textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            minimumSize: const Size(64, 52),
            backgroundColor: ExpressColors.blue,
            foregroundColor: Colors.white,
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(ExpressRadii.button),
            ),
            textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: ExpressDarkColors.blue,
            textStyle: const TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w700),
          ),
        ),
        cardTheme: CardThemeData(
          color: ExpressDarkColors.card,
          surfaceTintColor: Colors.transparent,
          shadowColor: Colors.transparent,
          elevation: 0,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ExpressRadii.tile),
          ),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: ExpressDarkColors.card,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(ExpressRadii.sheet),
          ),
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: ExpressDarkColors.card,
          surfaceTintColor: Colors.transparent,
          showDragHandle: true,
          shape: RoundedRectangleBorder(
            borderRadius:
                BorderRadius.vertical(top: Radius.circular(ExpressRadii.sheet)),
          ),
        ),
        chipTheme: ChipThemeData(
          backgroundColor: ExpressDarkColors.control,
          selectedColor: ExpressColors.blue,
          side: BorderSide.none,
          labelStyle: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w500, color: ExpressColors.tile),
          secondaryLabelStyle: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w500, color: Colors.white),
          shape: const StadiumBorder(),
        ),
        navigationBarTheme: NavigationBarThemeData(
          backgroundColor: ExpressDarkColors.bg,
          surfaceTintColor: Colors.transparent,
          indicatorColor: Colors.transparent,
          iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
                size: 24,
                color: states.contains(WidgetState.selected)
                    ? ExpressDarkColors.blue
                    : ExpressColors.textFaint,
              )),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: ExpressDarkColors.control,
          hintStyle: const TextStyle(color: ExpressColors.textFaint),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(ExpressRadii.button),
            borderSide: BorderSide.none,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(ExpressRadii.button),
            borderSide: BorderSide.none,
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(ExpressRadii.button),
            borderSide: BorderSide.none,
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
                              fontWeight: FontWeight.w700,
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
                                color: ExpressColors.textFaint,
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
                            fontWeight: FontWeight.w700,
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
                      fontWeight: FontWeight.w700,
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
                        color: ExpressColors.textFaint,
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
