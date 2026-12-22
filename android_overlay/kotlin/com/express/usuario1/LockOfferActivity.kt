package com.express.usuario1

import android.app.Activity
import android.app.KeyguardManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.TypedValue
import android.view.Gravity
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextClock
import android.widget.TextView
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import java.lang.ref.WeakReference

/**
 * Fondo de pantalla bloqueada para una oferta que llega con el teléfono bloqueado
 * o con la pantalla apagada.
 *
 * La barra de [FloatingOfferService] es una ventana sobre otras apps: Android no la
 * muestra encima del bloqueo ni enciende la pantalla por ella. Esta actividad sí puede
 * (showWhenLocked + turnScreenOn): enciende la pantalla, tapa el bloqueo con un fondo
 * oscuro con la hora y recibe DENTRO la misma tarjeta del servicio
 * ([FloatingOfferService.attachTo]). No dibuja otra tarjeta ni llama al servidor.
 *
 * - Rechazar o deslizar funcionan sin desbloquear.
 * - Aceptar, «+ Bs N» o tocar la tarjeta piden antes huella o PIN
 *   ([deferUntilUnlocked]); solo después se guarda la acción y se abre Express.
 * - Se cierra cuando la barra se va (vence, se rechaza o el servidor la retira).
 *
 * Se abre de dos formas, por si Android bloquea una: arranque directo (permitido a
 * apps con el permiso de superposición) y un aviso de pantalla completa sin sonido
 * (la barra ya suena). En Android 14 o más, el aviso de pantalla completa necesita
 * que el conductor lo permita en Ajustes; sin ese permiso queda como aviso normal.
 */
class LockOfferActivity : Activity() {
    private var offerId: String? = null
    private lateinit var root: FrameLayout
    private val handler = Handler(Looper.getMainLooper())
    private val expire = Runnable { finishQuietly() }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        } else {
            @Suppress("DEPRECATION")
            window.addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
            )
        }
        // La pantalla sigue encendida mientras la oferta está a la vista.
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        root = buildContent()
        setContentView(root)
        bind(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        bind(intent)
        showCard()
    }

    override fun onStart() {
        super.onStart()
        showCard()
    }

    override fun onStop() {
        // Desbloqueó y salió con la oferta vigente: la tarjeta sigue sobre las demás apps.
        offerId?.let { FloatingOfferService.detachFrom(it, root) }
        super.onStop()
    }

    // Nunca un fondo sin tarjeta: si no se pudo poner, se cierra.
    private fun showCard() {
        val id = offerId ?: return
        if (!isFinishing && !FloatingOfferService.attachTo(id, root)) finishQuietly()
    }

    private fun bind(intent: Intent?) {
        val id = intent?.getStringExtra(EXTRA_OFFER_ID)?.takeIf { it.isNotBlank() }
        val until = intent?.getLongExtra(EXTRA_UNTIL, 0L) ?: 0L
        val now = System.currentTimeMillis()
        // La barra ya se fue (vencida, rechazada o retirada): no queda nada que mostrar.
        if (id == null || until <= now || FloatingOfferService.drawnOfferId != id) {
            if (id != null) cancelNotification(this, id)
            finishQuietly()
            return
        }
        offerId = id
        current = WeakReference(this)
        cancelNotification(this, id)
        handler.removeCallbacks(expire)
        // Respaldo por si el servicio muere sin avisar: nunca queda un fondo sin barra.
        handler.postDelayed(expire, (until - now) + 1500L)
    }

    private fun dp(value: Int): Int =
        (resources.displayMetrics.density * value + 0.5f).toInt()

    private fun buildContent(): FrameLayout {
        val root = FrameLayout(this).apply {
            setBackgroundColor(Color.rgb(11, 31, 69))
            // La tarjeta queda por encima de los botones o la barra de gestos de Android.
            setOnApplyWindowInsetsListener { view, insets ->
                @Suppress("DEPRECATION")
                view.setPadding(0, 0, 0, insets.systemWindowInsetBottom)
                insets
            }
        }
        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(24), dp(62), dp(24), 0)
        }
        column.addView(TextClock(this).apply {
            setTextColor(Color.WHITE)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 64f)
            gravity = Gravity.CENTER_HORIZONTAL
        })
        column.addView(TextClock(this).apply {
            format12Hour = "EEEE, d 'de' MMMM"
            format24Hour = "EEEE, d 'de' MMMM"
            setTextColor(Color.rgb(207, 214, 226))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            gravity = Gravity.CENTER_HORIZONTAL
        })
        column.addView(TextView(this).apply {
            text = "Nueva oferta de Express"
            setTextColor(Color.rgb(169, 194, 240))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
            typeface = android.graphics.Typeface.DEFAULT_BOLD
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(0, dp(14), 0, 0)
        })
        root.addView(
            column,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.WRAP_CONTENT,
                Gravity.TOP,
            ),
        )
        return root
    }

    override fun onBackPressed() {
        // Atrás = deslizar la barra: se descarta sin rechazar precio fijo.
        offerId?.let { FloatingOfferService.dismissActiveByUser(it) }
        handler.removeCallbacks(expire)
        super.onBackPressed()
    }

    override fun onDestroy() {
        handler.removeCallbacks(expire)
        if (current?.get() === this) current = null
        super.onDestroy()
    }

    private fun finishQuietly() {
        handler.removeCallbacks(expire)
        if (current?.get() === this) current = null
        // Con su tarea: si quedara en el sistema, «abrir Express» podría traerla de vuelta
        // y se cerraría al instante (visto en la 207).
        if (!isFinishing) finishAndRemoveTask()
    }

    companion object {
        private const val EXTRA_OFFER_ID = "lockOfferId"
        private const val EXTRA_UNTIL = "lockOfferUntilMillis"
        private const val CHANNEL_ID = "express_offer_lock"
        private const val LOCK_TAG_PREFIX = "express_offer_lock:"

        @Volatile
        private var current: WeakReference<LockOfferActivity>? = null

        /** Enciende la pantalla y deja la barra de [offerId] visible sobre el bloqueo. */
        fun launch(context: Context, offerId: String, untilMillis: Long, title: String?, body: String?) {
            val intent = Intent(context, LockOfferActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                .putExtra(EXTRA_OFFER_ID, offerId)
                .putExtra(EXTRA_UNTIL, untilMillis)
            postFullScreenNotification(context, offerId, untilMillis, title, body, intent)
            // Arranque directo: Android lo permite a apps con permiso de superposición.
            // Si lo bloquea, el aviso de pantalla completa abre la misma actividad.
            runCatching { context.startActivity(intent) }
        }

        /** La barra de [offerId] se fue: se cierra el fondo y su aviso. */
        fun finishFor(context: Context, offerId: String?) {
            if (offerId == null) return
            cancelNotification(context, offerId)
            val host = current?.get() ?: return
            if (host.offerId != offerId) return
            host.handler.post { host.finishQuietly() }
        }

        /**
         * Con el fondo de bloqueo activo para [offerId] y el teléfono bloqueado, pide
         * huella o PIN y devuelve true: [onUnlocked] corre solo si el conductor
         * desbloquea. Si cancela, la barra sigue a la vista para que vuelva a intentar
         * o rechace. Devuelve false si no hay nada que desbloquear (sigue normal).
         */
        fun deferUntilUnlocked(offerId: String, onUnlocked: () -> Unit): Boolean {
            val host = current?.get() ?: return false
            if (host.offerId != offerId || host.isFinishing) return false
            val keyguard = host.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
            if (keyguard == null || !keyguard.isKeyguardLocked ||
                Build.VERSION.SDK_INT < Build.VERSION_CODES.O
            ) {
                // Sin bloqueo (o Android sin esta función): se cierra el fondo y Express
                // se abre como siempre; Android pide desbloquear si hace falta.
                host.finishQuietly()
                return false
            }
            keyguard.requestDismissKeyguard(
                host,
                object : KeyguardManager.KeyguardDismissCallback() {
                    override fun onDismissSucceeded() {
                        // Express pasa al frente antes de cerrar el fondo: sin
                        // `current`, la acción sigue sin volver a pedir la huella.
                        if (current?.get() === host) current = null
                        onUnlocked()
                        host.finishQuietly()
                    }
                },
            )
            return true
        }

        private fun cancelNotification(context: Context, offerId: String) {
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            runCatching { manager.cancel(LOCK_TAG_PREFIX + offerId, 0) }
        }

        // Aviso de pantalla completa SIN sonido: la barra ya suena. No se usa setSilent:
        // Android no lanza la pantalla completa de un aviso silenciado por grupo.
        private fun postFullScreenNotification(
            context: Context,
            offerId: String,
            untilMillis: Long,
            title: String?,
            body: String?,
            intent: Intent,
        ) {
            if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) return
            val manager = context.getSystemService(NotificationManager::class.java) ?: return
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
                manager.getNotificationChannel(CHANNEL_ID) == null
            ) {
                manager.createNotificationChannel(
                    NotificationChannel(
                        CHANNEL_ID,
                        "Ofertas con el teléfono bloqueado",
                        NotificationManager.IMPORTANCE_HIGH,
                    ).apply {
                        description = "Enciende la pantalla y muestra la oferta sobre el bloqueo."
                        setSound(null, null)
                        enableVibration(false)
                        lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
                    },
                )
            }
            val pending = PendingIntent.getActivity(
                context,
                (LOCK_TAG_PREFIX + offerId).hashCode(),
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val remaining = (untilMillis - System.currentTimeMillis()).coerceAtLeast(1000L)
            val notification = NotificationCompat.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_stat_express)
                .setContentTitle(title ?: "Express")
                .setContentText(body ?: "Tienes una nueva solicitud cercana.")
                .setPriority(NotificationCompat.PRIORITY_MAX)
                .setCategory(NotificationCompat.CATEGORY_CALL)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setSound(null)
                .setVibrate(null)
                .setOnlyAlertOnce(true)
                .setAutoCancel(true)
                .setTimeoutAfter(remaining)
                .setContentIntent(pending)
                .setFullScreenIntent(pending, true)
                .build()
            runCatching { manager.notify(LOCK_TAG_PREFIX + offerId, 0, notification) }
        }

        /** Android 14 o más: si el conductor permitió los avisos de pantalla completa. */
        fun canUseFullScreen(context: Context): Boolean {
            if (Build.VERSION.SDK_INT < 34) return true
            val manager = context.getSystemService(NotificationManager::class.java) ?: return false
            return manager.canUseFullScreenIntent()
        }
    }
}
