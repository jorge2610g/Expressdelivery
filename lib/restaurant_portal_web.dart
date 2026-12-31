import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/runtime_channel.dart';
import 'core/session_closed_guard.dart';
import 'core/runtime_access.dart';
import 'design/express_tokens.dart';
import 'push_notifications.dart';
import 'restaurant_account_links.dart';
import 'restaurant_login_intent.dart';
import 'restaurant_portal_storage.dart';
import 'restaurant_web_tools.dart';
import 'core/supabase_client.dart';
import 'services/express_service.dart';
import 'restaurant_shell.dart';
import 'restaurant_ui.dart';
import 'restaurant_application_page.dart';
import 'restaurant_password.dart';
import 'restaurant_portal_flags.dart';
import 'restaurant_url_error.dart';

/// Independent responsive web entrypoint at /restaurantes/
/// No taxi routes, customer screens or privileged role bypass.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Se lee antes de Supabase.initialize, que limpia la dirección si el enlace es válido.
  restaurantInitialLinkNotice = restaurantLinkErrorNotice(Uri.base);
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
    httpClient: SessionClosedHttpClient(http.Client()),
    // Sesión y code verifier PKCE propios: la web principal (mismo origen) no los comparte.
    authOptions: FlutterAuthClientOptions(
      // Implícito: el enlace de «¿Olvidaste tu contraseña?» funciona aunque el correo se abra
      // en otro navegador o dispositivo (PKCE exige el code verifier del navegador que lo pidió).
      authFlowType: AuthFlowType.implicit,
      localStorage: SharedPreferencesLocalStorage(
        persistSessionKey: restaurantPortalSessionKey,
      ),
      pkceAsyncStorage: const RestaurantPortalPkceStorage(),
    ),
  );
  // Si el enlace volvió con error, supabase_flutter no limpia la dirección y el fragmento
  // (estrategia de URL por hash de Flutter) se tomaría como ruta inicial: se limpia aquí.
  if (restaurantInitialLinkNotice != null) restaurantCleanUrl();
  // Ya estamos en el portal: la marca de acceso de restaurante ya cumplió su función.
  consumeRestaurantLoginIntent();
  await _enterWithAdminAccess();
  runApp(const ExpressRestaurantPortal());
}

/// El panel de administración abre `/restaurantes/?admin_access=<código>`: el código inicia
/// sesión con la cuenta temporal del entorno elegido por 30 minutos y se quita de la dirección.
Future<void> _enterWithAdminAccess() async {
  final code = Uri.base.queryParameters['admin_access'];
  if (code == null || code.isEmpty) return;
  restaurantCleanUrl();
  try {
    // Si el código falla se ve la pantalla de entrada, nunca el local que estaba abierto antes.
    await supabase.auth.signOut(scope: SignOutScope.local);
  } catch (_) {}
  try {
    await supabase.auth.verifyOTP(tokenHash: code, type: OtpType.magiclink);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(
      restaurantAdminAccessPrefsKey,
      DateTime.now().add(const Duration(minutes: 30)).millisecondsSinceEpoch,
    );
  } catch (_) {
    // Código vencido o ya usado: se muestra el acceso normal.
  }
}

class ExpressRestaurantPortal extends StatefulWidget {
  const ExpressRestaurantPortal({super.key});
  @override
  State<ExpressRestaurantPortal> createState() => _RestaurantPortalState();
}

class _RestaurantPortalState extends State<ExpressRestaurantPortal> {
  StreamSubscription<AuthState>? _sub;
  final _navKey = GlobalKey<NavigatorState>();
  final _messengerKey = GlobalKey<ScaffoldMessengerState>();
  bool _loggedIn = supabase.auth.currentSession != null;
  @override
  void initState() {
    super.initState();
    SessionClosedGuard.instance.attach(
      navigatorKey: _navKey,
      messengerKey: _messengerKey,
      // Lo mismo que el cierre del panel del comercio.
      beforeSignOut: const [stopPushBeforeSignOut],
      afterSignOut: [
        () async => ExpressRuntimeChannel.resetForSignedOutUser(),
      ],
    );
    _sub = supabase.auth.onAuthStateChange.listen((event) {
      if (mounted)
        setState(() => _loggedIn = supabase.auth.currentSession != null);
      // Enlace de «¿Olvidaste tu contraseña?»: pide fijar la nueva contraseña.
      if (event.event == AuthChangeEvent.passwordRecovery) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final ctx = _navKey.currentContext;
          if (ctx != null && ctx.mounted) {
            showMerchantPasswordDialog(ctx, recovery: true);
          }
        });
      }
    });
  }

  @override
  void dispose() {
    SessionClosedGuard.instance.detach();
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    navigatorKey: _navKey,
    scaffoldMessengerKey: _messengerKey,
    debugShowCheckedModeBanner: false,
    title: 'Express Aliados',
    // Misma paleta que la app (azul de marca sobre blanco); sin modo oscuro.
    theme: RUi.theme(),
    themeMode: ThemeMode.light,
    home: _loggedIn
        ? const _RestaurantDashboardGate()
        : const RestaurantPortalLogin(),
  );
}

/// Aviso para la pantalla de acceso (enlace vencido o cuenta rechazada). Se muestra una vez.
String? _takeLoginNotice() {
  final notice = restaurantInitialLinkNotice;
  restaurantInitialLinkNotice = null;
  return notice;
}

/// Pantalla de acceso. Antes de entrar no se sabe el tipo de comercio: textos neutros.
class RestaurantPortalLogin extends StatefulWidget {
  const RestaurantPortalLogin({super.key});
  @override
  State<RestaurantPortalLogin> createState() => _RestaurantLoginState();
}

class _RestaurantLoginState extends State<RestaurantPortalLogin> {
  final email = TextEditingController(), password = TextEditingController();
  bool register = false, busy = false, hidePassword = true;
  String? feedback = _takeLoginNotice();
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (busy) return;
    if (!email.text.contains('@') || password.text.length < 8) {
      setState(
        () => feedback =
            'Ingresa un correo válido y una contraseña de al menos 8 caracteres.',
      );
      return;
    }
    setState(() {
      busy = true;
      feedback = null;
    });
    try {
      if (register && kMerchantSelfSignupEnabled) {
        // El enlace de confirmación del correo abre /restaurantes/, no la app de pasajeros.
        await supabase.auth.signUp(
          email: email.text.trim(),
          password: password.text,
          emailRedirectTo: 'https://expressviajes.online/restaurantes/',
        );
        if (mounted)
          setState(
            () =>
                feedback = 'Cuenta creada. Verifica tu correo para continuar.',
          );
      } else {
        await supabase.auth.signInWithPassword(
          email: email.text.trim(),
          password: password.text,
        );
      }
    } catch (_) {
      if (mounted)
        setState(
          () => feedback =
              'No se pudo iniciar sesión. Revisa tus datos y el estado de tu cuenta.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _forgotPassword() async {
    if (busy) return;
    final mail = email.text.trim();
    if (!mail.contains('@')) {
      setState(() => feedback = 'Escribe tu correo para enviarte el enlace.');
      return;
    }
    setState(() {
      busy = true;
      feedback = null;
    });
    try {
      await supabase.auth.resetPasswordForEmail(
        mail,
        redirectTo: 'https://expressviajes.online/restaurantes/',
      );
      if (mounted) {
        setState(
          () => feedback =
              'Si el correo está registrado, te enviamos un enlace para cambiar la contraseña.',
        );
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => feedback = 'No se pudo enviar el enlace. Inténtalo otra vez.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _googleLogin() async {
    if (busy) return;
    setState(() {
      busy = true;
      feedback = null;
    });
    try {
      // This is a separate web origin from Admin Express. Google OAuth
      // must create its own browser session, never copy admin credentials.
      // Si Google regresa a la página principal, esta marca la devuelve a /restaurantes/.
      rememberRestaurantLoginIntent();
      final started = await supabase.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: 'https://expressviajes.online/restaurantes/',
        // Siempre deja elegir la cuenta: si una fue rechazada, se puede entrar con otra.
        queryParams: const {'prompt': 'select_account'},
      );
      if (!started && mounted) {
        setState(
          () => feedback = 'No se pudo abrir Google. Intenta nuevamente.',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(
          () => feedback =
              'No se pudo conectar con Google. Verifica la conexión e inténtalo otra vez.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(26),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.storefront_rounded,
                    size: 54,
                    color: ExpressColors.blue,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Express Aliados',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontSize: 23,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Pedidos, transferencias, productos y liquidaciones',
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: email,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const [AutofillHints.email],
                    decoration: const InputDecoration(
                      labelText: 'Correo electrónico',
                      prefixIcon: Icon(Icons.mail_outline, size: 20),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: password,
                    obscureText: hidePassword,
                    onSubmitted: (_) => _submit(),
                    decoration: InputDecoration(
                      labelText: 'Contraseña',
                      prefixIcon: const Icon(Icons.lock_outline, size: 20),
                      suffixIcon: IconButton(
                        onPressed: () =>
                            setState(() => hidePassword = !hidePassword),
                        icon: Icon(
                          hidePassword
                              ? Icons.visibility
                              : Icons.visibility_off,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      textStyle: TextStyle(
                          fontFamily: ExpressType.family, fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    onPressed: busy ? null : _submit,
                    icon: Icon(register ? Icons.person_add_alt : Icons.login),
                    label: Text(
                      busy
                          ? 'Procesando…'
                          : register
                          ? 'Crear cuenta'
                          : 'Ingresar',
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextButton(
                    onPressed: busy ? null : _forgotPassword,
                    child: const Text('¿Olvidaste tu contraseña?'),
                  ),
                  if (kMerchantGoogleLoginEnabled) ...[
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: busy ? null : _googleLogin,
                      icon: const Icon(Icons.account_circle_outlined),
                      label: const Text('Ingresar con Google'),
                    ),
                  ],
                  if (kMerchantSelfSignupEnabled) ...[
                    const SizedBox(height: 8),
                    const Text(
                      'Crea una cuenta y envía los datos de tu restaurante. '
                      'Express revisará la solicitud antes de activar el panel.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12),
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => setState(() {
                              register = !register;
                              feedback = null;
                            }),
                      child: Text(
                        register
                            ? 'Ya tengo una cuenta'
                            : 'Crear cuenta para mi restaurante',
                      ),
                    ),
                  ],
                  if (feedback != null)
                    Padding(
                      padding: const EdgeInsets.all(7),
                      child: Text(feedback!, textAlign: TextAlign.center),
                    ),
                  const SizedBox(height: 10),
                  const MerchantAccountLinks(),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _RestaurantDashboardGate extends StatefulWidget {
  const _RestaurantDashboardGate();
  @override
  State<_RestaurantDashboardGate> createState() =>
      _RestaurantDashboardGateState();
}

class _RestaurantDashboardGateState extends State<_RestaurantDashboardGate> {
  final service = ExpressService();
  late Future<Map<String, dynamic>> accessFuture;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    accessFuture = () async {
      // Primero el acceso: una cuenta sin comercio no llega a tocar nada más.
      final access = await merchantAccessOrReject(
        load: service.marketplaceMyMerchantAccess,
        reject: () {
          restaurantInitialLinkNotice = kMerchantNoAccessText;
          return _logout();
        },
      );
      if (access.isEmpty && !kMerchantSelfSignupEnabled) {
        return {'access': access, 'application': null};
      }
      // El entorno lo decide la cuenta (no la URL): primero se resuelve el de
      // la cuenta que entró y luego se valida el acceso con ese mismo entorno.
      final result = await resolveExpressRuntimeAccess();
      final environment =
          result['bound_environment']?.toString() ??
          result['resolved_environment']?.toString() ??
          '';
      if (result['allowed'] != true ||
          (environment != 'preview' && environment != 'production')) {
        throw StateError('Esta cuenta pertenece a otro entorno de Express.');
      }
      ExpressRuntimeChannel.applyResolvedEnvironment(environment);
      if (access.isNotEmpty) {
        return {'access': access, 'application': null};
      }
      final raw = await supabase.rpc(
        'marketplace_merchant_application_state',
        params: {'p_channel': environment},
      );
      final application = raw is Map
          ? Map<String, dynamic>.from(raw)
          : <String, dynamic>{};
      return {'access': access, 'application': application};
    }();
  }

  Future<void> _logout() async {
    await stopPushBeforeSignOut();
    await supabase.auth.signOut(scope: SignOutScope.local);
    ExpressRuntimeChannel.resetForSignedOutUser();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
    future: accessFuture,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const RestaurantPanelSkeleton();
      }
      if (snapshot.hasError || snapshot.data == null) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Express Aliados'),
            actions: [
              IconButton(onPressed: _logout, icon: const Icon(Icons.logout)),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.store_outlined, size: 48),
                    const SizedBox(height: 12),
                    const Text(
                      'No se pudo validar el acceso',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      snapshot.hasError
                          ? snapshot.error.toString()
                          : 'Intenta actualizar el acceso o salir e ingresar nuevamente.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      onPressed: () => setState(_load),
                      icon: const Icon(Icons.refresh),
                      label: const Text('Actualizar acceso'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      }
      final data = snapshot.data!;
      final access =
          (data['access'] as List<Map<String, dynamic>>?) ?? const [];
      if (access.isNotEmpty) {
        return RestaurantPortalShell(
          service: service,
          access: access,
          onLogout: _logout,
        );
      }
      // Rechazada: la sesión ya se cerró y la pantalla de acceso muestra el motivo.
      if (!kMerchantSelfSignupEnabled) {
        return const RestaurantPanelSkeleton();
      }
      final application =
          (data['application'] as Map<String, dynamic>?) ?? const {};
      if (application['status'] == 'pending') {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Express Aliados'),
            actions: [
              IconButton(
                onPressed: () => setState(_load),
                icon: const Icon(Icons.refresh),
              ),
              IconButton(onPressed: _logout, icon: const Icon(Icons.logout)),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Card(
                margin: const EdgeInsets.all(24),
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.hourglass_top_rounded,
                        size: 46,
                        color: Color(0xFF2563EB),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Solicitud pendiente',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '“${application['restaurant_name'] ?? 'Restaurante'}” está en revisión. '
                        'El panel se habilitará cuando Admin lo apruebe.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      MerchantDeleteAccountButton(onDeleted: _logout),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      }
      return Scaffold(
        appBar: AppBar(
          title: const Text('Express Aliados'),
          actions: [
            IconButton(onPressed: _logout, icon: const Icon(Icons.logout)),
          ],
        ),
        body: RestaurantApplicationPage(
          previous: application.isEmpty ? null : application,
          footer: MerchantDeleteAccountButton(onDeleted: _logout),
        ),
      );
    },
  );
}
