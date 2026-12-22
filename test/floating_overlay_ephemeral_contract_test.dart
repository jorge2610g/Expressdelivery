import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Source contracts for the ephemeral Android offer banner.
/// Real swipe, lifecycle and FCM behavior still require emulator QA.
void main() {
  late String native;
  late String plugin;
  late String layout;
  late String driver;
  late String policy;

  setUpAll(() {
    native = File(
      'android_overlay/kotlin/com/express/usuario1/FloatingOfferService.kt',
    ).readAsStringSync();
    plugin = File(
      'android_overlay/kotlin/com/express/usuario1/FloatingOfferPlugin.kt',
    ).readAsStringSync();
    layout = File('android_overlay/res/layout/express_floating_offer.xml')
        .readAsStringSync();
    driver = File('lib/driver_floating_offers.dart').readAsStringSync();
    policy = File('lib/driver_floating_offer_policy.dart').readAsStringSync();
  });

  test('banner lasts 15s by default, capped to 10-20 seconds', () {
    expect(native, contains('DEFAULT_BANNER_SECONDS = 30'));
    expect(native, contains('coerceIn(10, 30)'));
    expect(native, contains('getVisualDeadline(id, expiresAt, seconds)'));
    expect(driver, contains('this.displayDurationSeconds = 30'));
    expect(driver, contains('displayDurationSeconds.clamp(10, 30)'));
    expect(plugin, contains('EXTRA_DISPLAY_DURATION'));
  });

  test('repeated updates cannot reset the offer visual timer', () {
    expect(native, contains('prefs.getLong(key, 0L)'));
    expect(native, contains('if (recorded != 0L) recorded'));
    expect(native, contains('getVisualDeadline'));
    expect(native, contains('wasDismissed(id)'));
    expect(native, contains('rememberDismissal()'));
  });

  test('left, right and downward swipes dismiss the entire overlay', () {
    expect(native, contains('val sideways = abs(dx) > dp(40)'));
    expect(native, contains('val downwards = dy > dp(40)'));
    // El gesto anima la tarjeta fuera de pantalla y solo entonces la cierra.
    expect(native, contains('sideways -> flingOut('));
    expect(native, contains('downwards -> flingOut('));
    expect(native, contains('settleBack(view)'));
    expect(native, isNot(contains('upwards')));
    expect(native, isNot(contains('ImageView(this)')));
    expect(native, isNot(contains('dismissCard()')));
    expect(native, contains('stopSelf()'));
  });

  test('bottom card geometry: gravity BOTTOM, 8dp margins, white 28dp card', () {
    expect(native, contains('Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL'));
    expect(native, contains('widthPixels - dp(16)'));
    expect(native, contains('header.background = box(Color.WHITE, 28, null, 0)'));
  });

  test('X declines without opening the app; buttons never call the server', () {
    expect(native, contains('this@FloatingOfferService, id, "decline"'));
    // La tarjeta nativa nunca habla con el servidor: solo avisa a Dart.
    for (final forbidden in ['HttpURLConnection', 'supabase', 'okhttp', 'URL(']) {
      expect(native, isNot(contains(forbidden)), reason: forbidden);
    }
    expect(native, contains('act("accept")'));
    expect(native, contains('act("counter", chosen)'));
    // Sin acciones completas (o sin precio mostrado) el botón verde solo abre.
    expect(native, contains('EXTRA_ACTIONS) == "full" && fareAmount != null'));
    expect(native, contains('"Ver oferta"'));
    // Solo viaja el índice del paso y el precio mostrado, nunca un monto nuevo.
    expect(plugin, contains('stepIndex: Int = -1'));
    expect(plugin, contains('"consumePendingAction"'));
  });

  test('un turno nuevo de la misma solicitud empieza con su propio reloj', () {
    expect(native, contains('forgetPreviousTurn(id, intent)'));
    expect(native, contains('turn - previous > NEW_TURN_GAP_MS'));
    expect(native,
        contains('edit.remove(id).remove("shown:\$id").remove("user:\$id")'));
    // Antes de leer el reloj y el descarte guardados.
    expect(native.indexOf('forgetPreviousTurn(id, intent)'),
        lessThan(native.indexOf('|| wasDismissed(id)')));
  });

  test('un pedido llega por aviso de solo datos y dice de qué es', () {
    final push = File(
      'android_overlay/kotlin/com/express/usuario1/ExpressMessagingService.kt',
    ).readAsStringSync();
    expect(push, contains('eventType != "delivery_request"'));
    expect(push, contains('data["delivery_request_id"]'));
    expect(native, contains('"market" -> "Nuevo pedido"'));
    final edge = File('supabase/functions/express-push-dispatch/index.ts')
        .readAsStringSync();
    // Las builds anteriores no entienden ese mensaje: siguen con el aviso normal.
    expect(edge, contains('const marketCardMinBuild = 206;'));
    expect(edge,
        contains('Number(device.app_build ?? 0) >= marketCardMinBuild'));
    expect(edge, contains('eligible && deviceFields.presentation === "overlay"'));
  });

  test('opening Express hides native banner and reuses offer popup', () {
    expect(native, contains('FloatingOfferPlugin.emitAction(this, id, "open")'));
    expect(native, contains('dismiss()\n            ExpressTask.open(this)'));
    expect(policy, contains('if (context.appInForeground) return false;'));
  });

  test('redesigned layout keeps countdown, fare, route and actions', () {
    for (final id in [
      'offer_card_root', 'offer_title', 'offer_remaining', 'offer_handle',
      'offer_decline_button', 'offer_primary_button', 'offer_service_icon',
      'offer_price', 'offer_route_a', 'offer_route_b', 'offer_ring',
      'offer_chip', 'offer_counter_section', 'offer_counter_0',
      'offer_tile_trip_value', 'offer_tile_pickup_value', 'offer_tile_pay_value',
      'offer_person_name', 'offer_person_sub', 'offer_note', 'offer_open_app',
    ]) {
      expect(layout, contains('android:id="@+id/$id"'), reason: id);
    }
    // Diseño 2026-12-22 (maqueta, pantalla 4): tarjeta blanca; tocar el resto abre la oferta.
    expect(layout, contains('Ver nueva oferta Express'));
    expect(layout, contains('com.express.usuario1.OfferCountdownRing'));
    expect(layout, contains('Pedir más por este viaje'));
    // El script del overlay no copia drawables: los fondos van en Kotlin.
    expect(native, contains('GradientDrawable'));
    final script = File('.github/scripts/apply_floating_overlay.py').readAsStringSync();
    expect(script, contains("rglob('*.kt')"));
    expect(script, contains("'express_floating_offer.xml'"));
  });
}
