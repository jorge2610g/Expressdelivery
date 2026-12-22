package com.express.usuario1

import android.app.ActivityManager
import android.app.KeyguardManager
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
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
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.TextView
import kotlin.math.abs

/**
 * Tarjeta inferior de una oferta (viaje, envío o pedido) ya autorizada. Este componente
 * NUNCA llama al servidor: Aceptar, «+ Bs N» y ✕ solo avisan a Dart, que ejecuta
 * las mismas funciones del botón dentro de la app tras revalidar cuenta, canal,
 * vigencia y precio en el servidor. Tocar el resto de la tarjeta abre el detalle.
 * Permission is always user-controlled; no bypass of Android restricted settings.
 */
class FloatingOfferService : Service() {
    private var windowManager: WindowManager? = null
    private var card: View? = null
    private var cardParams: WindowManager.LayoutParams? = null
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
        forgetPreviousTurn(id, intent)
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
        // La letra sigue al tamaño del teléfono hasta 1,3: más grande, los botones no cabrían.
        val config = Configuration(resources.configuration)
        config.fontScale = config.fontScale.coerceAtMost(1.3f)
        val view = LayoutInflater.from(createConfigurationContext(config))
            .inflate(R.layout.express_floating_offer, null)
        val header = view.findViewById<View>(R.id.offer_card_root)
        // Blanca, esquinas de 28 dp: la misma tarjeta de la oferta dentro de la app. Se pinta
        // aquí porque el script del overlay no copia drawables.
        header.background = box(Color.WHITE, 28, null, 0)
        header.clipToOutline = true
        view.findViewById<View>(R.id.offer_handle).background =
            box(Color.rgb(209, 213, 219), 2, null, 0)

        fun extra(key: String): String? = intent.getStringExtra(key)?.trim()?.takeIf { it.isNotEmpty() }

        val service = intent.getStringExtra(EXTRA_SERVICE)
        val sequential = intent.getStringExtra(EXTRA_DISPATCH_STYLE) == "sequential"
        val market = service == "market"
        offerSequential = sequential
        offerService = service
        view.findViewById<TextView>(R.id.offer_title).text =
            when (service) {
                "taxi" -> "Nuevo viaje"
                "delivery" -> "Nuevo envío"
                "market" -> "Nuevo pedido"
                else -> "Nueva solicitud"
            }
        // Logo oficial de Express: se sabe de quién es la tarjeta sobre otra aplicación.
        view.findViewById<android.widget.ImageView>(R.id.offer_service_icon).apply {
            setImageResource(R.drawable.ic_express_notification_large)
            background = box(Color.WHITE, 8, null, 0)
            outlineProvider = android.view.ViewOutlineProvider.BACKGROUND
            clipToOutline = true
        }

        // Quién pide: pasajero con iniciales, o el local en un pedido (sin foto).
        val category = extra(EXTRA_SERVICE_TAG)
        val person = extra(EXTRA_PERSON_NAME)
        view.findViewById<TextView>(R.id.offer_person_name).text =
            person ?: category ?: if (market) "Local" else "Pasajero"
        view.findViewById<TextView>(R.id.offer_person_sub).apply {
            text = extra(EXTRA_PERSON_SUB) ?: extra(EXTRA_PASSENGER_CHIP) ?: ""
            visibility = if (text.isNullOrEmpty()) View.GONE else View.VISIBLE
        }
        val verified = intent.getStringExtra(EXTRA_PERSON_VERIFIED) == "1"
        view.findViewById<TextView>(R.id.offer_person_verified).apply {
            background = box(BLUE, 8, null, 0)
            visibility = if (verified) View.VISIBLE else View.GONE
        }
        view.findViewById<TextView>(R.id.offer_person_photo).apply {
            val initials = person?.split(" ")?.filter { it.isNotBlank() }?.take(2)
                ?.joinToString("") { it.take(1).uppercase() }
            text = initials ?: ""
            background = box(SOFT_BLUE, 22, null, 0)
            visibility =
                if (service == "taxi" && !initials.isNullOrEmpty()) View.VISIBLE else View.GONE
        }
        // Servicio: viaje «Mototaxi», pedido «Restaurante» o «Supermercado». Un envío ya
        // lo dice en el nombre.
        view.findViewById<TextView>(R.id.offer_chip).apply {
            text = category ?: ""
            background = box(SOFT_BLUE, 14, null, 0)
            visibility = if (category != null && person != null) View.VISIBLE else View.GONE
        }
        // Cupón, billetera, lluvia u hora: el mismo aviso de la oferta dentro de la app.
        view.findViewById<TextView>(R.id.offer_note).apply {
            val note = extra(EXTRA_NOTE)
            text = note ?: ""
            // Verde si habla de lo que cobra; azul para lluvia u hora programada.
            val money = note?.contains("billetera") == true
            background = box(if (money) Color.rgb(230, 246, 236) else SOFT_BLUE, 14, null, 0)
            setTextColor(if (money) Color.rgb(20, 82, 44) else DEEP_BLUE)
            visibility = if (note != null) View.VISIBLE else View.GONE
        }

        // Recorrido. Sin campos propios se parte «A → B» del texto de ruta antiguo.
        val routeParts = (intent.getStringExtra(EXTRA_ROUTE) ?: "").split(" → ", limit = 2)
        val pickupText = extra(EXTRA_PICKUP_LABEL)
            ?: routeParts.firstOrNull()?.takeIf { it.isNotBlank() }
            ?: "Toca para ver los detalles"
        val destinationText = extra(EXTRA_DESTINATION_LABEL)
            ?: routeParts.getOrNull(1)?.takeIf { it.isNotBlank() }
        view.findViewById<TextView>(R.id.offer_route_a_label).text =
            if (market) "Recoger en el local" else "Recogida"
        view.findViewById<TextView>(R.id.offer_route_b_label).text =
            if (service == "taxi") "Destino" else "Entrega"
        view.findViewById<TextView>(R.id.offer_route_a).text = pickupText
        view.findViewById<TextView>(R.id.offer_route_b).text = destinationText ?: ""
        view.findViewById<View>(R.id.offer_stop_b).visibility =
            if (destinationText == null) View.GONE else View.VISIBLE
        view.findViewById<View>(R.id.offer_dot_a).background = box(Color.WHITE, 5, BLUE, 3)
        view.findViewById<View>(R.id.offer_line).background =
            box(Color.rgb(169, 194, 240), 1, null, 0)
        view.findViewById<View>(R.id.offer_dot_b).background = box(DEEP_BLUE, 2, null, 0)

        // Tres casillas: A recoger · Viaje · Pago. «—» si falta el dato; sin ninguno, se ocultan.
        val tripText = extra(EXTRA_TRIP_LABEL)
        val pickupDistanceText = extra(EXTRA_PICKUP_DISTANCE_LABEL)
        val paymentText = extra(EXTRA_PAYMENT_LABEL)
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
        val counterTotals = intent.getStringArrayListExtra(EXTRA_COUNTER_TOTALS) ?: emptyList<String>()

        // El precio es el mismo texto que la oferta dentro de la app: azul si se puede
        // ofertar y verde si es fijo.
        val price = extra(EXTRA_PRICE)?.takeIf { it != "Precio no disponible" }
        val fixedPrice = sequential || market || (full && counterLabels.isEmpty())
        view.findViewById<TextView>(R.id.offer_price).apply {
            text = price ?: "—"
            setTextColor(if (fixedPrice) GREEN else BLUE)
        }
        view.findViewById<TextView>(R.id.offer_price_label).text = extra(EXTRA_PRICE_CAPTION)
            ?: when {
                market -> "Tarifa del pedido"
                service == "delivery" -> "Tarifa del envío"
                fixedPrice -> "Precio fijo"
                else -> "Ofrece"
            }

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

        val primary = view.findViewById<TextView>(R.id.offer_primary_button)
        primary.background = box(BLUE, 28, null, 0)
        val acceptText = extra(EXTRA_ACCEPT_LABEL)
            ?: if (price != null) "Aceptar · $price" else "Aceptar"

        // «Pedir más»: el primer toque elige el monto y el botón grande lo confirma, igual
        // que dentro de la app. Otro toque al mismo monto lo quita.
        val counterSection = view.findViewById<View>(R.id.offer_counter_section)
        val counterIds = intArrayOf(R.id.offer_counter_0, R.id.offer_counter_1, R.id.offer_counter_2)
        val showCounter = full && counterLabels.isNotEmpty()
        counterSection.visibility = if (showCounter) View.VISIBLE else View.GONE
        var chosen = -1
        fun paintActions() {
            for ((index, buttonId) in counterIds.withIndex()) {
                val button = view.findViewById<TextView>(buttonId)
                button.visibility = if (index < counterLabels.size) View.VISIBLE else View.GONE
                if (index >= counterLabels.size) continue
                val on = index == chosen
                button.text = counterLabels[index]
                button.isSelected = on
                button.setTextColor(if (on) BLUE else INK)
                button.background =
                    if (on) box(SOFT_BLUE, 22, BLUE, 2)
                    else box(Color.WHITE, 22, Color.rgb(209, 213, 219), 1)
            }
            primary.text = when {
                !full -> "Ver oferta"
                chosen >= 0 -> counterTotals.getOrNull(chosen)?.let { "Contraofertar · $it" }
                    ?: "Contraofertar ${counterLabels[chosen]}"
                else -> acceptText
            }
        }
        if (showCounter) {
            for ((index, buttonId) in counterIds.withIndex()) {
                view.findViewById<TextView>(buttonId).setOnClickListener {
                    chosen = if (chosen == index) -1 else index
                    paintActions()
                }
            }
        }
        paintActions()
        primary.setOnClickListener {
            when {
                !full -> openNow()
                chosen >= 0 -> act("counter", chosen)
                else -> act("accept")
            }
        }

        // ✕ rechaza: cierra la tarjeta y avisa a Dart (si la app sigue viva) sin abrirla.
        view.findViewById<View>(R.id.offer_decline_button).apply {
            background = box(Color.rgb(254, 242, 242), 28, null, 0)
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
        cardParams = params
        offerId = id
        // Confirmación real: la ventana quedó añadida, no solo el servicio arrancado.
        drawnOfferId = id
        // El sonido dura solo lo que le queda al reloj visual de ESTA tarjeta.
        startAlert(id, (visualExpiresAt - System.currentTimeMillis()).coerceIn(1000L, 30000L))
        // Solo aquí la barra existe de verdad: recién entonces Dart retira el
        // aviso local de respaldo. Antes de este punto la notificación sigue viva.
        FloatingOfferPlugin.completeShow(id, true)
        // Teléfono bloqueado o con la pantalla apagada: Android oculta esta ventana. Se
        // enciende la pantalla y la actividad de bloqueo se lleva esta misma tarjeta.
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
        ring.setTrackColor(Color.rgb(229, 231, 235))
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
                // Mismo aviso de prisa que en la app: rojo en precio fijo o en los últimos 5 s.
                ring.setColor(if (fixedPrice || seconds <= 5L) RED else BLUE)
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

    // Precio fijo uno a uno: la misma solicitud puede volver a este conductor en otra
    // vuelta. Un turno nuevo empieza con su propio reloj y sin el descarte anterior.
    private fun forgetPreviousTurn(id: String, intent: Intent) {
        if (intent.getStringExtra(EXTRA_DISPATCH_STYLE) != "sequential") return
        val turn = intent.getLongExtra(EXTRA_EXPIRES_AT, 0L)
        if (turn <= 0L) return
        val prefs = getSharedPreferences(DISMISSED_PREFS, Context.MODE_PRIVATE)
        val previous = prefs.getLong("turn:$id", 0L)
        val edit = prefs.edit().putLong("turn:$id", turn)
        if (previous != 0L && turn - previous > NEW_TURN_GAP_MS) {
            edit.remove(id).remove("shown:$id").remove("user:$id")
        }
        edit.apply()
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
        card?.let { view ->
            runCatching {
                (view.parent as? ViewGroup)?.removeView(view) ?: windowManager?.removeView(view)
            }
        }
        card = null
        cardParams = null
        // Sin barra no queda nada que mostrar sobre el bloqueo.
        LockOfferActivity.finishFor(this, offerId)
        offerId = null
        drawnOfferId = null
        serverExpiresAtMillis = 0L
    }

    // Android oculta las ventanas sobre otras apps mientras el teléfono está bloqueado:
    // la tarjeta se muda, con su reloj y sus botones, dentro de la actividad de bloqueo.
    private fun moveCardInto(host: FrameLayout): Boolean {
        val view = card ?: return false
        if (view.parent === host) return true
        val params = cardParams ?: return false
        val moved = runCatching {
            // Inmediato: la vista debe quedar sin ventana antes de tener otro padre.
            (view.parent as? ViewGroup)?.removeView(view) ?: windowManager?.removeViewImmediate(view)
            host.addView(
                view,
                FrameLayout.LayoutParams(
                    params.width,
                    FrameLayout.LayoutParams.WRAP_CONTENT,
                    Gravity.BOTTOM or Gravity.CENTER_HORIZONTAL,
                ).apply { bottomMargin = dp(8) },
            )
        }.isSuccess
        if (!moved) moveCardToWindow()
        return moved
    }

    // La actividad de bloqueo dejó de verse con la oferta vigente (desbloqueó y salió):
    // la tarjeta vuelve a su ventana sobre las demás apps.
    private fun moveCardToWindow() {
        val view = card ?: return
        val params = cardParams ?: return
        (view.parent as? ViewGroup)?.removeView(view)
        if (view.parent != null) return
        runCatching { windowManager?.addView(view, params) }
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

        /** Pone la tarjeta de [offerId] dentro de la pantalla de bloqueo. Hilo principal. */
        fun attachTo(offerId: String, host: FrameLayout): Boolean {
            val active = activeInstance ?: return false
            return active.offerId == offerId && active.moveCardInto(host)
        }

        /** La pantalla de bloqueo ya no se ve: la tarjeta vuelve a su ventana. */
        fun detachFrom(offerId: String, host: FrameLayout) {
            val active = activeInstance ?: return
            if (active.offerId == offerId && active.card?.parent === host) active.moveCardToWindow()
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

        // Paleta de Express (la misma de la oferta dentro de la app, en claro).
        private val INK = Color.rgb(17, 24, 39)
        private val PANEL = Color.rgb(241, 243, 246)
        private val BLUE = Color.rgb(11, 87, 208)
        private val DEEP_BLUE = Color.rgb(11, 62, 145)
        private val SOFT_BLUE = Color.rgb(230, 238, 252)
        private val GREEN = Color.rgb(15, 122, 55)
        private val RED = Color.rgb(217, 45, 32)
        private const val NEW_TURN_GAP_MS = 3000L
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
        const val EXTRA_COUNTER_TOTALS = "counterTotals"
        const val EXTRA_PERSON_NAME = "personName"
        const val EXTRA_PERSON_SUB = "personSub"
        const val EXTRA_PERSON_VERIFIED = "personVerified"
        const val EXTRA_PRICE_CAPTION = "priceCaption"
        const val EXTRA_SERVICE_TAG = "serviceTag"
        const val EXTRA_NOTE = "note"
        const val EXTRA_ACCEPT_LABEL = "acceptLabel"
        const val EXTRA_ACTIONS = "actions"
        const val EXTRA_EXPIRES_AT = "expiresAtMillis"
        const val EXTRA_SHARED_DEADLINE = "sharedDeadlineMillis"
        const val EXTRA_DISPLAY_DURATION = "displayDurationSeconds"
    }
}
