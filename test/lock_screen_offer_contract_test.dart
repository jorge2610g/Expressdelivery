import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Contrato: una oferta que llega con el teléfono bloqueado o con la pantalla
/// apagada enciende la pantalla y deja ver la MISMA barra encima del bloqueo.
/// Aceptar, «+ Bs N» o abrir piden huella o PIN antes de guardar la acción.
void main() {
  const dir = 'android_overlay/kotlin/com/express/usuario1';
  late String lock;
  late String overlay;
  late String plugin;
  late String script;
  late String bridge;

  setUpAll(() {
    lock = File('$dir/LockOfferActivity.kt').readAsStringSync();
    overlay = File('$dir/FloatingOfferService.kt').readAsStringSync();
    plugin = File('$dir/FloatingOfferPlugin.kt').readAsStringSync();
    script = File('.github/scripts/apply_floating_overlay.py').readAsStringSync();
    bridge = File('lib/driver_floating_offers.dart').readAsStringSync();
  });

  test('the lock screen host turns the screen on and shows over the lock', () {
    expect(lock, contains('setShowWhenLocked(true)'));
    expect(lock, contains('setTurnScreenOn(true)'));
    expect(lock, contains('FLAG_KEEP_SCREEN_ON'));
    expect(script, contains('android:showWhenLocked="true"'));
    expect(script, contains('android:turnScreenOn="true"'));
    expect(script, contains("if 'LockOfferActivity' not in text:"));
    // Tarea propia: no toca la pila de MainActivity (singleInstance para ZEGO).
    expect(script, contains('android:taskAffinity="com.express.usuario1.lockoffer"'));
  });

  test('the host opens only for a drawn bar and only when the phone is locked or asleep', () {
    expect(overlay, contains('if (isLockedOrAsleep()) {'));
    expect(overlay, contains('power?.isInteractive == false || keyguard?.isKeyguardLocked == true'));
    // Se lanza después de añadir la ventana: nunca un fondo sin barra.
    final shown = overlay.indexOf('FloatingOfferPlugin.completeShow(id, true)');
    final launched = overlay.indexOf('LockOfferActivity.launch(');
    expect(shown, greaterThan(0));
    expect(launched, greaterThan(shown));
    expect(lock, contains('FloatingOfferService.drawnOfferId != id'));
    expect(overlay, contains('LockOfferActivity.finishFor(this, offerId)'));
  });

  test('the same card moves inside the lock screen and returns to its window', () {
    // Android oculta las ventanas sobre otras apps con el teléfono bloqueado (visto en
    // la 206: fondo sin tarjeta). La actividad recibe la vista del servicio.
    expect(lock, contains('FloatingOfferService.attachTo(id, root)'));
    expect(lock, contains('FloatingOfferService.detachFrom(it, root)'));
    expect(overlay, contains('windowManager?.removeViewImmediate(view)'));
    expect(overlay, contains('host.addView('));
  });

  test('accept, counter and open wait for the driver to unlock', () {
    expect(overlay, contains('LockOfferActivity.deferUntilUnlocked(id) { act(action, stepIndex) }'));
    expect(overlay, contains('LockOfferActivity.deferUntilUnlocked(id) { openNow() }'));
    expect(lock, contains('requestDismissKeyguard('));
    expect(lock, contains('override fun onDismissSucceeded()'));
    // Cancelar el desbloqueo no guarda nada: no hay onDismissCancelled que acepte.
    expect(lock, isNot(contains('onDismissCancelled')));
    // El fondo tampoco habla con el servidor.
    for (final forbidden in ['HttpURLConnection', 'supabase', 'okhttp', 'URL(']) {
      expect(lock, isNot(contains(forbidden)), reason: forbidden);
    }
  });

  test('the full screen notification is silent but not group-silenced', () {
    expect(lock, contains('.setFullScreenIntent(pending, true)'));
    expect(lock, contains('setSound(null, null)'));
    expect(lock, contains('NotificationManager.IMPORTANCE_HIGH'));
    // setSilent agrupa el aviso y Android deja de lanzar la pantalla completa.
    expect(lock, isNot(contains('.setSilent(')));
  });

  test('drivers can check and open the Android 14 lock screen permission', () {
    expect(lock, contains('canUseFullScreenIntent()'));
    expect(plugin, contains('"canShowOnLockScreen"'));
    expect(plugin, contains('Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT'));
    expect(bridge, contains("invokeMethod<bool>('canShowOnLockScreen')"));
    expect(bridge, contains("invokeMethod<void>('openLockScreenSettings')"));
  });
}
