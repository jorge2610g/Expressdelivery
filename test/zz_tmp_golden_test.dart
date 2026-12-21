import 'dart:io';
import 'dart:typed_data';
import 'package:expressdelivery/express_account_pages.dart';
import 'package:expressdelivery/services/express_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Servicio falso: devuelve datos fijos, ordenados del más nuevo al más viejo,
/// y respeta `to` y `limit` como las funciones reales.
class _FakeH extends ExpressService {
  final List<Map<String, dynamic>> trips;
  final List<Map<String, dynamic>> orders;
  bool failTrips = false;
  int tripCalls = 0;
  _FakeH({this.trips = const [], this.orders = const []});

  @override
  String get userId => 'yo';

  @override
  String get runtimeChannel => 'preview';

  @override
  Future<List<Map<String, dynamic>>> myTrips(
      {DateTime? from, DateTime? to, int? limit}) async {
    tripCalls++;
    if (failTrips) throw StateError('sin red');
    var rows = trips.where((t) {
      final d = DateTime.parse(t['created_at'] as String);
      return (from == null || !d.isBefore(from)) &&
          (to == null || d.isBefore(to));
    }).toList();
    if (limit != null) rows = rows.take(limit).toList();
    return rows;
  }

  @override
  Future<List<Map<String, dynamic>>> myRideRequests(
          {DateTime? from, DateTime? to, int? limit}) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> myDeliveries(
          {DateTime? from, DateTime? to, int? limit}) async =>
      const [];

  @override
  Future<List<Map<String, dynamic>>> marketplaceMyOrdersV2(
          {String? countryCode, int limit = 80}) async =>
      orders;

  @override
  Future<Map<String, dynamic>> marketplaceMerchantDetailV2(String id) async =>
      {'merchant': {'category_key': id == 'm-super' ? 'markets' : 'restaurants'}};
}

Map<String, dynamic> _tripH(int i, {String status = 'completed'}) {
  final created = DateTime.now().subtract(Duration(hours: 30 + i * 3));
  return {
    'id': 'trip-$i',
    'passenger_id': 'yo',
    'status': status,
    'created_at': created.toUtc().toIso8601String(),
    'final_fare': 2500,
    'ride_requests': {
      'category': 'motorcycle',
      'destination_address': 'Destino $i',
      'pickup_address': 'Origen $i',
      'currency': 'CLP',
    },
  };
}

class _FakeA extends ExpressService {
  bool methodsFail = false;
  String? preferredSaved;
  bool saveFails = false;

  @override
  String get userId => 'yo';

  @override
  String get runtimeChannel => 'preview';

  @override
  Future<Map<String, dynamic>?> myUser({bool forceRefresh = false}) async => {
        'full_name': 'Juan Soto',
        'created_at': '2025-03-01T00:00:00Z',
        'preferred_payment_method': 'cash',
      };

  @override
  Future<List<Map<String, dynamic>>> myTrips(
          {DateTime? from, DateTime? to, int? limit}) async =>
      [
        {'status': 'completed'},
        {'status': 'completed'},
        {'status': 'cancelled'},
      ];

  @override
  Future<Map<String, dynamic>> appSettings({bool forceRefresh = false}) async =>
      const {};

  @override
  Future<Map<String, dynamic>?> myDriverProfile(
          {bool forceRefresh = false}) async =>
      null;

  @override
  Future<List<Map<String, dynamic>>> myRidePaymentMethods() async {
    if (methodsFail) throw StateError('sin red');
    return [
      {'provider_key': 'cash', 'display_name': 'Efectivo'},
      {'provider_key': 'driver_qr', 'display_name': 'QR del conductor'},
      {'provider_key': 'wallet', 'display_name': 'Billetera Express'},
    ];
  }

  @override
  Future<Map<String, dynamic>> myWallet() async =>
      {'balance': 4500, 'currency': 'CLP'};

  @override
  Future<List<Map<String, dynamic>>> walletTransactions() async => [
        {
          'type': 'refund',
          'amount': 1500,
          'reference': '',
          'created_at': '2026-12-20T10:00:00Z',
        },
      ];

  @override
  Future<List<Map<String, dynamic>>> myPayments() async => const [];

  @override
  Future<List<Map<String, dynamic>>> walletTopupRequests() async => const [];

  @override
  Future<Map<String, dynamic>> myCancellationFeeDebts() async => const {};

  @override
  Future<Map<String, dynamic>> myAdminWalletAdjustmentDebts() async =>
      const {};

  @override
  Future<void> setPreferredRidePaymentMethod(String method) async {
    if (saveFails) throw StateError('no');
    preferredSaved = method;
  }
}


Future<void> _fonts() async {
  const root = '/home/user/fl/flutter/bin/cache/artifacts/material_fonts';
  Future<ByteData> r(String n) async => ByteData.view(Uint8List.fromList(await File('$root/$n').readAsBytes()).buffer);
  final f = FontLoader('Roboto')..addFont(r('Roboto-Regular.ttf'))..addFont(r('Roboto-Medium.ttf'))..addFont(r('Roboto-Bold.ttf'))..addFont(r('Roboto-Black.ttf'));
  await f.load();
  final i = FontLoader('MaterialIcons')..addFont(r('MaterialIcons-Regular.otf'));
  await i.load();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await Supabase.initialize(url: 'https://example.supabase.co', anonKey: 'a', authOptions: const FlutterAuthClientOptions(localStorage: EmptyLocalStorage()));
    await _fonts();
  });
  Future<void> shot(WidgetTester tester, Widget w, String name, {Future<void> Function()? after}) async {
    tester.view.physicalSize = const Size(390 * 2, 844 * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(debugShowCheckedModeBanner: false, theme: ThemeData(fontFamily: 'Roboto'), home: RepaintBoundary(key: const ValueKey('rb'), child: w)));
    await tester.pumpAndSettle();
    if (after != null) await after();
    await expectLater(find.byKey(const ValueKey('rb')), matchesGoldenFile('/tmp/claude-0/s/606354576241/scratchpad/$name.png'));
  }
  testWidgets('shots', (tester) async {
    final h = _FakeH(trips: [for (var i = 0; i < 25; i++) _tripH(i)]);
    await shot(tester, ExpressHistoryPage(service: h, driver: false), 'hist');
    await shot(tester, ExpressHistoryPage(service: h, driver: false), 'hist_sheet', after: () async { await tester.tap(find.byTooltip('Elegir servicio')); await tester.pumpAndSettle(); });
    await shot(tester, Scaffold(body: ExpressProfileHubPage(service: _FakeA(), driver: false, onSwitchMode: () {}, onExit: () {}, onSavedAddresses: () {}, onSafety: () {}, onRatings: () {})), 'perfil');
    await shot(tester, ExpressWalletPage(service: _FakeA(), driver: false), 'billetera');
    await shot(tester, ExpressPaymentMethodsPage(service: _FakeA()), 'metodos');
  });
}
