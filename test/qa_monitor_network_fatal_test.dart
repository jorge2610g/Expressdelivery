import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Ejecuta la función Edge real en Node, con un cliente de Supabase simulado.
const _runner = r'''
const fs = require('fs'), { stripTypeScriptTypes } = require('module');
const logs = JSON.parse(process.argv[1]);
const code = stripTypeScriptTypes(
  fs.readFileSync('supabase/functions/express-qa-monitor/index.ts', 'utf8'),
).replace(/^import .*$/gm, '');
const table = (name) => {
  const result = { data: name === 'app_error_logs' ? logs : [], count: 0 };
  const query = new Proxy({}, {
    get: (_, key) => key === 'then' ? (ok) => ok(result) : () => query,
  });
  return query;
};
let handler;
new Function('createClient', 'createRemoteJWKSet', 'jwtVerify', 'Deno', code)(
  () => ({ from: table }),
  () => null,
  async () => ({ payload: {
    repository: 'jorge2610g/Expressdelivery',
    ref: 'refs/heads/main',
    workflow_ref: 'x/.github/workflows/express-runtime-monitor.yml@refs/heads/main',
  } }),
  { env: { get: () => 'prueba' }, serve: (h) => { handler = h; } },
);
handler(new Request('http://local', {
  method: 'POST', headers: { authorization: 'Bearer prueba' }, body: '{}',
})).then((r) => r.text()).then((t) => process.stdout.write(t));
''';

Map<String, Object?> _log(
  String? user,
  String message, {
  String level = 'fatal',
}) => {
  'created_at': '2026-12-27T00:00:00Z',
  'user_id': user,
  'environment': 'production',
  'level': level,
  'source': 'flutter',
  'event_name': 'zone',
  'message': message,
  'build_number': 215,
};

Map<String, dynamic> _monitor(List<Map<String, Object?>> logs) {
  final result = Process.runSync(
    'node',
    ['-e', _runner, jsonEncode(logs)],
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
  expect(result.exitCode, 0, reason: '${result.stderr}');
  return jsonDecode(result.stdout as String) as Map<String, dynamic>;
}

const _lookup = "ClientException: Failed host lookup: 'x.supabase.co'";
const _tls = 'HandshakeException: Connection terminated during handshake';

void main() {
  test('un fatal de red de pocos usuarios reales queda como transitorio', () {
    final r = _monitor([
      _log('u1', _lookup),
      _log('u1', _lookup),
      _log('u2', _tls),
    ]);
    expect(r['verdict'], 'healthy');
    expect(r['confirmed_product_failures'], isEmpty);
    expect(r['ignored_transient_signals'], hasLength(3));
  });

  test('con 3 usuarios distintos avisa sin exponer sus ids', () {
    final r = _monitor([
      _log('u1', _lookup),
      _log('u2', _lookup),
      _log('u3', _tls),
      _log('u3', _tls),
    ]);
    expect(r['verdict'], 'warning');
    final warning = (r['warnings'] as List).single as Map;
    expect(warning['code'], 'REAL_USER_PRODUCTION_NETWORK_FATAL');
    expect(warning['count'], 4);
    expect(warning['users'], 3);
    expect(jsonEncode(warning), isNot(contains('u1')));
    expect(r['ignored_transient_signals'], isEmpty);
  });

  test('un solo fatal que no es de red sigue confirmado', () {
    final r = _monitor([_log('u1', 'Null check operator used on a null value')]);
    expect(r['verdict'], 'confirmed_product_failure');
    expect(
      (r['confirmed_product_failures'] as List).single['code'],
      'REAL_USER_PRODUCTION_FATAL',
    );
  });

  test('el recuento de Producción solo suma error y fatal', () {
    final r = _monitor([
      _log('u1', _lookup),
      _log('u1', 'algo falló', level: 'error'),
      _log('u1', 'aviso', level: 'warning'),
      _log('u1', 'dato', level: 'info'),
    ]);
    expect(r['real_user_production_error_count'], 2);
  });

  test('el fatal de una identidad sin usuario sigue como FATAL_RUNTIME', () {
    final r = _monitor([_log(null, _lookup)]);
    expect(
      (r['confirmed_product_failures'] as List).single['code'],
      'FATAL_RUNTIME',
    );
  });
}
