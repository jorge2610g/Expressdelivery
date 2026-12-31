import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Sesión cerrada desde el servidor: aunque el JWT siga vigente, REST y las
/// funciones responden 401 `session_closed`. La app sale sola a la entrada.
const String kSessionClosedNotice = 'Tu sesión se cerró. Vuelve a entrar.';
const String kSessionReplacedNotice =
    'Tu cuenta se abrió en otro teléfono. Aquí se cerró la sesión.';
const String kSessionClosedCallNotice =
    'Tu sesión se cerró. Vuelve a entrar para llamar.';

bool isSessionClosedError(Object? error) =>
    error.toString().contains('session_closed');

/// `session_id` que lleva el permiso (JWT), o null si no se puede leer.
String? sessionIdOfToken(String? token) {
  try {
    final body = token!.split('.')[1];
    final claims =
        jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(body))));
    final id = claims['session_id'];
    return id is String && id.isNotEmpty ? id : null;
  } catch (_) {
    return null;
  }
}

typedef SessionClosedStep = Future<void> Function();

/// Cliente HTTP de Supabase que reconoce el 401 `session_closed`.
class SessionClosedHttpClient extends http.BaseClient {
  SessionClosedHttpClient(this._inner, {SessionClosedGuard? guard})
      : _guard = guard;

  static const int _maxBody = 64 * 1024;

  final http.Client _inner;
  final SessionClosedGuard? _guard;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final response = await _inner.send(request);
    final path = request.url.path;
    if (response.statusCode != 401 ||
        !(path.startsWith('/rest/v1/') ||
            path.startsWith('/functions/v1/'))) {
      return response;
    }

    final chunks = <List<int>>[];
    var length = 0;
    final rest = StreamIterator<List<int>>(response.stream);
    var complete = true;
    while (await rest.moveNext()) {
      chunks.add(rest.current);
      length += rest.current.length;
      if (length > _maxBody) {
        complete = false;
        break;
      }
    }

    final closed = complete ? _sessionClosedBody(chunks) : null;
    if (closed != null) {
      final authorization = request.headers['Authorization'] ?? '';
      if (authorization.startsWith('Bearer ')) {
        // El error no llega a quien pidió hasta que la pantalla ya salió:
        // así no alcanza a enseñar su aviso o diálogo de error.
        await (_guard ?? SessionClosedGuard.instance)
            .report(
          authorization.substring(7),
          notice: closed['hint'] == 'other_device'
              ? kSessionReplacedNotice
              : kSessionClosedNotice,
        );
      }
    }

    Stream<List<int>> replay() async* {
      yield* Stream<List<int>>.fromIterable(chunks);
      if (complete) return;
      while (await rest.moveNext()) {
        yield rest.current;
      }
    }

    return http.StreamedResponse(
      replay(),
      response.statusCode,
      contentLength: response.contentLength,
      request: response.request,
      headers: response.headers,
      isRedirect: response.isRedirect,
      persistentConnection: response.persistentConnection,
      reasonPhrase: response.reasonPhrase,
    );
  }

  static Map? _sessionClosedBody(List<List<int>> chunks) {
    try {
      final body = jsonDecode(
        utf8.decode(chunks.expand((chunk) => chunk).toList()),
      );
      return body is Map &&
              (body['message'] == 'session_closed' ||
                  body['code'] == 'session_closed')
          ? body
          : null;
    } catch (_) {
      return null;
    }
  }

  @override
  void close() => _inner.close();
}

/// Cierra la sesión local y vuelve a la primera pantalla, una sola vez.
///
/// Además pregunta `session_alive_v1` al arrancar, al volver a primer plano y
/// cada [heartbeat], para que una app quieta también se entere. Si la cuenta
/// entra en otro teléfono, el servidor avisa al instante por [replaced].
class SessionClosedGuard with WidgetsBindingObserver {
  SessionClosedGuard({
    String? Function()? currentToken,
    Future<void> Function()? localSignOut,
    Future<void> Function()? ping,
    Stream<void> Function()? expired,
    Stream<void> Function()? replaced,
    this.stepTimeout = const Duration(seconds: 2),
    this.heartbeat = const Duration(seconds: 30),
  })  : _currentToken = currentToken ?? _supabaseToken,
        _localSignOut = localSignOut ?? _supabaseSignOut,
        _ping = ping ?? _supabasePing,
        _expired = expired ?? _supabaseExpired,
        _replaced = replaced ?? _supabaseReplaced;

  static final SessionClosedGuard instance = SessionClosedGuard();

  final String? Function() _currentToken;
  final Future<void> Function() _localSignOut;
  final Future<void> Function() _ping;
  final Stream<void> Function() _expired;
  final Stream<void> Function() _replaced;
  final Duration stepTimeout;
  final Duration heartbeat;

  GlobalKey<NavigatorState>? _navigatorKey;
  GlobalKey<ScaffoldMessengerState>? _messengerKey;
  List<SessionClosedStep> _beforeSignOut = const [];
  List<SessionClosedStep> _afterSignOut = const [];
  StreamSubscription<void>? _expiredSubscription;
  StreamSubscription<void>? _replacedSubscription;
  Timer? _timer;
  Timer? _popupSweep;
  Timer? _noticeSweep;
  String? _closingToken;
  Future<void>? _screenOut;
  bool _foreground = true;
  bool _attached = false;

  /// Encendido mientras la propia cuenta se está eliminando: esa sesión que
  /// desaparece no es un cierre desde otro teléfono.
  bool expectingClose = false;

  static String? _supabaseToken() =>
      Supabase.instance.client.auth.currentSession?.accessToken;

  static Future<void> _supabaseSignOut() =>
      Supabase.instance.client.auth.signOut(scope: SignOutScope.local);

  static Future<void> _supabasePing() async {
    await Supabase.instance.client.rpc('session_alive_v1');
  }

  // Si el token se renueva justo cuando la sesión ya no existe, Supabase sale
  // solo: igual hay que cerrar lo que esté abierto encima y avisar.
  static Stream<void> _supabaseExpired() =>
      Supabase.instance.client.auth.onAuthStateChange.where(
        (state) =>
            state.event == AuthChangeEvent.signedOut &&
            state.signOutReason == SignOutReason.sessionExpired,
      );

  /// Canal privado de la sesión abierta; cambia solo al entrar o salir.
  static Stream<void> _supabaseReplaced() {
    final client = Supabase.instance.client;
    final closed = StreamController<void>();
    StreamSubscription<AuthState>? auth;
    RealtimeChannel? channel;
    String? current;

    void follow(String? token) {
      final id = sessionIdOfToken(token);
      if (id == current) return;
      current = id;
      final previous = channel;
      channel = null;
      if (previous != null) unawaited(client.removeChannel(previous));
      if (id == null) return;
      channel = client
          .channel(
            'session:$id',
            opts: const RealtimeChannelConfig(private: true),
          )
          .onBroadcast(
            event: 'closed',
            callback: (_) {
              if (!closed.isClosed && current == id) closed.add(null);
            },
          )
          .subscribe();
    }

    closed.onListen = () {
      follow(client.auth.currentSession?.accessToken);
      auth = client.auth.onAuthStateChange.listen(
        (state) => follow(state.session?.accessToken),
        onError: (Object _) {},
      );
    };
    closed.onCancel = () async {
      await auth?.cancel();
      follow(null);
    };
    return closed.stream;
  }

  /// Cada entrypoint registra sus claves y sus pasos de cierre.
  void attach({
    required GlobalKey<NavigatorState> navigatorKey,
    required GlobalKey<ScaffoldMessengerState> messengerKey,
    List<SessionClosedStep> beforeSignOut = const [],
    List<SessionClosedStep> afterSignOut = const [],
  }) {
    detach();
    _attached = true;
    _navigatorKey = navigatorKey;
    _messengerKey = messengerKey;
    _beforeSignOut = beforeSignOut;
    _afterSignOut = afterSignOut;
    WidgetsBinding.instance.addObserver(this);
    _expiredSubscription = _expired().listen(
      (_) {
        if (_screenOut == null && !expectingClose) _leave();
      },
      onError: (Object _) {},
    );
    _replacedSubscription = _replaced().listen(
      // También con la app minimizada: al volver ya está en el inicio.
      (_) => unawaited(_checkAlive(always: true)),
      onError: (Object _) {},
    );
    _timer = Timer.periodic(heartbeat, (_) => unawaited(_checkAlive()));
    // Al arrancar con sesión guardada se pregunta enseguida, sin esperar.
    unawaited(_checkAlive());
  }

  void detach() {
    if (!_attached) return;
    _attached = false;
    WidgetsBinding.instance.removeObserver(this);
    _expiredSubscription?.cancel();
    _expiredSubscription = null;
    _replacedSubscription?.cancel();
    _replacedSubscription = null;
    _timer?.cancel();
    _timer = null;
    _popupSweep?.cancel();
    _noticeSweep?.cancel();
    _navigatorKey = null;
    _messengerKey = null;
    _beforeSignOut = const [];
    _afterSignOut = const [];
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // `inactive` sigue a la vista (p. ej. la web sin foco).
    final resumed = state == AppLifecycleState.resumed;
    _foreground = resumed || state == AppLifecycleState.inactive;
    if (resumed) unawaited(_checkAlive());
  }

  Future<void> _checkAlive({bool always = false}) async {
    if ((!_foreground && !always) || _screenOut != null) return;
    try {
      if (_currentToken() == null) return;
      await _ping();
    } catch (_) {
      // Sin red o sin la función: el 401 lo reconoce el cliente HTTP.
    }
  }

  /// Aviso de `session_closed` para la petición que llevaba [token]. Termina
  /// cuando la pantalla ya salió; la limpieza sigue por detrás.
  Future<void> report(String token, {String notice = kSessionClosedNotice}) {
    if (expectingClose) return Future<void>.value();
    final leaving = _screenOut;
    if (leaving != null) {
      return token == _closingToken ? leaving : Future<void>.value();
    }
    // Un 401 rezagado de la sesión anterior no echa a quien ya volvió a entrar.
    if (token != _currentToken()) return Future<void>.value();

    _closingToken = token;
    final screenOut = Completer<void>();
    _screenOut = screenOut.future;

    // Los pasos arrancan juntos mientras la sesión aún existe (leen ahí su
    // token), pero ninguno retrasa la salida local.
    final cleanup = [for (final step in _beforeSignOut) _safely(step)];
    final signOut = _safely(_localSignOut);
    cleanup.addAll([for (final step in _afterSignOut) _safely(step)]);
    _leave(notice);
    unawaited(_finish(screenOut, signOut, cleanup));
    return screenOut.future;
  }

  Future<void> _finish(
    Completer<void> screenOut,
    Future<void> signOut,
    List<Future<void>> cleanup,
  ) async {
    try {
      // La sesión local se borra al instante; no se espera al servidor.
      await signOut.timeout(const Duration(milliseconds: 500), onTimeout: () {});
      // Un cuadro más: la pantalla de dentro ya no está montada.
      await WidgetsBinding.instance.endOfFrame
          .timeout(const Duration(milliseconds: 300), onTimeout: () {});
    } finally {
      screenOut.complete();
      await Future.wait([signOut, ...cleanup]);
      _screenOut = null;
      _closingToken = null;
    }
  }

  /// Un paso que falla o se cuelga no impide el cierre.
  Future<void> _safely(SessionClosedStep step) async {
    try {
      await step().timeout(stepTimeout);
    } catch (error) {
      debugPrint('Express session close step failed: $error');
    }
  }

  void _leave([String notice = kSessionClosedNotice]) {
    _navigatorKey?.currentState?.popUntil((route) => route.isFirst);
    try {
      _messengerKey?.currentState
        ?..clearSnackBars()
        ..removeCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(notice),
          duration: const Duration(seconds: 4),
        ));
    } catch (error) {
      debugPrint('Express session closed notice failed: $error');
    }
    // Errores de peticiones que ya iban en camino: se cierran sus diálogos y
    // sus avisos quedan en cola detrás del nuestro, que se descartan.
    _popupSweep?.cancel();
    _popupSweep = Timer(const Duration(seconds: 1), () {
      _navigatorKey?.currentState?.popUntil(
        (route) => route.isFirst || route is! PopupRoute,
      );
    });
    _noticeSweep?.cancel();
    _noticeSweep = Timer(const Duration(milliseconds: 3800), () {
      _messengerKey?.currentState?.clearSnackBars();
    });
  }
}
