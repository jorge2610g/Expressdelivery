import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import 'auth_apple_nonce.dart';
import 'core/auth_redirect.dart';
import 'design/passenger_palette.dart';
import 'phone_country_location.dart';
import 'core/runtime_access.dart';
import 'core/runtime_channel.dart';
import 'express_branding.dart';
import 'express_motion.dart';
import 'email_typo_guard.dart';
import 'phone_utils.dart';
import 'sales_advisor.dart';
import 'platform_support.dart';

const _googleAuthEnabled = bool.fromEnvironment(
  'EXPRESS_GOOGLE_AUTH_ENABLED',
  defaultValue: true,
);

class ExpressAuthPage extends StatefulWidget {
  final bool driverRegistrationMode;

  /// Web propia de un local: los enlaces del correo vuelven a ese local.
  final String? localStoreSlug;

  const ExpressAuthPage({
    super.key,
    this.localStoreSlug,
    this.driverRegistrationMode = false,
  });

  @override
  State<ExpressAuthPage> createState() => _ExpressAuthPageState();
}

class _ExpressAuthPageState extends State<ExpressAuthPage> {
  final email = TextEditingController();
  final password = TextEditingController();
  final name = TextEditingController();
  final phone = TextEditingController();
  final salesCode = TextEditingController();

  bool register = false;
  // Llegó por el QR de un asesor: se ofrece registrarse con Google además del correo.
  bool _cameFromSalesQr = false;
  bool busy = false;
  bool obscurePassword = true;
  String phoneCountryCode = 'CL';
  // Si la ubicación ya dio el país, no se muestra la lista de países.
  bool _phoneCountryFromLocation = false;
  bool _phoneCountryTouched = false;
  List<Map<String, dynamic>> phoneCountries = const [
    {'country_code': 'CL', 'name': 'Chile', 'calling_code': '+56'},
    {'country_code': 'BO', 'name': 'Bolivia', 'calling_code': '+591'},
    {'country_code': 'PA', 'name': 'Panamá', 'calling_code': '+507'},
  ];

  SupabaseClient get supabase => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    register = widget.driverRegistrationMode;
    _loadPhoneCountries();
    _loadSalesCode();
  }

  // Si la persona llegó por el QR de un asesor, se abre el registro con su código.
  Future<void> _loadSalesCode() async {
    final code = await SalesCodeStore.read();
    if (code == null || !mounted) return;
    setState(() {
      salesCode.text = code;
      register = true;
      _cameFromSalesQr = true;
    });
  }

  Future<void> _loadPhoneCountries() async {
    // El país de la ubicación se consulta en paralelo con el catálogo.
    final located = expressLocatedPhoneCountry(supabase);
    List<Map<String, dynamic>>? rows;
    try {
      final value = await supabase.rpc('phone_country_catalog');
      if (value is List) {
        rows = value
            .whereType<Map>()
            .map((row) => Map<String, dynamic>.from(row))
            .where(
              (row) =>
                  row['country_code']?.toString().isNotEmpty == true &&
                  row['calling_code']?.toString().isNotEmpty == true,
            )
            .toList();
      }
    } catch (_) {
      // Keep the safe CL/BO/PA fallback already rendered.
    }
    final code = await located;
    if (!mounted) return;
    setState(() {
      if (rows != null && rows.isNotEmpty) phoneCountries = rows;
      final codes = phoneCountries
          .map((row) => row['country_code']?.toString().toUpperCase())
          .toSet();
      if (code != null && codes.contains(code) && !_phoneCountryTouched) {
        phoneCountryCode = code;
        _phoneCountryFromLocation = true;
      } else if (!codes.contains(phoneCountryCode)) {
        phoneCountryCode =
            phoneCountries.first['country_code']?.toString().toUpperCase() ??
                'CL';
      }
    });
  }

  String _phoneDialCode(String code) {
    for (final row in phoneCountries) {
      if (row['country_code']?.toString().toUpperCase() ==
          code.toUpperCase()) {
        return row['calling_code']?.toString() ?? '+56';
      }
    }
    return expressPhoneDialCode(code);
  }

  String _normalizeRegistrationPhone() {
    var digits = phone.text.replaceAll(RegExp(r'\D'), '');
    final dial = _phoneDialCode(phoneCountryCode);
    final dialDigits = dial.replaceAll(RegExp(r'\D'), '');
    digits = expressStripDialDigits(dialDigits, digits);
    while (digits.startsWith('0')) {
      digits = digits.substring(1);
    }
    return dial + digits;
  }

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    name.dispose();
    phone.dispose();
    salesCode.dispose();
    super.dispose();
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String _authRedirectUrl() {
    if (kIsWeb && isSalesAdvisorPortalUri(Uri.base)) {
      // Vuelve a la raíz (dirección ya usada por el registro de conductor).
      // El portal se muestra porque SalesPortalIntent quedó guardado antes del inicio de sesión.
      return '${Uri.base.origin}/';
    }
    if (kIsWeb && widget.driverRegistrationMode) {
      return 'https://expressviajes.online/?registro=conductor';
    }
    // Con código de asesor, la vuelta queda en el mismo sitio: el código está guardado allí.
    if (kIsWeb &&
        normalizeSalesCode(salesCode.text) != null &&
        Uri.base.host == 'expressviajes.online') {
      return '${Uri.base.origin}/';
    }
    return expressAuthRedirectUrl(isWeb: kIsWeb);
  }

  /// Vuelta de Google y de los correos: desde un menú propio, a ese menú.
  String _emailRedirectUrl() {
    final slug = widget.localStoreSlug;
    return kIsWeb && slug != null
        ? 'https://expressviajes.online/?local=$slug'
        : _authRedirectUrl();
  }

  Future<void> _openPolicy(String url) async {
    final ok = await launchUrl(
      Uri.parse(url),
      mode: kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
    );
    if (!ok) {
      _message('No se pudo abrir el enlace.');
    }
  }

  // No depende de la pantalla: al iniciar sesión esta ya puede haberse cerrado.
  static StreamSubscription<AuthState>? _oauthSheet;

  static void _closeSheetOnSignIn() {
    unawaited(_oauthSheet?.cancel());
    final auth = Supabase.instance.client.auth;
    _oauthSheet = auth.onAuthStateChange.listen((state) {
      if (state.event != AuthChangeEvent.signedIn) return;
      unawaited(_oauthSheet?.cancel());
      _oauthSheet = null;
      unawaited(closeInAppWebView().catchError((_) {}));
    }, onError: (_) {});
  }

  Future<void> _signInWithGoogle() async {
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      final redirectTo = _emailRedirectUrl();
      if (kIsWeb && isSalesAdvisorPortalUri(Uri.base)) {
        await SalesPortalIntent.mark();
      }
      // iPhone: la ventana de Safari va dentro de la app (Apple rechaza mandar
      // al navegador para iniciar sesión) y se cierra al volver con la sesión.
      if (expressIsIOS) _closeSheetOnSignIn();
      final started = await supabase.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: redirectTo,
        authScreenLaunchMode: kIsWeb
            ? LaunchMode.platformDefault
            : expressIsIOS
                ? LaunchMode.inAppBrowserView
                : LaunchMode.externalApplication,
      );
      if (!started) {
        _message('No se pudo abrir el inicio de sesión con Google.');
      }
    } on AuthException catch (e) {
      _message(e.message);
    } catch (error, stack) {
      debugPrint('Express Google OAuth start failed: $error\n$stack');
      _message('No se pudo iniciar sesión con Google. Intenta nuevamente.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<T> _retryTransientBackend<T>(
    String label,
    Future<T> Function() operation,
  ) async {
    Object? lastError;
    StackTrace? lastStack;

    for (var attempt = 1; attempt <= 2; attempt++) {
      try {
        return await operation().timeout(const Duration(seconds: 8));
      } catch (error, stack) {
        lastError = error;
        lastStack = stack;
        if (attempt == 2) rethrow;
        debugPrint(
          'Express auth backend retry: $label attempt $attempt failed: $error',
        );
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      }
    }

    Error.throwWithStackTrace(lastError!, lastStack!);
  }

  /// Inicio con Apple (solo iOS). Requisito de App Store cuando la app ofrece
  /// otro inicio social (Google). Sigue el mismo orden que el correo: sesión,
  /// validación de acceso y limpieza de la guardia de intentos.
  Future<void> _signInWithApple() async {
    FocusScope.of(context).unfocus();
    setState(() => busy = true);
    try {
      final rawNonce = expressAppleRawNonce();
      final credential = await SignInWithApple.getAppleIDCredential(
        scopes: const [
          AppleIDAuthorizationScopes.email,
          AppleIDAuthorizationScopes.fullName,
        ],
        nonce: expressAppleNonceHash(rawNonce),
      );
      final idToken = credential.identityToken;
      if (idToken == null || idToken.isEmpty) {
        _message('Apple no devolvió una credencial. Intenta nuevamente.');
        return;
      }
      await supabase.auth.signInWithIdToken(
        provider: OAuthProvider.apple,
        idToken: idToken,
        nonce: rawNonce,
      );
      final runtimeAllowed = await _validateRuntimeAccess();
      if (!runtimeAllowed) return;
      await _clearLoginGuard();
    } on SignInWithAppleAuthorizationException catch (error) {
      if (error.code == AuthorizationErrorCode.canceled) return;
      debugPrint('Express Apple sign-in failed: ${error.code} ${error.message}');
      _message('No se pudo iniciar sesión con Apple. Intenta nuevamente.');
    } on AuthException catch (error) {
      _message(error.message);
    } catch (error, stack) {
      debugPrint('Express Apple sign-in failed: $error\n$stack');
      _message('No se pudo iniciar sesión con Apple. Intenta nuevamente.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _clearLoginGuard() async {
    try {
      await _retryTransientBackend(
        'auth_login_guard_clear_current',
        () => supabase.rpc('auth_login_guard_clear_current'),
      );
    } catch (error, stack) {
      // A successful authentication must not be turned into a visible login
      // failure only because clearing the local guard bookkeeping timed out.
      debugPrint('Express login guard clear deferred: $error\n$stack');
    }
  }

  Future<bool> _validateRuntimeAccess() async {
    final scope = await _retryTransientBackend(
      'resolve_runtime_access',
      resolveExpressRuntimeAccess,
    );
    final allowed = scope['allowed'] == true;

    if (allowed) return true;

    await supabase.auth.signOut();
    ExpressRuntimeChannel.resetForSignedOutUser();
    _message(
      'Esta cuenta no está habilitada para esta aplicación.',
    );
    return false;
  }

  /// Revisa el formato del correo y, si parece mal escrito, pregunta si se
  /// quiso decir el dominio correcto. Devuelve `false` si hay que detenerse.
  Future<bool> _confirmEmailSpelling() async {
    final normalized = EmailTypoGuard.normalize(email.text);
    if (!EmailTypoGuard.isValidFormat(normalized)) {
      _message('Revisa tu correo: no tiene un formato válido.');
      return false;
    }
    if (email.text != normalized) email.text = normalized;
    final suggested = EmailTypoGuard.suggestion(normalized);
    if (suggested == null || !mounted) return true;
    final useSuggestion = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('¿Tu correo está bien escrito?'),
        content: Text(
          '¿Quisiste decir $suggested?\n\n'
          'Si el correo tiene un error, no te llegará el mensaje de confirmación.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('No, está bien'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sí, corregir'),
          ),
        ],
      ),
    );
    if (useSuggestion == null) return false;
    if (useSuggestion) email.text = suggested;
    return true;
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (email.text.trim().isEmpty || password.text.isEmpty) {
      _message('Ingresa tu correo y contraseña.');
      return;
    }
    if (register && name.text.trim().isEmpty) {
      _message('Ingresa tu nombre completo.');
      return;
    }
    if (register && phone.text.trim().isEmpty) {
      _message('Ingresa tu número de teléfono.');
      return;
    }
    if (register && password.text.length < 8) {
      _message('Usa una contraseña de al menos 8 caracteres.');
      return;
    }
    if (register && !await _confirmEmailSpelling()) return;

    setState(() => busy = true);
    try {
      if (register) {
        final redirectTo = _emailRedirectUrl();
        final normalizedPhone = _normalizeRegistrationPhone();
        final normalizedDigits =
            normalizedPhone.replaceAll(RegExp('[^0-9]'), '');
        if (!normalizedPhone.startsWith('+') ||
            normalizedDigits.length < 7 ||
            normalizedDigits.length > 15) {
          _message('Ingresa un número de teléfono válido.');
          return;
        }
        // Un teléfono solo puede pertenecer a una cuenta. Si la consulta falla
        // se sigue adelante: el servidor lo vuelve a comprobar.
        var phoneTaken = false;
        try {
          final taken = await supabase
              .rpc('phone_is_registered_v1', params: {'p_phone': normalizedPhone});
          phoneTaken = taken == true;
        } catch (_) {}
        if (phoneTaken) {
          _message(
            'Este número de teléfono ya está registrado en otra cuenta. '
            'Usa otro número o inicia sesión con tu cuenta existente.',
          );
          return;
        }
        final response = await supabase.auth.signUp(
          email: email.text.trim(),
          password: password.text,
          emailRedirectTo: redirectTo,
          data: {
            'full_name': name.text.trim(),
            'phone': normalizedPhone,
            'phone_country_code': phoneCountryCode,
            if (normalizeSalesCode(salesCode.text) != null)
              'sales_code': normalizeSalesCode(salesCode.text),
            if (normalizeSalesCode(salesCode.text) != null)
              'sales_origin': _cameFromSalesQr ? 'qr' : 'codigo',
            'account_type': 'passenger',
            'active_mode': 'passenger',
          },
        );

        await SalesCodeStore.clear();
        if (!mounted) return;
        if (response.session == null) {
          _message(
            'Cuenta Express creada. Confirma tu correo para ingresar. '
            'Tu número quedará registrado sin código SMS.',
          );
          setState(() => register = false);
        }
      } else {
        final loginEmail = email.text.trim();
        try {
          await supabase.auth.signInWithPassword(
            email: loginEmail,
            password: password.text,
          );
          final runtimeAllowed = await _validateRuntimeAccess();
          if (!runtimeAllowed) return;
          await _clearLoginGuard();
        } on AuthException catch (e) {
          if (e.code == 'invalid_credentials') {
            _message('Correo o contraseña incorrectos. Intenta nuevamente.');
            return;
          }
          rethrow;
        }
      }
    } on AuthException catch (e) {
      if (register &&
          (e.code == 'unexpected_failure' ||
              e.message.toLowerCase().contains('database error'))) {
        // El servidor rechazó el alta, normalmente por un teléfono ya usado.
        _message(
          'No se pudo crear la cuenta. Si tu teléfono o tu correo ya están '
          'registrados, inicia sesión con tu cuenta existente.',
        );
      } else {
        _message(
          e.code == 'email_not_confirmed'
              ? 'Confirma tu correo antes de iniciar sesión.'
              : 'No se pudo iniciar sesión. Revisa tus datos e intenta nuevamente.',
        );
      }
    } catch (error, stack) {
      debugPrint('Express auth operation failed: $error\n$stack');
      _message('No se pudo completar la operación. Intenta nuevamente.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _resetPassword() async {
    if (email.text.trim().isEmpty) {
      _message('Escribe primero tu correo.');
      return;
    }
    FocusScope.of(context).unfocus();
    if (!await _confirmEmailSpelling() || !mounted) return;
    final value = email.text.trim();

    setState(() => busy = true);
    try {
      final redirectTo = _emailRedirectUrl();
      await supabase.auth.resetPasswordForEmail(
        value,
        redirectTo: redirectTo,
      );
      _message(
        'Si el correo está registrado, recibirás un enlace seguro para restablecer tu contraseña y reactivar la cuenta. Revisa también spam.',
      );
    } on AuthException catch (e) {
      _message(e.message);
    } catch (error, stack) {
      debugPrint('Express password recovery failed: $error\n$stack');
      _message('No se pudo enviar el correo de recuperación. Intenta nuevamente.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  // La entrada del pasajero usa la paleta única de la maqueta (4.23). El registro
  // de conductor en la web (driverRegistrationMode) se queda como hoy.
  bool get _passengerStyle => !widget.driverRegistrationMode;

  // Campos y botones de la maqueta: borde 1 px #D1D5DB, radio 14 en campos y 12 en botones.
  ThemeData _entryTheme(ThemeData base, bool dark) {
    final line = dark ? const Color(0xFF3B424E) : PassengerPalette.fieldLine;
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: c, width: w),
        );
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    final accent = PassengerPalette.accent(context);
    return base.copyWith(
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
        filled: true,
        fillColor: PassengerPalette.surface(context),
        border: border(line),
        enabledBorder: border(line),
        focusedBorder: border(accent, 1.5),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: PassengerPalette.blue,
          foregroundColor: Colors.white,
          disabledBackgroundColor:
              dark ? const Color(0xFF293B5F) : PassengerPalette.line,
          disabledForegroundColor:
              dark ? const Color(0xFF9CA3AF) : PassengerPalette.disabledInk,
          shape: shape,
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: accent,
          side: BorderSide(color: line),
          shape: shape,
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: accent,
          textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      dividerTheme: DividerThemeData(color: PassengerPalette.border(context), space: 1),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      backgroundColor: dark
          ? const Color(0xFF0F1115)
          : (_passengerStyle ? PassengerPalette.gray : const Color(0xFFF5F7FB)),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final desktop = constraints.maxWidth >= 900;
            return ExpressMotionEntrance(
              duration: ExpressMotion.emphasis,
              verticalOffset: desktop ? 0 : 10,
              child: desktop
                  ? Row(
                      children: [
                        const Expanded(flex: 11, child: _BrandPanel()),
                        Expanded(flex: 9, child: _formArea()),
                      ],
                    )
                  : _mobileLayout(),
            );
          },
        ),
      ),
    );
  }

  Widget _mobileLayout() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 28, 22, 28),
      child: Column(
        children: [
          _CompactBrand(passenger: _passengerStyle),
          const SizedBox(height: 28),
          _authCard(),
        ],
      ),
    );
  }

  Widget _formArea() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(42),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: _authCard(),
        ),
      ),
    );
  }

  Widget _authCard() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final pass = _passengerStyle;
    final titleColor = pass
        ? PassengerPalette.text(context)
        : (dark ? const Color(0xFFF8FAFC) : const Color(0xFF101828));
    final bodyColor = pass
        ? PassengerPalette.muted(context)
        : (dark ? const Color(0xFFB9C0CC) : const Color(0xFF667085));
    final cardColor = dark ? const Color(0xFF17191E) : Colors.white;
    final borderColor = pass
        ? PassengerPalette.border(context)
        : (dark ? const Color(0xFF2B2F36) : const Color(0xFFE4E9F0));

    final card = Container(
      width: double.infinity,
      padding: EdgeInsets.all(pass ? 24 : 28),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
        boxShadow: [
          BoxShadow(
            color: dark
                ? const Color(0x66000000)
                : (pass ? const Color(0x0A111827) : const Color(0x0A0F172A)),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExpressMotionSwap(
            alignment: Alignment.centerLeft,
            incomingOffset: const Offset(.025, 0),
            child: Column(
              key: ValueKey(register ? 'auth-register-header' : 'auth-login-header'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  register
                      ? (widget.driverRegistrationMode
                          ? 'Regístrate para conducir'
                          : 'Crea tu cuenta')
                      : 'Bienvenido a Express',
                  style: TextStyle(
                    color: titleColor,
                    fontSize: 27,
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  register
                      ? (widget.driverRegistrationMode
                          ? 'Crea tu cuenta o continúa con Google. Luego completa tus documentos y espera la aprobación.'
                          : 'Crea una sola cuenta Express para todos los servicios.')
                      : 'Ingresa con tu cuenta Express.',
                  style: TextStyle(color: bodyColor, height: 1.4),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          AnimatedSize(
            duration: ExpressMotion.duration(
              context,
              ExpressMotion.emphasis,
            ),
            curve: ExpressMotion.emphasized,
            alignment: Alignment.topCenter,
            child: ExpressMotionSwap(
              alignment: Alignment.topCenter,
              child: register
                  ? Column(
                      key: const ValueKey('auth-register-fields'),
                      children: [
                        TextField(
                          controller: name,
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Nombre completo',
                            prefixIcon: Icon(Icons.person_outline_rounded),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 128,
                              child: _phoneCountryFromLocation
                                  ? InputDecorator(
                                      decoration: const InputDecoration(
                                        labelText: 'Código',
                                      ),
                                      child: Text(
                                        _phoneDialCode(phoneCountryCode),
                                      ),
                                    )
                                  : DropdownButtonFormField<String>(
                                key: ValueKey(
                                  'register-phone-country-' +
                                      phoneCountryCode +
                                      '-' +
                                      phoneCountries.length.toString(),
                                ),
                                initialValue: phoneCountryCode,
                                decoration: const InputDecoration(
                                  labelText: 'País',
                                ),
                                items: phoneCountries
                                    .map(
                                      (row) => DropdownMenuItem<String>(
                                        value: row['country_code']
                                            ?.toString()
                                            .toUpperCase(),
                                        child: Text(
                                          (row['country_code'] ?? '').toString() +
                                              ' ' +
                                              (row['calling_code'] ?? '').toString(),
                                        ),
                                      ),
                                    )
                                    .toList(),
                                onChanged: busy
                                    ? null
                                    : (value) {
                                        if (value != null) {
                                          _phoneCountryTouched = true;
                                          setState(
                                            () => phoneCountryCode = value,
                                          );
                                        }
                                      },
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: phone,
                                keyboardType: TextInputType.phone,
                                textInputAction: TextInputAction.next,
                                decoration: InputDecoration(
                                  labelText: 'Teléfono',
                                  prefixText:
                                      _phoneDialCode(phoneCountryCode) + ' ',
                                  prefixIcon:
                                      const Icon(Icons.phone_outlined),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        SalesCodeField(
                          controller: salesCode,
                          fromQr: _cameFromSalesQr,
                        ),
                        const SizedBox(height: 12),
                      ],
                    )
                  : const SizedBox(
                      key: ValueKey('auth-login-fields-placeholder'),
                    ),
            ),
          ),
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(
              labelText: 'Correo electrónico',
              prefixIcon: Icon(Icons.mail_outline_rounded),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: password,
            obscureText: obscurePassword,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => busy ? null : _submit(),
            decoration: InputDecoration(
              labelText: 'Contraseña',
              prefixIcon: const Icon(Icons.lock_outline_rounded),
              suffixIcon: IconButton(
                onPressed: () => setState(() => obscurePassword = !obscurePassword),
                icon: Icon(obscurePassword ? Icons.visibility_outlined : Icons.visibility_off_outlined),
              ),
            ),
          ),
          if (!register)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                style: TextButton.styleFrom(
                  foregroundColor: pass
                      ? PassengerPalette.accent(context)
                      : (dark
                          ? const Color(0xFF9CC2FF)
                          : const Color(0xFF01339E)),
                ),
                onPressed: busy ? null : _resetPassword,
                child: const Text('¿Olvidaste tu contraseña?'),
              ),
            )
          else
            const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: FilledButton(
              onPressed: busy ? null : _submit,
              child: ExpressMotionSwap(
                duration: ExpressMotion.fast,
                child: busy
                    ? const SizedBox.square(
                        key: ValueKey('auth-submit-busy'),
                        dimension: 22,
                        child: CircularProgressIndicator(strokeWidth: 2.2),
                      )
                    : Text(
                        register ? 'Crear cuenta' : 'Ingresar',
                        key: ValueKey(
                          register ? 'auth-submit-register' : 'auth-submit-login',
                        ),
                      ),
              ),
            ),
          ),
          if ((!register || widget.driverRegistrationMode || _cameFromSalesQr) &&
              _googleAuthEnabled) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                const Expanded(child: Divider()),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'o',
                    style: TextStyle(
                      color: pass
                          ? PassengerPalette.disabledInk
                          : (dark
                              ? const Color(0xFFAAB2C0)
                              : const Color(0xFF98A2B3)),
                    ),
                  ),
                ),
                const Expanded(child: Divider()),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: pass
                      ? PassengerPalette.text(context)
                      : (dark
                          ? const Color(0xFFF1F5F9)
                          : const Color(0xFF101828)),
                  side: BorderSide(
                    color: dark
                        ? const Color(0xFF3B424E)
                        : (pass
                            ? PassengerPalette.fieldLine
                            : const Color(0xFFD0D5DD)),
                  ),
                ),
                onPressed: busy ? null : _signInWithGoogle,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text(
                      'G',
                      style: TextStyle(
                        color: Color(0xFF4285F4),
                        fontSize: 21,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      register ? 'Registrarse con Google' : 'Continuar con Google',
                    ),
                  ],
                ),
              ),
            ),
          ],
          if ((!register || widget.driverRegistrationMode || _cameFromSalesQr) &&
              _googleAuthEnabled &&
              defaultTargetPlatform == TargetPlatform.iOS) ...[
            const SizedBox(height: 14),
            SignInWithAppleButton(
              text: register ? 'Registrarse con Apple' : 'Continuar con Apple',
              style: dark
                  ? SignInWithAppleButtonStyle.white
                  : SignInWithAppleButtonStyle.black,
              height: 52,
              onPressed: busy ? null : _signInWithApple,
            ),
          ],
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            height: 50,
            child: OutlinedButton(
              onPressed: busy
                  ? null
                  : () => setState(() {
                        register = !register;
                        obscurePassword = true;
                      }),
              child: ExpressMotionSwap(
                duration: ExpressMotion.fast,
                child: Text(
                  register ? 'Ya tengo cuenta' : 'Crear una cuenta',
                  key: ValueKey(
                    register ? 'auth-toggle-login' : 'auth-toggle-register',
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Center(
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 4,
              children: [
                TextButton(
                  onPressed: () => _openPolicy(
                    'https://expressviajes.online/privacidad/',
                  ),
                  child: const Text('Privacidad'),
                ),
                Text(
                  '·',
                  style: TextStyle(color: bodyColor),
                ),
                TextButton(
                  onPressed: () => _openPolicy(
                    'https://expressviajes.online/terminos/',
                  ),
                  child: const Text('Términos'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    return pass
        ? Theme(data: _entryTheme(Theme.of(context), dark), child: card)
        : card;
  }
}

class ExpressPasswordRecoveryPage extends StatefulWidget {
  final VoidCallback onDone;

  const ExpressPasswordRecoveryPage({
    super.key,
    required this.onDone,
  });

  @override
  State<ExpressPasswordRecoveryPage> createState() =>
      _ExpressPasswordRecoveryPageState();
}

class _ExpressPasswordRecoveryPageState
    extends State<ExpressPasswordRecoveryPage> {
  final password = TextEditingController();
  final confirmation = TextEditingController();

  bool busy = false;
  bool obscurePassword = true;
  bool obscureConfirmation = true;

  SupabaseClient get supabase => Supabase.instance.client;

  @override
  void dispose() {
    password.dispose();
    confirmation.dispose();
    super.dispose();
  }

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _save() async {
    FocusScope.of(context).unfocus();
    final value = password.text;

    if (value.length < 8) {
      _message('La nueva contraseña debe tener al menos 8 caracteres.');
      return;
    }
    if (value != confirmation.text) {
      _message('Las contraseñas no coinciden.');
      return;
    }

    setState(() => busy = true);
    var passwordUpdated = false;
    try {
      await supabase.auth.updateUser(
        UserAttributes(password: value),
      );
      passwordUpdated = true;
      await supabase.rpc('auth_login_guard_clear_current');
      _message('Contraseña actualizada y cuenta reactivada correctamente.');
      await Future<void>.delayed(const Duration(milliseconds: 650));
      await supabase.auth.signOut();
      widget.onDone();
    } on AuthException catch (e) {
      _message(e.message);
    } catch (_) {
      _message(
        passwordUpdated
            ? 'La contraseña cambió, pero no se pudo reactivar el acceso. Abre nuevamente el enlace de recuperación e inténtalo otra vez.'
            : 'No se pudo actualizar la contraseña. Solicita un enlace nuevo.',
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _cancel() async {
    if (busy) return;
    try {
      await supabase.auth.signOut();
    } finally {
      widget.onDone();
    }
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = dark ? const Color(0xFF17191E) : Colors.white;
    final borderColor = dark ? const Color(0xFF2B2F36) : const Color(0xFFE4E9F0);
    final titleColor = dark ? const Color(0xFFF8FAFC) : const Color(0xFF101828);
    final bodyColor = dark ? const Color(0xFFB9C0CC) : const Color(0xFF667085);

    return Scaffold(
      backgroundColor: dark ? const Color(0xFF0F1115) : const Color(0xFFF5F7FB),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: cardColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: borderColor),
                  boxShadow: [
                    BoxShadow(
                      color: dark
                          ? const Color(0x66000000)
                          : const Color(0x0A0F172A),
                      blurRadius: 30,
                      offset: const Offset(0, 12),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _LogoMark(light: false),
                    const SizedBox(height: 26),
                    Text(
                      'Crea una contraseña nueva',
                      style: TextStyle(
                        color: titleColor,
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'El enlace de recuperación fue validado. Escribe una contraseña nueva para tu cuenta Express.',
                      style: TextStyle(
                        color: bodyColor,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 24),
                    TextField(
                      controller: password,
                      obscureText: obscurePassword,
                      textInputAction: TextInputAction.next,
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: InputDecoration(
                        labelText: 'Nueva contraseña',
                        prefixIcon: const Icon(Icons.lock_outline_rounded),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => obscurePassword = !obscurePassword,
                          ),
                          icon: Icon(
                            obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: confirmation,
                      obscureText: obscureConfirmation,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => busy ? null : _save(),
                      autofillHints: const [AutofillHints.newPassword],
                      decoration: InputDecoration(
                        labelText: 'Confirmar contraseña',
                        prefixIcon: const Icon(Icons.lock_reset_rounded),
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => obscureConfirmation = !obscureConfirmation,
                          ),
                          icon: Icon(
                            obscureConfirmation
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 22),
                    SizedBox(
                      width: double.infinity,
                      height: 54,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF01339E),
                          foregroundColor: Colors.white,
                          disabledBackgroundColor: dark
                              ? const Color(0xFF293B5F)
                              : const Color(0xFFAFC4F7),
                        ),
                        onPressed: busy ? null : _save,
                        child: busy
                            ? const SizedBox.square(
                                dimension: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                ),
                              )
                            : const Text('Guardar nueva contraseña'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: dark
                              ? const Color(0xFF9CC2FF)
                              : const Color(0xFF01339E),
                        ),
                        onPressed: busy ? null : _cancel,
                        child: const Text('Cancelar y volver al inicio de sesión'),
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
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(54),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF073B8C), Color(0xFF0B57D0), Color(0xFF39A0FF)],
        ),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _LogoMark(light: true),
          Spacer(),
          Text(
            'Muévete. Envía.\nTrabaja con Express.',
            style: TextStyle(color: Colors.white, fontSize: 44, height: 1.05, fontWeight: FontWeight.w900),
          ),
          SizedBox(height: 18),
          Text(
            'Una sola plataforma para clientes y conductores.',
            style: TextStyle(color: Color(0xFFDCEAFF), fontSize: 17, height: 1.5),
          ),
          Spacer(),
          Text('Express · Viajes', style: TextStyle(color: Color(0xFFBFD8FF))),
        ],
      ),
    );
  }
}

class _CompactBrand extends StatelessWidget {
  final bool passenger;
  const _CompactBrand({this.passenger = false});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      children: [
        _LogoMark(light: false, passenger: passenger),
        const SizedBox(height: 10),
        Text(
          'Viajes en una sola app',
          style: TextStyle(
            color: passenger
                ? PassengerPalette.muted(context)
                : (dark ? const Color(0xFFB9C0CC) : const Color(0xFF667085)),
            fontSize: passenger ? 14 : null,
          ),
        ),
      ],
    );
  }
}

class _LogoMark extends StatelessWidget {
  final bool light;
  final bool passenger;
  const _LogoMark({required this.light, this.passenger = false});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const ExpressOfficialLogo(size: 48, radius: 15),
        const SizedBox(width: 12),
        Text(
          'Express',
          style: TextStyle(
            color: light
                ? Colors.white
                : (passenger
                    ? PassengerPalette.text(context)
                    : (dark ? const Color(0xFFF8FAFC) : const Color(0xFF101828))),
            fontSize: 30,
            fontWeight: FontWeight.w900,
          ),
        ),
      ],
    );
  }
}
