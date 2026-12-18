import 'package:expressdelivery/driver_floating_offer_policy.dart';
import 'package:expressdelivery/driver_floating_offers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('express/floating_offers');
  final now = DateTime.utc(2026, 10, 15, 12);
  final offer = FloatingOfferCard(
    offerId: 'o1',
    service: FloatingOfferService.taxi,
    priceLabel: r'$3.500',
    routeLabel: 'Centro → Aeropuerto',
    expiresAt: now.add(const Duration(seconds: 30)),
  );

  late List<String> calls;
  late bool permission;
  String? pendingNativeOffer;

  setUp(() {
    calls = <String>[];
    permission = true;
    pendingNativeOffer = null;
    SharedPreferences.setMockInitialValues(
      <String, Object>{driverFloatingOfferSettingKey: true},
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'hasPermission') return permission;
      if (call.method == 'show') return true;
      if (call.method == 'consumePendingOpen') {
        final pending = pendingNativeOffer;
        pendingNativeOffer = null;
        return pending;
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  DriverFloatingOfferController controller() => DriverFloatingOfferController(
        bridge: DriverFloatingOfferBridge(),
        settings: const DriverFloatingOfferSettings(),
      );

  test('opt-in is isolated between driver accounts', () async {
    final first = DriverFloatingOfferSettings(accountId: 'driver-a');
    final second = DriverFloatingOfferSettings(accountId: 'driver-b');
    expect(await first.isEnabled(), isFalse);
    expect(await second.isEnabled(), isFalse);
    await first.setEnabled(true);
    expect(await first.isEnabled(), isTrue);
    expect(await second.isEnabled(), isFalse);
  });

  test('the setting is off by default and never requests permission itself', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    expect(await const DriverFloatingOfferSettings().isEnabled(), isFalse);
    final c = controller();
    await c.sync(
      offer: offer,
      driverOnline: true,
      driverAvailable: true,
      appInForeground: false,
      now: now,
    );
    expect(calls, isNot(contains('show')));
    expect(calls, isNot(contains('openPermissionSettings')));
  });

  test('shows the card once when every condition holds, not twice', () async {
    final c = controller();
    for (var i = 0; i < 2; i++) {
      await c.sync(
        offer: offer,
        driverOnline: true,
        driverAvailable: true,
        appInForeground: false,
        now: now,
      );
    }
    expect(calls.where((m) => m == 'show').length, 1);
    expect(c.shownOfferId, 'o1');
  });

  test('updates a card when the displayed price changes for the same id', () async {
    final c = controller();
    await c.sync(
      offer: offer, driverOnline: true, driverAvailable: true,
      appInForeground: false, now: now,
    );
    final newer = FloatingOfferCard(
      offerId: offer.offerId,
      service: offer.service,
      priceLabel: 'CLP 4.000',
      routeLabel: offer.routeLabel,
      expiresAt: offer.expiresAt,
    );
    await c.sync(
      offer: newer, driverOnline: true, driverAvailable: true,
      appInForeground: false, now: now,
    );
    expect(calls.where((method) => method == 'show').length, 2);
  });

  test('close hides safely even with no acknowledged shown view', () async {
    final c = controller();
    await c.close();
    expect(calls, contains('hide'));
    expect(c.shownOfferId, isNull);
  });

  test('hides when the app returns to the foreground or the driver goes offline', () async {
    final c = controller();
    await c.sync(
      offer: offer,
      driverOnline: true,
      driverAvailable: true,
      appInForeground: false,
      now: now,
    );
    await c.sync(
      offer: offer,
      driverOnline: true,
      driverAvailable: true,
      appInForeground: true,
      now: now,
    );
    expect(calls.last, 'hide');
    expect(c.shownOfferId, isNull);
  });

  test('never shows an expired offer', () async {
    final c = controller();
    await c.sync(
      offer: offer,
      driverOnline: true,
      driverAvailable: true,
      appInForeground: false,
      now: offer.expiresAt,
    );
    expect(calls, isNot(contains('show')));
  });

  test('without the overlay permission nothing is shown', () async {
    permission = false;
    final c = controller();
    await c.sync(
      offer: offer,
      driverOnline: true,
      driverAvailable: true,
      appInForeground: false,
      now: now,
    );
    expect(calls, isNot(contains('show')));
  });

  test('a missing native plugin degrades to no card instead of an error', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    final c = controller();
    await expectLater(
      c.sync(
        offer: offer,
        driverOnline: true,
        driverAvailable: true,
        appInForeground: false,
        now: now,
      ),
      completes,
    );
    expect(c.shownOfferId, isNull);
  });

  test('native cold-start tap can be consumed only once', () async {
    final bridge = DriverFloatingOfferBridge();
    pendingNativeOffer = 'offer-after-restart';
    expect(await bridge.consumePendingOpen(), 'offer-after-restart');
    expect(await bridge.consumePendingOpen(), isNull);
    expect(calls.where((method) => method == 'consumePendingOpen').length, 2);
    bridge.dispose();
  });

  test('native open is routed once, while unknown actions are discarded', () async {
    final actions = <String>[];
    final bridge = DriverFloatingOfferBridge(
      onAction: (id, action) => actions.add('$id:$action'),
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('action', <String, Object>{
          'offerId': 'o1',
          'action': 'open',
        }),
      ),
      (_) {},
    );
    await messenger.handlePlatformMessage(
      channel.name,
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('action', <String, Object>{
          'offerId': 'o1',
          'action': 'explode',
        }),
      ),
      (_) {},
    );
    expect(actions, <String>['o1:open']);
    bridge.dispose();
  });


  test('open overlay directs to the in-app offer popup without accepting', () {
    driverFloatingOfferFocus.value = null;
    applyFloatingOfferAction('o9', 'open');
    expect(driverFloatingOfferFocus.value, 'o9');
    driverFloatingOfferFocus.value = null;
  });

  test('accept only focuses the offer; reject writes nothing and does not focus', () {
    driverFloatingOfferFocus.value = null;
    applyFloatingOfferAction('o9', 'reject');
    expect(driverFloatingOfferFocus.value, isNull);
    applyFloatingOfferAction('o9', 'accept');
    expect(driverFloatingOfferFocus.value, 'o9');
    driverFloatingOfferFocus.value = null;
  });

  test('counter and decline carry only a step index and the shown price', () {
    driverFloatingOfferFocus.value = null;
    driverFloatingOfferIntent.value = null;
    applyFloatingOfferAction('o9', 'counter', stepIndex: 1, fareAmount: '15');
    expect(driverFloatingOfferFocus.value, 'o9');
    final intent = driverFloatingOfferIntent.value!;
    expect(intent.action, 'counter');
    expect(intent.stepIndex, 1);
    expect(intent.fareAmount, '15');
    applyFloatingOfferAction('o9', 'decline');
    expect(driverFloatingOfferIntent.value!.action, 'decline');
    driverFloatingOfferFocus.value = null;
    driverFloatingOfferIntent.value = null;
  });

  test('consumePendingAction returns the full action once and rejects bad data', () async {
    final bridge = DriverFloatingOfferBridge();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    Object? reply = <String, Object?>{
      'offerId': 'o1', 'action': 'counter', 'stepIndex': 2, 'fareAmount': '15',
    };
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'consumePendingAction') return null;
      final value = reply;
      reply = null;
      return value;
    });
    final first = await bridge.consumePendingAction();
    expect(first!.offerId, 'o1');
    expect(first.action, 'counter');
    expect(first.stepIndex, 2);
    expect(first.fareAmount, '15');
    expect(await bridge.consumePendingAction(), isNull);
    reply = <String, Object?>{'offerId': 'o1', 'action': 'explode'};
    expect(await bridge.consumePendingAction(), isNull);
    bridge.dispose();
  });

  test('native decline and counter are routed with their step', () async {
    final actions = <String>[];
    final bridge = DriverFloatingOfferBridge(
      onAction: (id, action) => actions.add('$id:$action'),
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    Future<void> send(Map<String, Object> args) => messenger.handlePlatformMessage(
          channel.name,
          const StandardMethodCodec().encodeMethodCall(MethodCall('action', args)),
          (_) {},
        );
    await send({'offerId': 'o1', 'action': 'decline'});
    expect(driverFloatingOfferIntent.value!.action, 'decline');
    await send({'offerId': 'o2', 'action': 'counter', 'stepIndex': 0, 'fareAmount': '9'});
    expect(driverFloatingOfferIntent.value!.stepIndex, 0);
    expect(actions, ['o1:decline', 'o2:counter']);
    driverFloatingOfferFocus.value = null;
    driverFloatingOfferIntent.value = null;
    bridge.dispose();
  });
}
