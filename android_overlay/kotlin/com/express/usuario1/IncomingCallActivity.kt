package com.express.usuario1

import android.Manifest
import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.graphics.drawable.LayerDrawable
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.TextClock
import android.widget.TextView
import java.lang.ref.WeakReference

/**
 * Llamada entrante a pantalla completa, también con el teléfono bloqueado.
 *
 * Es nativa (sin Flutter): sale al instante y el contenido de la app nunca se ve sobre el
 * bloqueo. Copia la fase entrante de `ExpressCallPage`. El tono lo pone el aviso.
 * «Contestar» abre Express sin pedir desbloquear; la primera vez, sin permiso de micrófono,
 * pide desbloquear para que Express pueda preguntarlo. «Rechazar» usa [CallDeclineReceiver].
 */
class IncomingCallActivity : Activity() {
    private var callId: String? = null
    private var answered = false
    // «Contestar» del aviso: se atiende cuando la pantalla ya está a la vista.
    private var acceptPending = false
    private val handler = Handler(Looper.getMainLooper())
    private val close = Runnable { closeScreen() }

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
        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        bind(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        bind(intent)
    }

    private fun bind(intent: Intent?) {
        val id = intent?.getStringExtra(EXTRA_ID)
        val until = intent?.getLongExtra(EXTRA_UNTIL, 0L) ?: 0L
        val remaining = until - System.currentTimeMillis()
        if (id.isNullOrBlank() || remaining <= 0L) return closeScreen()
        callId = id
        answered = false
        current = WeakReference(this)
        handler.removeCallbacks(close)
        handler.postDelayed(close, remaining)
        setContentView(buildContent(intent?.getStringExtra(EXTRA_NAME).orEmpty()))
        acceptPending = intent?.getStringExtra(EXTRA_ACTION) == "accept"
    }

    // Antes de estar a la vista, Android no deja pedir el desbloqueo.
    override fun onPostResume() {
        super.onPostResume()
        if (!acceptPending) return
        acceptPending = false
        window.decorView.post { answer() }
    }

    private fun answer() {
        val id = callId ?: return
        if (answered) return
        val keyguard = getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            keyguard?.isKeyguardLocked == true &&
            checkSelfPermission(Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED
        ) {
            // Si cancela, la pantalla sigue (y el tono) hasta que venza.
            keyguard.requestDismissKeyguard(
                this,
                object : KeyguardManager.KeyguardDismissCallback() {
                    override fun onDismissSucceeded() {
                        if (!isFinishing && callId == id) openExpress(id)
                    }
                },
            )
            return
        }
        openExpress(id)
    }

    private fun openExpress(id: String) {
        if (answered) return
        answered = true
        CallNotifier.cancel(this, id)
        // La actividad de Express ya viva se prepara antes: su onNewIntent no llegaría
        // hasta desbloquear.
        CallWindow.answer()
        val launch = CallNotifier.openAppIntent(this, id, "accept") ?: return closeScreen()
        statusView?.text = "Conectando…"
        actionsView?.visibility = View.INVISIBLE
        runCatching { startActivity(launch) }.onFailure { closeScreen() }
        // Se cierra cuando Express la tapa (onStop) o, como respaldo, a los pocos segundos.
        handler.removeCallbacks(close)
        handler.postDelayed(close, 5000L)
    }

    private fun decline() {
        val id = callId ?: return
        sendBroadcast(
            Intent(this, CallDeclineReceiver::class.java).putExtra(CallNotifier.EXTRA_CALL_ID, id),
        )
        closeScreen()
    }

    override fun onStop() {
        super.onStop()
        if (answered) closeScreen()
    }

    // Atrás no cierra la llamada.
    @Deprecated("Deprecated in Java")
    override fun onBackPressed() = Unit

    override fun onDestroy() {
        handler.removeCallbacks(close)
        if (current?.get() === this) current = null
        super.onDestroy()
    }

    private fun closeScreen() {
        handler.removeCallbacks(close)
        if (current?.get() === this) current = null
        if (!isFinishing) finishAndRemoveTask()
    }

    private var statusView: TextView? = null
    private var actionsView: View? = null

    private fun dp(value: Int): Int = (resources.displayMetrics.density * value + 0.5f).toInt()

    private fun text(value: String, size: Float, color: Int, bold: Boolean = false) =
        TextView(this).apply {
            text = value
            setTextColor(color)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, size)
            gravity = Gravity.CENTER_HORIZONTAL
            if (bold) typeface = Typeface.DEFAULT_BOLD
        }

    private fun circle(color: Int) = GradientDrawable().apply {
        shape = GradientDrawable.OVAL
        setColor(color)
    }

    private fun action(icon: Int, label: String, color: Int, onTap: () -> Unit) =
        LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            contentDescription = label
            isClickable = true
            setOnClickListener { onTap() }
            addView(
                ImageView(context).apply {
                    setImageResource(icon)
                    scaleType = ImageView.ScaleType.CENTER
                    background = circle(color)
                },
                LinearLayout.LayoutParams(dp(72), dp(72)),
            )
            addView(text(label, 14f, Color.WHITE, true).apply { setPadding(0, dp(10), 0, 0) })
        }

    private fun buildContent(name: String): View {
        val shown = name.trim().ifEmpty { "Express" }
        val top = Color.rgb(15, 26, 51)
        val bottom = Color.rgb(10, 16, 32)
        @Suppress("DEPRECATION")
        run {
            window.statusBarColor = top
            window.navigationBarColor = bottom
        }
        val spacer = { View(this) }
        val grow = { LinearLayout.LayoutParams(1, 0, 1f) }
        return LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            background = GradientDrawable(
                GradientDrawable.Orientation.TOP_BOTTOM,
                intArrayOf(top, bottom),
            )
            setOnApplyWindowInsetsListener { view, insets ->
                @Suppress("DEPRECATION")
                view.setPadding(
                    dp(24),
                    dp(28) + insets.systemWindowInsetTop,
                    dp(24),
                    dp(40) + insets.systemWindowInsetBottom,
                )
                insets
            }
            setPadding(dp(24), dp(28), dp(24), dp(40))
            // Hora y fecha del teléfono, como en la maqueta.
            addView(TextClock(context).apply {
                setTextColor(Color.WHITE)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 64f)
                gravity = Gravity.CENTER_HORIZONTAL
            })
            addView(TextClock(context).apply {
                format12Hour = "EEEE, d 'de' MMMM"
                format24Hour = "EEEE, d 'de' MMMM"
                setTextColor(Color.rgb(207, 214, 226))
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 15f)
                gravity = Gravity.CENTER_HORIZONTAL
                setPadding(0, 0, 0, dp(28))
            })
            addView(
                text("EXPRESS · LLAMADA DE VOZ", 12f, Color.rgb(115, 136, 179), true)
                    .apply { letterSpacing = 0.16f },
            )
            addView(spacer(), grow())
            // Inicial con su halo, como en la pantalla de Flutter.
            addView(
                text(shown.take(1).uppercase(), 55f, Color.WHITE, true).apply {
                    gravity = Gravity.CENTER
                    background = LayerDrawable(
                        arrayOf(circle(Color.argb(41, 47, 107, 255)), circle(Color.rgb(35, 88, 224))),
                    ).apply { setLayerInset(1, dp(10), dp(10), dp(10), dp(10)) }
                },
                LinearLayout.LayoutParams(dp(152), dp(152)),
            )
            addView(
                text(shown, 26f, Color.WHITE, true).apply {
                    maxLines = 1
                    ellipsize = TextUtils.TruncateAt.END
                    setPadding(0, dp(18), 0, 0)
                },
            )
            addView(
                text("Te está llamando", 17f, Color.rgb(159, 179, 218)).also {
                    it.setPadding(0, dp(10), 0, 0)
                    statusView = it
                },
            )
            addView(spacer(), grow())
            val row = LinearLayout(context).apply {
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER
                addView(
                    action(R.drawable.express_call_end, "Rechazar", Color.rgb(220, 38, 38)) { decline() },
                )
                addView(spacer(), LinearLayout.LayoutParams(dp(40), 1))
                addView(
                    action(R.drawable.express_call_answer, "Contestar", Color.rgb(22, 163, 74)) { answer() },
                )
            }
            actionsView = row
            addView(row)
        }
    }

    companion object {
        private const val EXTRA_ID = "incomingCallId"
        private const val EXTRA_NAME = "incomingCallName"
        private const val EXTRA_UNTIL = "incomingCallUntilMillis"
        private const val EXTRA_ACTION = "incomingCallAction"

        @Volatile
        private var current: WeakReference<IncomingCallActivity>? = null

        fun intent(context: Context, callId: String, name: String, until: Long, action: String): Intent =
            Intent(context, IncomingCallActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                .putExtra(EXTRA_ID, callId)
                .putExtra(EXTRA_NAME, name)
                .putExtra(EXTRA_UNTIL, until)
                .putExtra(EXTRA_ACTION, action)

        /** `call_ended`, rechazo desde el aviso o atendida en Express. */
        fun finishFor(callId: String) {
            val host = current?.get() ?: return
            host.handler.post {
                // La que se está contestando se cierra sola cuando Express la tapa.
                if (host.callId == callId && !host.answered) host.closeScreen()
            }
        }
    }
}
