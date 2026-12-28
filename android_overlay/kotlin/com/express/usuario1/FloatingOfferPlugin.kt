package com.express.usuario1

import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.util.concurrent.ConcurrentHashMap

/**
 * Canal «express/floating_offers». Expone el permiso oficial de superposición
 * y arranca/detiene la tarjeta. Las acciones del conductor vuelven a Dart.
 */
class FloatingOfferPlugin : FlutterPlugin, MethodChannel.MethodCallHandler,
    ActivityAware, PluginRegistry.NewIntentListener {
    private var channel: MethodChannel? = null
    // Canal aparte para los botones de la notificación de seguimiento del pasajero,
    // así no compite con el manejador del canal de ofertas del conductor.
    private var tripChannel: MethodChannel? = null
    // Aviso de llamada entrante: «Contestar» o tocar abre la app.
    private var callChannel: MethodChannel? = null
    private var context: Context? = null
    private var activityBinding: ActivityPluginBinding? = null

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        context = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
        tripChannel = MethodChannel(binding.binaryMessenger, TRIP_CHANNEL).also { trip ->
            trip.setMethodCallHandler { call, result ->
                val ctx = context
                if (call.method == "consumeTripAction" && ctx != null) {
                    // Lectura única de la acción tocada en la notificación de seguimiento.
                    // Dart debe comprobar que trip_id es el viaje del pasajero antes de ejecutar nada.
                    val prefs = ctx.getSharedPreferences(TRIP_ACTION_PREFS, Context.MODE_PRIVATE)
                    val action = prefs.getString("action", null)
                    val tripId = prefs.getString("tripId", null)
                    val at = prefs.getLong("atMillis", 0L)
                    prefs.edit().clear().apply()
                    val age = System.currentTimeMillis() - at
                    if (action.isNullOrBlank() || tripId.isNullOrBlank() ||
                        age !in 0L..TRIP_ACTION_MAX_AGE_MS
                    ) {
                        result.success(null)
                    } else {
                        val map = HashMap<String, Any?>()
                        map["action"] = action
                        map["tripId"] = tripId
                        result.success(map)
                    }
                } else {
                    result.notImplemented()
                }
            }
        }
        callChannel = MethodChannel(binding.binaryMessenger, CallNotifier.CHANNEL).also { calls ->
            calls.setMethodCallHandler { call, result ->
                val ctx = context
                if (ctx == null) return@setMethodCallHandler result.success(null)
                val callId = call.argument<String>("callId")
                val maxSeconds = call.argument<Int>("maxSeconds") ?: 300
                when (call.method) {
                    "consumeCallAction" -> result.success(CallNotifier.consume(ctx))
                    // La pantalla de llamada ya está puesta: se ve sobre el bloqueo.
                    "callScreenShown" -> {
                        if (callId != null) CallNotifier.cancel(ctx, callId)
                        CallWindow.screenShown(maxSeconds)
                        // Con el teléfono bloqueado, la pantalla muestra la hora.
                        result.success(CallWindow.isLocked(ctx))
                    }
                    // Arranca o actualiza el aviso fijo (y el micrófono en segundo plano).
                    "callOngoing" -> result.success(
                        !callId.isNullOrBlank() && CallService.show(
                            ctx,
                            callId,
                            call.argument<String>("name").orEmpty(),
                            call.argument<String>("status").orEmpty(),
                            call.argument<Number>("connectedAtMillis")?.toLong() ?: 0L,
                            maxSeconds,
                        ),
                    )
                    // Colgada o fallida: nada queda encendido ni sobre el bloqueo.
                    "callEnded" -> {
                        CallService.stop(ctx)
                        CallWindow.release()
                        if (callId != null) CallNotifier.cancel(ctx, callId)
                        result.success(null)
                    }
                    "isDeviceLocked" -> result.success(CallWindow.isLocked(ctx))
                    else -> result.notImplemented()
                }
            }
        }
        active = this
        ExitReport.install(binding.applicationContext)
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        // Sin Flutter no hay llamada.
        CallService.stop(binding.applicationContext)
        CallWindow.release()
        channel?.setMethodCallHandler(null)
        channel = null
        tripChannel?.setMethodCallHandler(null)
        tripChannel = null
        callChannel?.setMethodCallHandler(null)
        callChannel = null
        context = null
        if (active === this) active = null
    }

    // Botones de la notificación de seguimiento del pasajero: llegan como extras
    // `trip_action` y `trip_id` del Intent de la Activity (arranque en frío o nuevo Intent).
    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        attachActivity(binding)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        detachActivity()
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        attachActivity(binding)
    }

    override fun onDetachedFromActivity() {
        detachActivity()
    }

    override fun onNewIntent(intent: Intent): Boolean {
        // false: otros oyentes de Intent siguen recibiéndolo.
        captureTripAction(activityBinding?.activity ?: context, intent)
        captureCallAction(activityBinding?.activity ?: context, intent)
        return false
    }

    private fun attachActivity(binding: ActivityPluginBinding) {
        activityBinding?.removeOnNewIntentListener(this)
        activityBinding = binding
        binding.addOnNewIntentListener(this)
        CallWindow.attach(binding.activity)
        captureTripAction(binding.activity, binding.activity.intent)
        captureCallAction(binding.activity, binding.activity.intent)
    }

    private fun captureCallAction(ctx: Context?, intent: Intent?) {
        if (ctx == null || intent == null) return
        val action = intent.getStringExtra(CallNotifier.EXTRA_CALL_ACTION)
        if (!CallNotifier.capture(ctx, intent)) return
        // Arranque en frío o nuevo Intent con «Contestar».
        if (action == "accept") CallWindow.answer()
        mainHandler.post { callChannel?.invokeMethod("callActionAvailable", null) }
    }

    private fun detachActivity() {
        activityBinding?.removeOnNewIntentListener(this)
        activityBinding = null
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val ctx = context ?: return result.success(false)
        when (call.method) {
            "hasPermission" -> result.success(
                Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(ctx)
            )
            "openPermissionSettings" -> {
                val intent = Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:" + ctx.packageName)
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                try {
                    ctx.startActivity(intent)
                    result.success(null)
                } catch (error: RuntimeException) {
                    result.success(false)
                }
            }
            // Android 14 o más: avisos de pantalla completa para ver la oferta con el
            // teléfono bloqueado. En versiones anteriores ya está permitido.
            "canShowOnLockScreen" -> result.success(LockOfferActivity.canUseFullScreen(ctx))
            "openLockScreenSettings" -> {
                val intent = when {
                    Build.VERSION.SDK_INT >= 34 -> Intent(
                        Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                        Uri.parse("package:" + ctx.packageName)
                    )
                    Build.VERSION.SDK_INT >= Build.VERSION_CODES.O ->
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, ctx.packageName)
                    else -> Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.parse("package:" + ctx.packageName)
                    )
                }.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                try {
                    ctx.startActivity(intent)
                    result.success(null)
                } catch (error: RuntimeException) {
                    result.success(false)
                }
            }
            "show" -> {
                val args = call.arguments as? Map<*, *> ?: return result.success(false)
                val intent = Intent(ctx, FloatingOfferService::class.java)
                    .setAction(FloatingOfferService.ACTION_SHOW)
                    .putExtra(FloatingOfferService.EXTRA_OFFER_ID, args["offerId"] as? String)
                    .putExtra(FloatingOfferService.EXTRA_SERVICE, args["service"] as? String)
                    .putExtra(FloatingOfferService.EXTRA_PRICE, args["priceLabel"] as? String)
                    .putExtra(FloatingOfferService.EXTRA_ROUTE, args["routeLabel"] as? String)
                    .putExtra(FloatingOfferService.EXTRA_PASSENGER_PHOTO, args["passengerPhotoUrl"] as? String)
                    .putExtra(FloatingOfferService.EXTRA_MERCHANT_LOGO, args["merchantLogoUrl"] as? String)
                    .putExtra(FloatingOfferService.EXTRA_PICKUP_LABEL, args["pickupLabel"] as? String)
                    .putExtra(FloatingOfferService.EXTRA_DESTINATION_LABEL, args["destinationLabel"] as? String)
                    .putExtra(FloatingOfferService.EXTRA_PASSENGER_CHIP, args["passengerChip"] as? String)
                    .putExtra(FloatingOfferService.EXTRA_DISPATCH_STYLE, args["dispatchStyle"] as? String)
                    .putExtra(FloatingOfferService.EXTRA_TRIP_LABEL, args["tripLabel"] as? String)
                    .putExtra(
                        FloatingOfferService.EXTRA_PICKUP_DISTANCE_LABEL,
                        args["pickupDistanceLabel"] as? String
                    )
                    .putExtra(FloatingOfferService.EXTRA_PAYMENT_LABEL, args["paymentLabel"] as? String)
                    .putExtra(FloatingOfferService.EXTRA_FARE_AMOUNT, args["fareAmount"] as? String)
                    .putExtra(
                        FloatingOfferService.EXTRA_COUNTER_LABELS,
                        ArrayList<String>(
                            (args["counterLabels"] as? List<*>)
                                ?.mapNotNull { it as? String }
                                ?: emptyList<String>()
                        )
                    )
                    .putExtra(
                        FloatingOfferService.EXTRA_COUNTER_TOTALS,
                        ArrayList<String>(
                            (args["counterTotals"] as? List<*>)
                                ?.mapNotNull { it as? String }
                                ?: emptyList<String>()
                        )
                    )
                    .putExtra(FloatingOfferService.EXTRA_PERSON_NAME, args["personName"] as? String)
                    .putExtra(FloatingOfferService.EXTRA_PERSON_SUB, args["personSub"] as? String)
                    .putExtra(
                        FloatingOfferService.EXTRA_PERSON_VERIFIED,
                        if (args["personVerified"] == true) "1" else "0"
                    )
                    .putExtra(FloatingOfferService.EXTRA_PRICE_CAPTION, args["priceCaption"] as? String)
                    .putExtra(FloatingOfferService.EXTRA_SERVICE_TAG, args["serviceTag"] as? String)
                    .putExtra(FloatingOfferService.EXTRA_NOTE, args["note"] as? String)
                    .putExtra(FloatingOfferService.EXTRA_ACCEPT_LABEL, args["acceptLabel"] as? String)
                    .putExtra(FloatingOfferService.EXTRA_ACTIONS, args["actions"] as? String)
                    .putExtra(
                        FloatingOfferService.EXTRA_DISPLAY_DURATION,
                        (args["displayDurationSeconds"] as? Number)?.toInt() ?: 30
                    )
                    .putExtra(
                        FloatingOfferService.EXTRA_SHARED_DEADLINE,
                        (args["sharedDeadlineMillis"] as? Number)?.toLong() ?: 0L
                    )
                    .putExtra(
                        FloatingOfferService.EXTRA_EXPIRES_AT,
                        (args["expiresAtMillis"] as? Number)?.toLong() ?: 0L
                    )
                val expiresAt = (args["expiresAtMillis"] as? Number)?.toLong() ?: 0L
                val offerId = args["offerId"] as? String
                if (offerId.isNullOrBlank() ||
                    (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                        !Settings.canDrawOverlays(ctx)) ||
                    expiresAt <= System.currentTimeMillis()) {
                    result.success(false)
                    return
                }
                // startService solo significa que el servicio arrancó. La barra
                // cuenta como mostrada únicamente cuando el servicio confirma que
                // la ventana quedó adherida (completeShow). Si no llega a tiempo,
                // se responde false y la notificación de respaldo se conserva.
                val previous = pendingShows.put(offerId, result)
                previous?.success(false)
                val timeout = Runnable {
                    if (pendingShows.remove(offerId, result)) result.success(false)
                }
                mainHandler.postDelayed(timeout, SHOW_CONFIRM_TIMEOUT_MS)
                try {
                    // Android may forbid background service starts. In that
                    // case the existing push notification remains the fallback.
                    if (ctx.startService(intent) == null) {
                        pendingShows.remove(offerId, result)
                        result.success(false)
                    }
                } catch (error: RuntimeException) {
                    pendingShows.remove(offerId, result)
                    result.success(false)
                }
            }
            "consumePendingOpen" -> {
                // A Flutter engine can be destroyed while Express is behind
                // another app. Return the user's last tap once when the new
                // authenticated driver screen is ready. The app MUST recheck
                // account/channel/offer expiry against the server.
                val prefs = ctx.getSharedPreferences(PENDING_OPEN_PREFS, Context.MODE_PRIVATE)
                val id = prefs.getString("offerId", null)
                val clickedAt = prefs.getLong("clickedAtMillis", 0L)
                prefs.edit().remove("offerId").remove("action").remove("stepIndex")
                    .remove("fareAmount").remove("clickedAtMillis").apply()
                val age = System.currentTimeMillis() - clickedAt
                result.success(if (!id.isNullOrBlank() && age in 0L..120000L) id else null)
            }
            "consumePendingAction" -> {
                // Como consumePendingOpen, pero con la acción elegida en la tarjeta
                // (open/accept/counter). Nunca lleva montos: solo stepIndex y el
                // precio que el conductor vio, para que Dart detecte cambios.
                val prefs = ctx.getSharedPreferences(PENDING_OPEN_PREFS, Context.MODE_PRIVATE)
                val id = prefs.getString("offerId", null)
                val action = prefs.getString("action", null) ?: "open"
                val stepIndex = prefs.getInt("stepIndex", -1)
                val fareAmount = prefs.getString("fareAmount", null)
                val clickedAt = prefs.getLong("clickedAtMillis", 0L)
                prefs.edit().remove("offerId").remove("action").remove("stepIndex")
                    .remove("fareAmount").remove("clickedAtMillis").apply()
                val age = System.currentTimeMillis() - clickedAt
                if (id.isNullOrBlank() || age !in 0L..120000L) {
                    result.success(null)
                } else {
                    val map = HashMap<String, Any?>()
                    map["offerId"] = id
                    map["action"] = action
                    map["stepIndex"] = if (stepIndex >= 0) stepIndex else null
                    map["fareAmount"] = fareAmount
                    result.success(map)
                }
            }
            "consumeDismissed" -> {
                // ✕ o deslizar en la tarjeta cuando el motor de Flutter no estaba vivo.
                // Lectura única; Dart la aplica de forma idempotente.
                val prefs = ctx.getSharedPreferences(DISMISS_PREFS, Context.MODE_PRIVATE)
                val raw = prefs.getStringSet("entries", null)?.toList() ?: emptyList<String>()
                prefs.edit().clear().apply()
                val now = System.currentTimeMillis()
                val list = ArrayList<Map<String, Any?>>()
                for (entry in raw) {
                    val parts = entry.split("|")
                    val at = parts.getOrNull(3)?.toLongOrNull() ?: continue
                    if (parts.size < 4 || now - at !in 0L..DISMISS_MAX_AGE_MS) continue
                    val map = HashMap<String, Any?>()
                    map["offerId"] = parts[0]
                    map["action"] = parts[1]
                    map["sequential"] = parts[2] == "1"
                    map["service"] = parts.getOrNull(4)?.takeIf { it.isNotBlank() }
                    list.add(map)
                }
                result.success(list)
            }
            "offerDisplayState" -> {
                // Reloj compartido: lo que le queda a la tarjeta nativa de ESTA oferta.
                // deadlineMillis = 0 si la tarjeta nunca se mostró.
                val offerId = call.argument<String>("offerId")
                if (offerId.isNullOrBlank()) {
                    result.success(null)
                } else {
                    val prefs = ctx.getSharedPreferences(
                        FloatingOfferService.DISMISSED_PREFS, Context.MODE_PRIVATE
                    )
                    val now = System.currentTimeMillis()
                    val map = HashMap<String, Any?>()
                    map["deadlineMillis"] = prefs.getLong("shown:$offerId", 0L)
                    map["dismissed"] = prefs.getLong("user:$offerId", 0L) > now
                    result.success(map)
                }
            }
            "bubbleShow" -> {
                // La burbuja es un acceso directo permanente en segundo plano, separado
                // de la tarjeta de ofertas. Sin permiso de superposición no se muestra.
                val canDraw = Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                    Settings.canDrawOverlays(ctx)
                if (!canDraw) {
                    result.success(false)
                    return
                }
                try {
                    ctx.startService(
                        Intent(ctx, DriverBubbleService::class.java)
                            .setAction(DriverBubbleService.ACTION_SHOW)
                    )
                    result.success(true)
                } catch (error: RuntimeException) {
                    result.success(false)
                }
            }
            "bubbleHide" -> {
                if (DriverBubbleService.active) {
                    try {
                        ctx.startService(
                            Intent(ctx, DriverBubbleService::class.java)
                                .setAction(DriverBubbleService.ACTION_HIDE)
                        )
                    } catch (error: RuntimeException) {
                        // Service already stopping; the bubble is gone either way.
                    }
                }
                result.success(null)
            }
            "openPaymentTab" -> result.success(
                PaymentTabActivity.open(
                    activityBinding?.activity ?: ctx,
                    call.argument<String>("url").orEmpty()
                )
            )
            "closePaymentTab" -> {
                PaymentTabActivity.close()
                result.success(null)
            }
            "takeLastExits" -> result.success(ExitReport.take(ctx))
            "activeOfferId" -> result.success(FloatingOfferService.drawnOfferId)
            "hideIfOfferId" -> {
                val offerId = call.argument<String>("offerId")
                result.success(
                    !offerId.isNullOrBlank() &&
                        FloatingOfferService.hideActiveIfOfferId(offerId)
                )
            }
            "cancelOfferNotifications" -> result.success(cancelRideOfferNotifications(ctx))
            "hide" -> {
                if (!FloatingOfferService.hideActive()) {
                    try {
                        ctx.startService(
                            Intent(ctx, FloatingOfferService::class.java)
                                .setAction(FloatingOfferService.ACTION_HIDE)
                        )
                    } catch (error: RuntimeException) {
                        // A stopped service has no visible card to remove.
                    }
                }
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    companion object {
        const val CHANNEL = "express/floating_offers"
        const val TRIP_CHANNEL = "express/trip_actions"
        // Canal y títulos que usa el servidor para los avisos de nueva solicitud.
        private const val RIDE_OFFER_CHANNEL = "express_urgent"
        private val OFFER_TITLES = setOf(
            "Nueva solicitud disponible",
            "Nueva solicitud de viaje",
            "Nuevo pedido de restaurante",
        )
        private const val PENDING_OPEN_PREFS = "express_floating_offer_open_v1"
        private const val SHOW_CONFIRM_TIMEOUT_MS = 3000L
        private const val TRIP_ACTION_PREFS = "express_trip_action_pending_v1"
        private const val TRIP_ACTION_MAX_AGE_MS = 5L * 60L * 1000L
        private const val DISMISS_PREFS = "express_floating_offer_dismissed_pending_v1"
        private const val DISMISS_MAX_AGE_MS = 10L * 60L * 1000L

        @Volatile
        private var active: FloatingOfferPlugin? = null

        // Respuestas de "show" esperando que el servicio confirme la ventana.
        private val pendingShows = ConcurrentHashMap<String, MethodChannel.Result>()
        private val mainHandler = Handler(Looper.getMainLooper())

        /** Llamado por FloatingOfferService tras addView (true) o cualquier rechazo (false). */
        fun completeShow(offerId: String, shown: Boolean) {
            val result = pendingShows.remove(offerId) ?: return
            mainHandler.post { result.success(shown) }
        }

        /** «Colgar» del aviso fijo de la llamada. */
        fun emitCallHangUp(callId: String) {
            mainHandler.post {
                active?.callChannel?.invokeMethod("hangUp", mapOf("callId" to callId))
            }
        }

        /** Eventos de la burbuja hacia Dart: "open_app" o "dismissed". */
        fun emitBubble(action: String) {
            active?.channel?.invokeMethod("bubbleEvent", mapOf("action" to action))
        }

        /**
         * Retira los avisos del sistema de nueva solicitud para que no tapen la
         * tarjeta. Solo toca avisos de este paquete, en el canal de urgencias y
         * con el título de oferta; el resto de avisos de Express no se modifica.
         * Devuelve cuántos avisos retiró.
         */
        fun cancelRideOfferNotifications(ctx: Context): Int {
            val manager = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                ?: return 0
            var cancelled = 0
            for (active in manager.activeNotifications) {
                if (active.packageName != ctx.packageName) continue
                val notification = active.notification ?: continue
                if (notification.channelId != RIDE_OFFER_CHANNEL) continue
                val title = notification.extras?.getCharSequence(Notification.EXTRA_TITLE)?.toString()
                if (title !in OFFER_TITLES) continue
                manager.cancel(active.tag, active.id)
                cancelled++
            }
            return cancelled
        }

        /**
         * Guarda la acción de un botón de la notificación de seguimiento y avisa a
         * Dart si su motor vive (Dart la lee con consumeTripAction). Quita los extras
         * del Intent para que no se repitan al recrear la Activity.
         */
        fun captureTripAction(ctx: Context?, intent: Intent?): Boolean {
            if (ctx == null || intent == null) return false
            val action = intent.getStringExtra(TripTrackingNotifier.EXTRA_TRIP_ACTION)
            val tripId = intent.getStringExtra(TripTrackingNotifier.EXTRA_TRIP_ID)
            if (action.isNullOrBlank() && tripId.isNullOrBlank()) return false
            intent.removeExtra(TripTrackingNotifier.EXTRA_TRIP_ACTION)
            intent.removeExtra(TripTrackingNotifier.EXTRA_TRIP_ID)
            // Tocar el cuerpo de la notificación (sin acción) solo abre la app.
            if (action.isNullOrBlank() || tripId.isNullOrBlank()) return false
            ctx.getSharedPreferences(TRIP_ACTION_PREFS, Context.MODE_PRIVATE).edit()
                .putString("action", action)
                .putString("tripId", tripId)
                .putLong("atMillis", System.currentTimeMillis())
                .apply()
            mainHandler.post {
                active?.tripChannel?.invokeMethod("tripActionAvailable", null)
            }
            return true
        }

        // ✕ / deslizar: se guarda para que Dart lo aplique al volver aunque el motor
        // estuviera muerto cuando el conductor cerró la tarjeta.
        private fun rememberDismissedAction(
            context: Context,
            offerId: String,
            action: String,
            sequential: Boolean,
            service: String?,
        ) {
            val prefs = context.getSharedPreferences(DISMISS_PREFS, Context.MODE_PRIVATE)
            val now = System.currentTimeMillis()
            val entries = HashSet<String>()
            for (raw in prefs.getStringSet("entries", null) ?: emptySet<String>()) {
                val parts = raw.split("|")
                val at = parts.getOrNull(3)?.toLongOrNull() ?: continue
                if (parts[0] != offerId && now - at in 0L..DISMISS_MAX_AGE_MS) entries.add(raw)
            }
            entries.add("$offerId|$action|${if (sequential) 1 else 0}|$now|${service ?: ""}")
            prefs.edit().putStringSet("entries", entries).apply()
        }

        /**
         * El conductor tocó la tarjeta. «open», «accept» y «counter» se guardan
         * (y la app se abre); «decline» y «dismiss» (✕ y deslizar) se guardan en una
         * lista aparte y además se avisan si el motor de Flutter vive.
         * Nunca viaja un monto: solo [stepIndex] (0..2) y el precio mostrado.
         */
        fun emitAction(
            context: Context,
            offerId: String,
            action: String,
            stepIndex: Int = -1,
            fareAmount: String? = null,
            sequential: Boolean = false,
            service: String? = null,
        ) {
            if (action == "open" || action == "accept" || action == "counter") {
                // Save the user's explicit tap before launching the Activity;
                // MethodChannel delivery alone is lost after a cold start.
                val edit = context.getSharedPreferences(PENDING_OPEN_PREFS, Context.MODE_PRIVATE)
                    .edit()
                    .putString("offerId", offerId)
                    .putString("action", action)
                    .putInt("stepIndex", stepIndex)
                    .putLong("clickedAtMillis", System.currentTimeMillis())
                if (fareAmount != null) edit.putString("fareAmount", fareAmount)
                else edit.remove("fareAmount")
                edit.apply()
                // The main Activity reads this once after its Flutter driver
                // screen is ready. Avoid racing an in-memory callback against
                // Activity startup or opening the same offer twice.
                return
            }
            if (action == "decline" || action == "dismiss") {
                rememberDismissedAction(context, offerId, action, sequential, service)
            }
            active?.channel?.invokeMethod(
                "action",
                mapOf(
                    "offerId" to offerId,
                    "action" to action,
                    "sequential" to sequential,
                    "service" to service,
                )
            )
        }
    }
}
