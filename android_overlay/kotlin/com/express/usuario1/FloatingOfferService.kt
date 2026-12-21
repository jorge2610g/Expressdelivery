package com.express.usuario1

import android.app.ActivityManager
import android.app.KeyguardManager
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.Gravity
import android.view.LayoutInflater
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.TextView
import kotlin.math.abs

/**
 * Tarjeta inferior de una oferta Taxi/Envíos ya autorizada. Este componente
 * NUNCA llama al servidor: Aceptar, «+ Bs N» y ✕ solo avisan a Dart, que ejecuta
 * las mismas funciones del botón dentro de la app tras revalidar cuenta, canal,
 * vigencia y precio en el servidor. Tocar el resto de la tarjeta abre el detalle.
 * Permission is always user-controlled; no bypass of Android restricted settings.
 */
class FloatingOfferService : Service() {
    private var windowManager: WindowManager? = null
    private var card: View? = null
    private val handler = Handler(Looper.getMainLooper())
    private var ticker: Runnable? = null
    private var offerId: String? = null
    private var serverExpiresAtMillis: Long = 0L
    private var offerSequential: Boolean = false
    private var offerService: String? = null
    // Alerta sonora: una reproducción por oferta; se detiene al cerrar la tarjeta.
    private var alertPlayer: MediaPlayer? = null
    private var alertFocus: AudioFocusRequest? = null
    private var alertOfferId: String? = null
    private val alertStopper = Runnable { stopAlert() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        activeInstance = this
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_SHOW -> show(intent)
            ACTION_HIDE -> hide()
        }
        return START_NOT_STICKY
    }

    private fun dp(value: Int): Int =
        (resources.displayMetrics.density * value + 0.5f).toInt()

    // Fondo redondeado con borde opcional (sin drawables XML: el script no los copia).
    private fun box(fill: Int, radiusDp: Int, stroke: Int?, strokeDp: Int): GradientDrawable =
        GradientDrawable().apply {
            setColor(fill)
            cornerRadius = dp(radiusDp).toFloat()
            if (stroke != null && strokeDp > 0) setStroke(dp(strokeDp), stroke)
        }

    private fun show(intent: Intent) {
        val incoming = intent.getStringExtra(EXTRA_OFFER_ID)?.takeIf { it.isNotBlank() }
        // Misma oferta ya dibujada (reintento de FCM): la ventana actual sigue sin cambios.
        if (incoming != null && card != null && drawnOfferId == incoming) return
        removeCard()
        val id = incoming ?: run { stopSelf(); return }
        // Deadline compartido: si la ventana de la app ya llevaba un reloj, la tarjeta
        // lo usa tal cual (un solo contador) en vez de calcular otro con displaySeconds.
        val sharedDeadline = intent.getLongExtra(EXTRA_SHARED_DEADLINE, 0L)
        if (sharedDeadline > System.currentTimeMillis()) {
            getSharedPreferences(DISMISSED_PREFS, Context.MODE_PRIVATE).edit()
                .putLong("shown:$id", sharedDeadline)
                .apply()
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
            !Settings.canDrawOverlays(this)) {
            fallbackOrRefuse(intent, id)
            return
        }

        val expiresAt = intent.getLongExtra(EXTRA_EXPIRES_AT, 0L)
        val initialRemaining = expiresAt - System.currentTimeMillis()
        if (initialRemaining <= 0L || wasDismissed(id)) {
            refuse(id)
            return
        }
        val seconds = intent.getIntExtra(EXTRA_DISPLAY_DURATION, DEFAULT_BANNER_SECONDS)
            .coerceIn(10, 30)
        val visualExpiresAt = getVisualDeadline(id, expiresAt, seconds)
        if (visualExpiresAt <= System.currentTimeMillis()) {
            refuse(id)
            return
        }

        val wm = getSystemService(WINDOW_SERVICE) as WindowManager
        val view = LayoutInflater.from(this).inflate(R.layout.express_floating_offer, null)
        val header = view.findViewById<View>(R.id.offer_card_root)
        // Fondo #141A24, esquinas de 26 dp y borde blanco al 8 %. Se pinta aquí porque
        // el script del overlay no copia drawables.
        header.background = box(Color.rgb(20, 26, 36), 26, Color.argb(20, 255, 255, 255), 1)
        header.clipToOutline = true
        view.findViewById<View>(R.id.offer_handle).background =
            box(Color.argb(90, 148, 163, 184), 2, null, 0)

        val service = intent.getStringExtra(EXTRA_SERVICE)
        val sequential = intent.getStringExtra(EXTRA_DISPATCH_STYLE) == "sequential"
        offerSequential = sequential
        offerService = service
        view.findViewById<TextView>(R.id.offer_title).text =
            when {
                sequential -> "Viaje para ti"
                service == "taxi" -> "Nuevo viaje"
                service == "delivery" -> "Nuevo envío"
                else -> "Nueva solicitud"
            }
        // El precio es el mismo texto que la oferta dentro de la app.
        val price = intent.getStringExtra(EXTRA_PRICE)
            ?.takeIf { it.isNotBlank() && it != "Precio no disponible" }
        view.findViewById<TextView>(R.id.offer_price).text = price ?: "—"
        val priceColor = if (sequential) AMBER else BLUE
        view.findViewById<View>(R.id.offer_price_box).background =
            box(Color.TRANSPARENT, 14, priceColor, 2)
        // Logo oficial de Express en cuadro blanco redondeado.
        view.findViewById<android.widget.ImageView>(R.id.offer_service_icon).apply {
            setImageResource(R.drawable.ic_express_notification_large)
            background = box(Color.WHITE, 7, null, 0)
            outlineProvider = android.view.ViewOutlineProvider.BACKGROUND
            clipToOutline = true
        }
        // Chip «TAXI · ★ 4,9 MARÍA» (o «PRECIO FIJO · …» en ámbar). Sin texto, oculto.
        view.findViewById<TextView>(R.id.offer_chip).apply {
            val chip = intent.getStringExtra(EXTRA_PASSENGER_CHIP)?.trim()
            if (chip.isNullOrEmpty()) {
                visibility = View.GONE
            } else {
                text = chip
                setTextColor(if (sequential) AMBER else Color.rgb(147, 197, 253))
                background = box(Color.TRANSPARENT, 10, priceColor, 1)
                visibility = View.VISIBLE
            }
        }

        // Ruta A / B. Sin campos propios se parte «A → B» del texto de ruta antiguo.
        val routeParts = (intent.getStringExtra(EXTRA_ROUTE) ?: "").split(" → ", limit = 2)
        val pickupText = intent.getStringExtra(EXTRA_PICKUP_LABEL)?.takeIf { it.isNotBlank() }
            ?: routeParts.firstOrNull()?.takeIf { it.isNotBlank() }
            ?: "Toca para ver los detalles"
        val destinationText = intent.getStringExtra(EXTRA_DESTINATION_LABEL)
            ?.takeIf { it.isNotBlank() }
            ?: routeParts.getOrNull(1)?.takeIf { it.isNotBlank() }
        view.findViewById<View>(R.id.offer_route_box).background =
            box(PANEL, 16, null, 0)
        view.findViewById<TextView>(R.id.offer_route_a).text = "A · $pickupText"
        view.findViewById<TextView>(R.id.offer_route_b).apply {
            if (destinationText == null) {
                visibility = View.GONE
            } else {
                text = "B · $destinationText"
                visibility = View.VISIBLE
            }
        }

        // Tres casillas: VIAJE · A RECOGER · PAGO. «—» si falta el dato; si faltan las tres, fila oculta.
        val tripText = intent.getStringExtra(EXTRA_TRIP_LABEL)?.takeIf { it.isNotBlank() }
        val pickupDistanceText =
            intent.getStringExtra(EXTRA_PICKUP_DISTANCE_LABEL)?.takeIf { it.isNotBlank() }
        val paymentText = intent.getStringExtra(EXTRA_PAYMENT_LABEL)?.takeIf { it.isNotBlank() }
        view.findViewById<View>(R.id.offer_tiles).visibility =
            if (tripText == null && pickupDistanceText == null && paymentText == null)
                View.GONE else View.VISIBLE
        for (tile in intArrayOf(R.id.offer_tile_trip, R.id.offer_tile_pickup, R.id.offer_tile_pay)) {
            view.findViewById<View>(tile).background = box(PANEL, 14, null, 0)
        }
        view.findViewById<TextView>(R.id.offer_tile_trip_value).text = tripText ?: "—"
        view.findViewById<TextView>(R.id.offer_tile_pickup_value).text = pickupDistanceText ?: "—"
        view.findViewById<TextView>(R.id.offer_tile_pay_value).text = paymentText ?: "—"

        // Acciones desde la tarjeta solo si el emisor las marcó «full» y mandó el precio
        // mostrado (Dart lo compara con el precio fresco). Cualquier otro caso solo abre.
        val fareAmount = intent.getStringExtra(EXTRA_FARE_AMOUNT)?.takeIf { it.isNotBlank() }
        val full = intent.getStringExtra(EXTRA_ACTIONS) == "full" && fareAmount != null
        val counterLabels = intent.getStringArrayListExtra(EXTRA_COUNTER_LABELS)
            ?.filter { it.isNotBlank() }
            ?.take(3)
            ?: emptyList<String>()

        // The overlay only reports the tap. Dart revalidates and executes it.
        // Con el teléfono bloqueado se pide antes huella o PIN: la acción se guarda
        // solo si el conductor desbloquea, nunca a sus espaldas.
        fun act(action: String, stepIndex: Int = -1) {
            if (LockOfferActivity.deferUntilUnlocked(id) { act(action, stepIndex) }) {
                stopAlert()
                return
            }
            FloatingOfferPlugin.emitAction(
                this, id, action,
                stepIndex = stepIndex,
                fareAmount = if (action == "accept" || action == "counter") fareAmount else null,
            )
            // The native overlay must disappear as soon as Express opens.
            dismiss()
            openApp()
        }
        fun openNow() {
            if (LockOfferActivity.deferUntilUnlocked(id) { openNow() }) {
                stopAlert()
                return
            }
            FloatingOfferPlugin.emitAction(this, id, "open")
            // The native overlay must disappear as soon as Express opens.
            dismiss()
            openApp()
        }
        val openOffer = View.OnClickListener { openNow() }
        header.setOnClickListener(openOffer)

        val counterSection = view.findViewById<View>(R.id.offer_counter_section)
        val counterIds = intArrayOf(R.id.offer_counter_0, R.id.offer_counter_1, R.id.offer_counter_2)
        if (full && counterLabels.isNotEmpty()) {
            counterSection.visibility = View.VISIBLE
            for ((index, buttonId) in counterIds.withIndex()) {
                val button = view.findViewById<TextView>(buttonId)
                if (index >= counterLabels.size) {
                    button.visibility = View.GONE
                    continue
                }
                button.text = counterLabels[index]
                button.background = box(Color.TRANSPARENT, 14, Color.argb(60, 255, 255, 255), 1)
                button.setOnClickListener { act("counter", index) }
            }
        } else {
            counterSection.visibility = View.GONE
        }

        val primary = view.findViewById<TextView>(R.id.offer_primary_button)
        primary.background = box(Color.rgb(22, 163, 74), 18, null, 0)
        if (full) {
            primary.text = intent.getStringExtra(EXTRA_ACCEPT_LABEL)?.takeIf { it.isNotBlank() }
                ?: if (price != null) "ACEPTAR · $price" else "ACEPTAR"
            primary.setOnClickListener { act("accept") }
        } else {
            primary.text = "VER OFERTA"
            primary.setOnClickListener(openOffer)
        }

        // ✕ rechaza: cierra la tarjeta y avisa a Dart (si la app sigue viva) sin abrirla.
        view.findViewById<View>(R.id.offer_decline_button).apply {
            background = box(Color.argb(38, 180, 35, 24), 18, Color.rgb(180, 35, 24), 2)
            setOnClickListener {
                // Descarte explícito: Dart lo recuerda (aunque su motor esté muerto)
                // para que al volver la oferta NO salga como recién llegada.
                markUserDismissed()
                FloatingOfferPlugin.emitAction(
                    this@FloatingOfferService, id, "decline",
                    sequential = sequential, service = service,
                )
                dismiss()
            }
        }

        // Left, right or downward swipe dismisses the WHOLE overlay. Short taps
        // open the native Express task and its existing offer popup.
        var downX = 0f
        var downY = 0f
        var dragging = false
        header.setOnTouchListener { touched, event ->
            when (event.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    downX = event.rawX
                    downY = event.rawY
                    dragging = false
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = event.rawX - downX
                    val dy = event.rawY - downY
                    if (!dragging && (abs(dx) > dp(8) || abs(dy) > dp(8))) dragging = true
                    // Sigue el dedo en horizontal o hacia abajo, con desvanecimiento.
                    if (dragging && abs(dx) >= abs(dy)) {
                        view.translationX = dx
                        view.alpha = (1f - abs(dx) / (view.width * 1.2f)).coerceIn(0.4f, 1f)
                    } else if (dragging && dy > 0f) {
                        view.translationY = dy
                        view.alpha = (1f - dy / dp(220).toFloat()).coerceIn(0.4f, 1f)
                    }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    val dx = event.rawX - downX
                    val dy = event.rawY - downY
                    val sideways = abs(dx) > dp(40) && abs(dx) > abs(dy) * 0.7f
                    val downwards = dy > dp(40) && abs(dy) > abs(dx) * 0.7f
                    when {
                        sideways -> flingOut(
                            view,
                            if (dx > 0f) view.width.toFloat() else -view.width.toFloat(),
                            0f,
                        )
                        downwards -> flingOut(view, 0f, dp(260).toFloat())
                        else -> {
                            settleBack(view)
                            if (!dragging) touched.performClick()
                        }
                    }
                    true
                }
                MotionEvent.ACTION_CANCEL -> {
                    settleBack(view)
                    true
                }
                else -> true
            }
        }

        val type = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else
            @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE

        val flagsOverlay = WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
            WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL
        val width = resources.displayMetrics.widthPixels - dp(16)
        val params = WindowManager.LayoutParams(
            width.coerceAtLeast(dp(260)),
            WindowManager.LayoutParams.WRAP_CONTENT,
            type,
            flagsOverlay,
            PixelFormat.TRANSLUCENT,
        ).apply {
            // Tarjeta inferior: margen de 8 dp a los lados y abajo.
            gravity = Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL
            y = dp(8)
        }

        try {
            wm.addView(view, params)
        } catch (_: RuntimeException) {
            // Android may deny a window even when permission was granted.
            fallbackOrRefuse(intent, id)
            return
        }
        windowManager = wm
        card = view
        offerId = id
        // Confirmación real: la ventana quedó añadida, no solo el servicio arrancado.
        drawnOfferId = id
        // El sonido dura solo lo que le queda al reloj visual de ESTA tarjeta.
        startAlert(id, (visualExpiresAt - System.currentTimeMillis()).coerceIn(1000L, 30000L))
        // Solo aquí la barra existe de verdad: recién entonces Dart retira el
        // aviso local de respaldo. Antes de este punto la notificación sigue viva.
        FloatingOfferPlugin.completeShow(id, true)
        // Teléfono bloqueado o con la pantalla apagada: la barra no se vería. Se enciende
        // la pantalla y se tapa el bloqueo para que esta misma barra quede a la vista.
        if (isLockedOrAsleep()) {
            LockOfferActivity.launch(
                this, id, visualExpiresAt,
                intent.getStringExtra(EXTRA_FALLBACK_TITLE),
                intent.getStringExtra(EXTRA_FALLBACK_BODY),
            )
        }

        // Hasta 30 s visibles, pero nunca más allá de la vigencia real.
        // La cancelación/adjudicación requiere invalidación activa desde backend.
        serverExpiresAtMillis = expiresAt
        val remainingText = view.findViewById<TextView>(R.id.offer_remaining)
        val ring = view.findViewById<OfferCountdownRing>(R.id.offer_ring)
        val life = (visualExpiresAt - System.currentTimeMillis()).coerceAtLeast(1L)
        val update = object : Runnable {
            override fun run() {
                if (offerId != id) return
                val left = (visualExpiresAt - System.currentTimeMillis()).coerceAtLeast(0L)
                if (left <= 0L) {
                    dismiss()
                    return
                }
                val seconds = (left + 999L) / 1000L
                remainingText.text = "$seconds"
                ring.fraction = left.toFloat() / life.toFloat()
                DriverBubbleService.setOfferProgress(ring.fraction)
                handler.postDelayed(this, 250L)
            }
        }
        ticker = update
        handler.post(update)
    }

    private fun isLockedOrAsleep(): Boolean {
        val power = getSystemService(Context.POWER_SERVICE) as? PowerManager
        val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
        return power?.isInteractive == false || keyguard?.isKeyguardLocked == true
    }

    private fun openApp(): Boolean {
        // ZEGO requires singleInstance for full-screen incoming voice calls.
        // Do not start a second Flutter Activity/task from a Service while
        // the original map is already alive: that can leave a black Surface.
        // Move our own existing task to the foreground first.
        val activityManager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
        val restored = runCatching {
            val ownTask = activityManager.appTasks.firstOrNull { task ->
                val base = task.taskInfo.baseIntent
                base?.component?.packageName == packageName ||
                    base?.getPackage() == packageName
            }
            if (ownTask != null) {
                ownTask.moveToFront()
                true
            } else {
                false
            }
        }.getOrDefault(false)
        if (restored) return true

        // Cold start: the OS has no existing task to recover. Do not combine
        // NEW_TASK with REORDER_TO_FRONT / CLEAR_TOP against singleInstance.
        val launch = packageManager.getLaunchIntentForPackage(packageName)
            ?: return false
        launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return runCatching {
            startActivity(launch)
            true
        }.getOrDefault(false)
    }

    // Remember dismissals until the REAL offer expiry so the same offer
    // cannot reappear after a swipe, timeout, or return to Android Home.
    private fun wasDismissed(id: String): Boolean {
        val prefs = getSharedPreferences(DISMISSED_PREFS, Context.MODE_PRIVATE)
        val now = System.currentTimeMillis()
        val until = prefs.getLong(id, 0L)
        if (until > now) return true
        // If a former service was killed, keep the original visual deadline.
        val visualDeadline = prefs.getLong("shown:$id", 0L)
        if (visualDeadline != 0L && visualDeadline <= now) return true
        if (until != 0L) prefs.edit().remove(id).apply()
        return false
    }

    private fun getVisualDeadline(id: String, serverExpiresAt: Long, seconds: Int): Long {
        val prefs = getSharedPreferences(DISMISSED_PREFS, Context.MODE_PRIVATE)
        val key = "shown:$id"
        val recorded = prefs.getLong(key, 0L)
        // Do not extend a 30-second banner because another realtime update
        // changed the price or a new Android service instance was created.
        val deadline = if (recorded != 0L) recorded else {
            minOf(serverExpiresAt, System.currentTimeMillis() + seconds * 1000L)
                .also { prefs.edit().putLong(key, it).apply() }
        }
        return minOf(serverExpiresAt, deadline)
    }

    private fun rememberDismissal() {
        val id = offerId ?: return
        val now = System.currentTimeMillis()
        val prefs = getSharedPreferences(DISMISSED_PREFS, Context.MODE_PRIVATE)
        val edit = prefs.edit()
        // Purge expired IDs; keep local preferences bounded across many offers.
        for ((key, value) in prefs.all) {
            // Se conserva un margen: Dart consulta `shown:<id>` y `user:<id>` al volver.
            if (value is Long && value <= now - PURGE_GRACE_MS) edit.remove(key)
        }
        if (serverExpiresAtMillis > now) edit.putLong(id, serverExpiresAtMillis)
        edit.apply()
    }

    private fun dismiss() {
        stopAlert()
        rememberDismissal()
        hide()
    }

    // El conductor cerró la tarjeta con ✕ o deslizando. Se guarda hasta la vigencia
    // real de la oferta; la app lo lee con offerDisplayState y no la reabre.
    private fun markUserDismissed() {
        val id = offerId ?: return
        if (serverExpiresAtMillis <= System.currentTimeMillis()) return
        getSharedPreferences(DISMISSED_PREFS, Context.MODE_PRIVATE).edit()
            .putLong("user:$id", serverExpiresAtMillis)
            .apply()
    }

    // Una sola alerta por oferta. No suena en silencio/vibración ni con
    // "No molestar"; se corta al terminar el reloj visual o al cerrar la tarjeta.
    private fun startAlert(id: String, durationMillis: Long) {
        if (alertOfferId == id) return
        stopAlert()
        val audio = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        if (audio == null || audio.ringerMode != AudioManager.RINGER_MODE_NORMAL) return
        val notifications = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
        if (notifications != null &&
            notifications.currentInterruptionFilter != NotificationManager.INTERRUPTION_FILTER_ALL
        ) return
        // Mismos atributos que usa la app al sonar la oferta (video_player: contenido
        // de película, uso multimedia), para que se oiga igual que dentro de Express.
        val attrs = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_MEDIA)
            .setContentType(AudioAttributes.CONTENT_TYPE_MOVIE)
            .build()
        val player = buildAlertPlayer(attrs) ?: return
        alertOfferId = id
        // Baja la música/Bluetooth del conductor mientras suena y se la
        // devuelve al terminar (antes la dejaba cortada).
        if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
            val focus = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT_MAY_DUCK)
                .setAudioAttributes(attrs)
                .setWillPauseWhenDucked(false)
                .build()
            runCatching { audio.requestAudioFocus(focus) }
            alertFocus = focus
        }
        alertPlayer = player
        runCatching { player.start() }
        handler.postDelayed(alertStopper, minOf(durationMillis, 30_000L))
    }

    // Sonido de Express desde los assets de Flutter; si no se puede abrir, el tono
    // de notificación del sistema como respaldo. Devuelve un reproductor preparado.
    private fun buildAlertPlayer(attrs: AudioAttributes): MediaPlayer? {
        val own = MediaPlayer()
        try {
            own.setAudioAttributes(attrs)
            assets.openFd(ALERT_ASSET_PATH).use { afd ->
                own.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
            }
            own.isLooping = true
            own.prepare()
            return own
        } catch (_: Exception) {
            runCatching { own.release() }
        }
        val uri = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION) ?: return null
        val backup = MediaPlayer()
        return try {
            backup.setAudioAttributes(attrs)
            backup.setDataSource(this, uri)
            backup.isLooping = true
            backup.prepare()
            backup
        } catch (_: Exception) {
            runCatching { backup.release() }
            null
        }
    }

    private fun stopAlert() {
        handler.removeCallbacks(alertStopper)
        alertPlayer?.let { runCatching { it.stop() }; runCatching { it.release() } }
        alertPlayer = null
        alertFocus?.let { f ->
            if (android.os.Build.VERSION.SDK_INT >= android.os.Build.VERSION_CODES.O) {
                val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                runCatching { am?.abandonAudioFocusRequest(f) }
            }
        }
        alertFocus = null
        alertOfferId = null
    }

    // El gesto sigue al dedo; al soltar, sale de pantalla o vuelve a su sitio.
    private fun flingOut(target: View, toX: Float, toY: Float) {
        stopAlert()
        // Deslizar descarta: Dart la marca vista, pero NO rechaza precio fijo.
        val swiped = offerId
        if (swiped != null) {
            markUserDismissed()
            FloatingOfferPlugin.emitAction(
                this, swiped, "dismiss",
                sequential = offerSequential, service = offerService,
            )
        }
        target.animate().translationX(toX).translationY(toY).alpha(0f)
            .setDuration(160)
            .withEndAction { dismiss() }
            .start()
    }

    private fun settleBack(target: View) {
        target.animate().translationX(0f).translationY(0f).alpha(1f)
            .setDuration(150)
            .start()
    }

    private fun removeCard() {
        stopAlert()
        // La burbuja deja de mostrar el anillo cuando la barra se va.
        handler.post { DriverBubbleService.setOfferProgress(null) }
        ticker?.let { handler.removeCallbacks(it) }
        ticker = null
        card?.let { runCatching { windowManager?.removeView(it) } }
        card = null
        // Sin barra no queda nada que mostrar sobre el bloqueo.
        LockOfferActivity.finishFor(this, offerId)
        offerId = null
        drawnOfferId = null
        serverExpiresAtMillis = 0L
    }

    // Sin ventana dibujada, la oferta pasa al aviso de respaldo si el emisor lo pidió.
    private fun fallbackOrRefuse(intent: Intent, id: String) {
        val title = intent.getStringExtra(EXTRA_FALLBACK_TITLE)
        val body = intent.getStringExtra(EXTRA_FALLBACK_BODY)
        if (title != null || body != null) {
            ExpressMessagingService.postFallbackNotification(this, id, title, body)
        }
        refuse(id)
    }

    // hide() NO recuerda un descarte: entrar a la app oculta la tarjeta y al volver
    // a salir debe poder mostrarse otra vez con el mismo deadline. Los descartes
    // reales (✕, deslizar, vencer, tocar) pasan por dismiss().
    private fun hide() {
        removeCard()
        stopSelf()
    }

    // The window was never shown: report it so Dart keeps the push notification
    // as the fallback. Not a user dismissal, so the offer is not remembered.
    private fun refuse(id: String) {
        FloatingOfferPlugin.completeShow(id, false)
        stopSelf()
    }

    override fun onDestroy() {
        stopAlert()
        if (activeInstance === this) activeInstance = null
        removeCard()
        super.onDestroy()
    }

    companion object {
        @Volatile
        private var activeInstance: FloatingOfferService? = null

        /** Atrás en la pantalla bloqueada: igual que deslizar la barra. */
        fun dismissActiveByUser(offerId: String) {
            val active = activeInstance ?: return
            active.handler.post {
                if (active.offerId != offerId) return@post
                active.stopAlert()
                active.markUserDismissed()
                FloatingOfferPlugin.emitAction(
                    active, offerId, "dismiss",
                    sequential = active.offerSequential, service = active.offerService,
                )
                active.dismiss()
            }
        }

        fun hideActive(): Boolean {
            val active = activeInstance ?: return false
            active.handler.post { active.hide() }
            return true
        }

        /**
         * Realtime/consulta autorizada confirmó que ESTA solicitud ya no está
         * disponible. Nunca cerrar la barra de una solicitud distinta que haya
         * llegado mientras la comprobación anterior estaba en curso.
         */
        fun hideActiveIfOfferId(offerId: String): Boolean {
            val active = activeInstance ?: return false
            if (drawnOfferId != offerId) return false
            active.handler.post {
                if (active.offerId == offerId) {
                    // El servidor retiró la oferta: no debe reaparecer.
                    active.rememberDismissal()
                    active.hide()
                }
            }
            return true
        }

        private val PANEL = Color.rgb(28, 36, 49)
        private val BLUE = Color.rgb(59, 130, 246)
        private val AMBER = Color.rgb(245, 158, 11)
        private const val DEFAULT_BANNER_SECONDS = 30
        private const val PURGE_GRACE_MS = 10L * 60L * 1000L
        // Mismo sonido de Express que reproduce la app (assets/sounds/express_oferta.wav).
        private const val ALERT_ASSET_PATH = "flutter_assets/assets/sounds/express_oferta.wav"
        const val DISMISSED_PREFS = "express_floating_offer_dismissed_v1"
        const val ACTION_SHOW = "com.express.usuario1.floating_offer.SHOW"
        const val ACTION_HIDE = "com.express.usuario1.floating_offer.HIDE"
        const val EXTRA_FALLBACK_TITLE = "fallbackTitle"
        const val EXTRA_FALLBACK_BODY = "fallbackBody"

        /** Oferta cuya ventana está dibujada ahora mismo; null si no hay ventana. */
        @Volatile
        var drawnOfferId: String? = null

        const val EXTRA_OFFER_ID = "offerId"
        const val EXTRA_SERVICE = "service"
        const val EXTRA_PRICE = "priceLabel"
        const val EXTRA_ROUTE = "routeLabel"
        const val EXTRA_PASSENGER_PHOTO = "passengerPhotoUrl"
        const val EXTRA_PICKUP_LABEL = "pickupLabel"
        const val EXTRA_DESTINATION_LABEL = "destinationLabel"
        const val EXTRA_PASSENGER_CHIP = "passengerChip"
        const val EXTRA_DISPATCH_STYLE = "dispatchStyle"
        const val EXTRA_TRIP_LABEL = "tripLabel"
        const val EXTRA_PICKUP_DISTANCE_LABEL = "pickupDistanceLabel"
        const val EXTRA_PAYMENT_LABEL = "paymentLabel"
        const val EXTRA_FARE_AMOUNT = "fareAmount"
        const val EXTRA_COUNTER_LABELS = "counterLabels"
        const val EXTRA_ACCEPT_LABEL = "acceptLabel"
        const val EXTRA_ACTIONS = "actions"
        const val EXTRA_EXPIRES_AT = "expiresAtMillis"
        const val EXTRA_SHARED_DEADLINE = "sharedDeadlineMillis"
        const val EXTRA_DISPLAY_DURATION = "displayDurationSeconds"
    }
}
