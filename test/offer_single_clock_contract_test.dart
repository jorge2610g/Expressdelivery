import 'dart:io';

import 'package:expressdelivery/driver_floating_offer_policy.dart';
import 'package:expressdelivery/driver_floating_offers.dart';
import 'package:expressdelivery/passenger_trip_actions.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Contratos de la oferta única (un reloj, un sonido) entre la tarjeta nativa y
/// la ventana de la app, del ✕/deslizar y de los botones de seguimiento.
/// El audio, el gesto y las notificaciones reales requieren QA en teléfono.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late String home;
  late String service;
  late String plugin;
  late String notifier;

  setUpAll(() {
    home = File('lib/video_style_home.dart').readAsStringSync();
    const dir = 'android_overlay/kotlin/com/express/usuario1';
    service = File('$dir/FloatingOfferService.kt').readAsStringSync();
    plugin = File('$dir/FloatingOfferPlugin.kt').readAsStringSync();
    notifier = File('$dir/TripTrackingNotifier.kt').readAsStringSync();
  });

  String body(String source, String start, String end) {
    final a = source.indexOf(start);
    expect(a, greaterThan(-1), reason: start);
    final b = source.indexOf(end, a + start.length);
    expect(b, greaterThan(a), reason: end);
    return source.substring(a, b);
  }

  group('segundo plano: la app no abre ventana ni suena', () {
    test('la ventana automática de taxi exige primer plano', () {
      final open = body(home, 'void _openDriverRequestPopup(',
          'Future<void> _openAutomaticDriverRequestPopup(');
      expect(open, contains('if (!_appInForeground) return;'));
      // La ventana manual (lista) no está bloqueada.
      expect(open, contains('automatic: false'));
    });

    test('la de envíos aplica la misma regla', () {
      final open = body(home, 'void _openDeliveryRequestPopup(',
          'void _presentDeliveryRequestPopup(');
      expect(open, contains('if (!_appInForeground) return;'));
    });

    test('el sonido solo arranca al presentar la ventana, por lo que resta', () {
      expect(home, contains('startExpressAlertSound(durationSeconds: popupSeconds);'));
      expect(home, contains('startExpressAlertSound(durationSeconds: deliverySeconds);'));
    });
  });

  group('afuera -> adentro: reloj nativo compartido', () {
    test('Dart consulta offerDisplayState y usa su deadline', () {
      final gate = body(home, 'Future<void> _openAutomaticDriverRequestPopup(',
          'void _handOffAutomaticPopupToNativeCard()');
      expect(gate, contains('offerDisplayState(id)'));
      expect(gate, contains('native.isOverAt('));
      expect(gate, contains('viewedRideRequestIds.add(id)'));
      expect(gate, contains('markRideRequestsViewed'));
      expect(gate, contains('nativeDeadline: native?.deadline'));
      expect(home, contains('nativeDeadline.isBefore(popupDeadline)'));
    });

    test('el plugin lee shown:<id> y la marca de descarte', () {
      expect(plugin, contains('"offerDisplayState"'));
      expect(plugin, contains('"shown:\$offerId"'));
      expect(plugin, contains('"user:\$offerId"'));
      expect(plugin, contains('deadlineMillis'));
    });

    test('ocultar la tarjeta al entrar no cuenta como descarte', () {
      final hide = body(service, 'private fun hide() {', 'private fun refuse(');
      expect(hide, isNot(contains('rememberDismissal()')));
    });

    test('FloatingOfferDisplayState.isOverAt', () {
      final now = DateTime.utc(2026, 12, 18, 12);
      expect(
        FloatingOfferDisplayState(deadline: now.add(const Duration(seconds: 11)))
            .isOverAt(now),
        isFalse,
      );
      expect(FloatingOfferDisplayState(deadline: now).isOverAt(now), isTrue);
      expect(const FloatingOfferDisplayState(dismissed: true).isOverAt(now), isTrue);
    });

    test('offerDisplayState parsea el canal y devuelve null si nunca se mostró', () async {
      const channel = MethodChannel('express/floating_offers');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      Object? reply;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method != 'offerDisplayState') return null;
        expect((call.arguments as Map)['offerId'], 'o1');
        return reply;
      });
      final bridge = DriverFloatingOfferBridge(channel: channel);
      reply = <String, Object?>{'deadlineMillis': 0, 'dismissed': false};
      expect(await bridge.offerDisplayState('o1'), isNull);
      reply = <String, Object?>{'deadlineMillis': 1800000000000, 'dismissed': false};
      final state = await bridge.offerDisplayState('o1');
      expect(state!.deadline!.millisecondsSinceEpoch, 1800000000000);
      reply = <String, Object?>{'deadlineMillis': 0, 'dismissed': true};
      expect((await bridge.offerDisplayState('o1'))!.dismissed, isTrue);
      bridge.dispose();
      messenger.setMockMethodCallHandler(channel, null);
    });
  });

  group('adentro -> afuera: la tarjeta recibe el mismo deadline', () {
    test('al pausar la app entrega la ventana a la tarjeta', () {
      final paused = body(home, '} else if (state == AppLifecycleState.paused) {',
          'unawaited(_syncFloatingOffer());');
      expect(paused, contains('_handOffAutomaticPopupToNativeCard();'));
      final handoff = body(home, 'void _handOffAutomaticPopupToNativeCard()',
          'void _presentDriverRequestPopup(');
      expect(handoff, contains('_nativeHandoffDeadline = deadline;'));
      expect(handoff, contains('viewedRideRequestIds.remove(id);'));
      // Corta el sonido y el contador de adentro sin ocultar la tarjeta.
      expect(handoff, contains('invalidateNative: false'));
      expect(home, contains('card.withSharedDeadline(handoff)'));
    });

    test('el deadline viaja en show y la tarjeta lo respeta', () {
      final card = FloatingOfferCard(
        offerId: 'o1',
        service: FloatingOfferService.taxi,
        priceLabel: 'Bs 10',
        routeLabel: 'A → B',
        expiresAt: DateTime.utc(2026, 12, 18, 12, 1),
      ).withSharedDeadline(DateTime.utc(2026, 12, 18, 12, 0, 15));
      expect(card.toMap()['sharedDeadlineMillis'],
          DateTime.utc(2026, 12, 18, 12, 0, 15).millisecondsSinceEpoch);
      expect(plugin, contains('sharedDeadlineMillis'));
      expect(service, contains('EXTRA_SHARED_DEADLINE'));
      expect(service, contains('.putLong("shown:\$id", sharedDeadline)'));
    });

    test('al volver a primer plano se limpia el traspaso y se reabre la cola', () {
      final resumed = body(home, 'unawaited(_restoreNativeFloatingOfferOpen()\n          .catchError',
          '} else if (state == AppLifecycleState.paused) {');
      expect(resumed, contains('_nativeHandoffOfferId = null;'));
      expect(resumed, contains('_advanceDriverRequestQueue()'));
    });
  });

  group('✕ y deslizar: se quitan en ambos lados', () {
    test('la ventana de la app al cerrarse oculta la tarjeta de esa oferta', () {
      final close = body(home, 'void _closeDriverRequestPopup({',
          'Future<void> _advanceDriverRequestQueue()');
      expect(close, contains('_floatingOffers.invalidateOffer(closedPopupId)'));
    });

    test('la tarjeta ya vista en la app no vuelve a salir afuera', () {
      final first = body(home, 'FloatingOfferCard? _firstFloatingOfferCard()',
          '/// Centra al conductor');
      expect(first, contains('viewedRideRequestIds.contains'));
    });

    test('✕ y deslizar marcan vista; deslizar no rechaza precio fijo', () {
      final decline = body(home, 'void _declineFloatingOffer(',
          'void _onNotificationOfferFocus()');
      expect(decline, contains('viewedRideRequestIds.add(id)'));
      expect(decline, contains('markRideRequestsViewed(<String>[id])'));
      expect(decline, contains('!dismissOnly'));
      expect(decline, contains('declineFixedDispatch(id)'));
      expect(decline, contains('_floatingDismissHandledIds.add(id)'));
      expect(home, contains("intent.action == 'decline' || intent.action == 'dismiss'"));
    });

    test('Kotlin guarda ✕ y deslizar y Dart los consume', () {
      expect(service, contains('markUserDismissed()'));
      expect(service, contains('id, "decline"'));
      expect(service, contains('swiped, "dismiss"'));
      expect(plugin, contains('"consumeDismissed"'));
      expect(plugin, contains('rememberDismissedAction('));
      expect(plugin, contains('action == "decline" || action == "dismiss"'));
      final restore = body(home, 'Future<void> _restoreNativeFloatingOfferOpen()',
          'void _reportFloatingOfferBlock(');
      expect(restore, contains('consumeDismissed()'));
    });

    test('dismiss es una acción conocida y llega al foco', () {
      expect(driverFloatingKnownActions, contains('dismiss'));
      driverFloatingOfferFocus.value = null;
      driverFloatingOfferIntent.value = null;
      applyFloatingOfferAction('o9', 'dismiss', sequential: true, service: 'taxi');
      expect(driverFloatingOfferFocus.value, 'o9');
      expect(driverFloatingOfferIntent.value!.action, 'dismiss');
      expect(driverFloatingOfferIntent.value!.sequential, isTrue);
      driverFloatingOfferFocus.value = null;
      driverFloatingOfferIntent.value = null;
    });

    test('consumeDismissed parsea la lista y descarta basura', () async {
      const channel = MethodChannel('express/floating_offers');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method != 'consumeDismissed') return null;
        return <Object?>[
          <String, Object?>{
            'offerId': 'a', 'action': 'decline', 'sequential': true, 'service': 'taxi',
          },
          <String, Object?>{'offerId': 'b', 'action': 'dismiss'},
          <String, Object?>{'offerId': '', 'action': 'decline'},
          <String, Object?>{'offerId': 'c', 'action': 'open'},
        ];
      });
      final bridge = DriverFloatingOfferBridge(channel: channel);
      final list = await bridge.consumeDismissed();
      expect(list.map((e) => '${e.offerId}:${e.action}').toList(), ['a:decline', 'b:dismiss']);
      expect(list.first.sequential, isTrue);
      bridge.dispose();
      messenger.setMockMethodCallHandler(channel, null);
    });
  });

  group('seguimiento del pasajero: botones = acceso directo', () {
    test('el plugin lee trip_action al adjuntarse y en onNewIntent', () {
      expect(plugin, contains('ActivityAware'));
      expect(plugin, contains('PluginRegistry.NewIntentListener'));
      expect(plugin, contains('addOnNewIntentListener(this)'));
      expect(plugin, contains('override fun onNewIntent(intent: Intent)'));
      expect(plugin, contains('captureTripAction(binding.activity, binding.activity.intent)'));
      expect(plugin, contains('TripTrackingNotifier.EXTRA_TRIP_ACTION'));
      expect(plugin, contains('TripTrackingNotifier.EXTRA_TRIP_ID'));
      expect(plugin, contains('intent.removeExtra('));
      expect(plugin, contains('"consumeTripAction"'));
      expect(plugin, contains('"tripActionAvailable"'));
      expect(notifier, contains('const val EXTRA_TRIP_ACTION = "trip_action"'));
    });

    test('Dart despacha cada acción a la función existente del botón', () {
      final run = body(home, 'bool _runTripNotificationAction(', '  @override\n  void didChangeAppLifecycleState');
      expect(run, contains('activeId != item.tripId'));
      expect(run, contains('openTripContact('));
      expect(run, contains('ServiceChatPage('));
      expect(run, contains('shareExpressTrip('));
      expect(run, contains('raiseExpressTripEmergency('));
      expect(run, contains('acknowledgeDriverWaiting('));
      expect(run, contains('_ratePending(pending)'));
      expect(home, contains('unawaited(_consumeTripNotificationAction());'));
    });

    test('PassengerTripActionBridge consume valida acción y trip_id', () async {
      const channel = MethodChannel('express/trip_actions');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      Object? reply;
      messenger.setMockMethodCallHandler(channel, (call) async => reply);
      final bridge = PassengerTripActionBridge(channel: channel);
      reply = <String, Object?>{'action': 'share', 'tripId': 't1'};
      final ok = await bridge.consume();
      expect(ok!.action, 'share');
      expect(ok.tripId, 't1');
      reply = <String, Object?>{'action': 'hack', 'tripId': 't1'};
      expect(await bridge.consume(), isNull);
      reply = null;
      expect(await bridge.consume(), isNull);
      bridge.dispose();
      messenger.setMockMethodCallHandler(channel, null);
    });
  });
}
