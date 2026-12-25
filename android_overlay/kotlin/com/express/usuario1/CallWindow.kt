package com.express.usuario1

import android.app.Activity
import android.app.KeyguardManager
import android.content.Context
import android.graphics.Color
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.TypedValue
import android.view.Gravity
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.TextView
import java.lang.ref.WeakReference

/**
 * Express sobre el bloqueo solo mientras hay una llamada.
 *
 * MainActivity no lleva showWhenLocked en el manifiesto: se activa aquí y se quita siempre
 * al terminar. Mientras Flutter no pintó la pantalla de llamada, con el teléfono bloqueado
 * una cubierta nativa tapa la app: nunca queda el resto de Express visible sobre el bloqueo.
 */
object CallWindow {
    private const val ANSWER_LIMIT_MS = 20_000L
    private const val SAFETY_MARGIN_SECONDS = 90
    private const val LOCK_RETURN_MS = 1_200L

    private var activity: WeakReference<Activity>? = null
    private var cover: TextView? = null
    private var overLock = false
    private val handler = Handler(Looper.getMainLooper())
    private val expire = Runnable { release() }

    fun attach(host: Activity) {
        if (activity?.get() !== host) {
            activity = WeakReference(host)
            cover = null
            overLock = false
        }
    }

    /** Se tocó «Contestar»: a lo sumo [ANSWER_LIMIT_MS] sin que Flutter responda. */
    fun answer() {
        val host = liveActivity() ?: return
        setOverLock(host, true)
        if (isLocked(host)) {
            // Después de onCreate: tocar la ventana antes rompe el arranque de Flutter.
            handler.post { if (overLock) addCover(host, "Conectando…") }
        }
        arm(ANSWER_LIMIT_MS)
    }

    fun screenShown(maxSeconds: Int) {
        val host = liveActivity() ?: return
        setOverLock(host, true)
        removeCover()
        arm((maxSeconds + SAFETY_MARGIN_SECONDS) * 1000L)
    }

    /** Fin, fallo o tiempo vencido. */
    fun release() {
        handler.removeCallbacks(expire)
        val host = liveActivity() ?: return
        if (!overLock) return
        // Sin un instante de la app entre quitar la llamada y volver el bloqueo.
        val locked = isLocked(host)
        if (locked) addCover(host, "Llamada finalizada") else removeCover()
        setOverLock(host, false)
        // Si el teléfono tarda en volver al bloqueo, la cubierta no se queda a la vista.
        if (locked) {
            handler.postDelayed({
                if (!overLock && cover != null && isLocked(host) && host.hasWindowFocus()) {
                    host.moveTaskToBack(true)
                }
            }, LOCK_RETURN_MS)
        }
    }

    fun isLocked(context: Context): Boolean =
        (context.getSystemService(Context.KEYGUARD_SERVICE) as? KeyguardManager)?.isKeyguardLocked == true

    private fun liveActivity(): Activity? = activity?.get()?.takeUnless { it.isDestroyed }

    private fun arm(millis: Long) {
        handler.removeCallbacks(expire)
        handler.postDelayed(expire, millis)
    }

    private fun setOverLock(host: Activity, on: Boolean) {
        overLock = on
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            host.setShowWhenLocked(on)
            host.setTurnScreenOn(on)
        } else {
            @Suppress("DEPRECATION")
            val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (on) host.window.addFlags(flags) else host.window.clearFlags(flags)
        }
    }

    private fun addCover(host: Activity, message: String) {
        cover?.let {
            it.text = message
            return
        }
        if (host.isDestroyed) return
        val decor = host.window.decorView as? ViewGroup ?: return
        val view = object : TextView(host) {
            // Sin llamada, se quita sola al volver con el teléfono desbloqueado.
            override fun onWindowFocusChanged(hasWindowFocus: Boolean) {
                super.onWindowFocusChanged(hasWindowFocus)
                if (hasWindowFocus) clearWhenUnlocked()
            }

            // Android puede tardar en soltar el bloqueo: se insiste mientras esté al frente.
            private fun clearWhenUnlocked() {
                postDelayed({
                    if (overLock || cover !== this || !hasWindowFocus()) return@postDelayed
                    if (isLocked(context)) clearWhenUnlocked() else removeCover()
                }, 300L)
            }
        }.apply {
            text = message
            gravity = Gravity.CENTER
            setTextColor(Color.rgb(159, 179, 218))
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 17f)
            setBackgroundColor(Color.rgb(15, 26, 51))
            isClickable = true
            elevation = 100f
        }
        decor.addView(
            view,
            ViewGroup.LayoutParams(
                ViewGroup.LayoutParams.MATCH_PARENT,
                ViewGroup.LayoutParams.MATCH_PARENT,
            ),
        )
        cover = view
    }

    private fun removeCover() {
        val view = cover ?: return
        cover = null
        (view.parent as? ViewGroup)?.removeView(view)
    }
}
