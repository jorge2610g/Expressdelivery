package com.express.usuario1

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.Person
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/**
 * Aviso de llamada entrante de Stream con la app en segundo plano o cerrada.
 *
 * El servidor manda FCM de solo datos (`incoming_call` / `call_ended`). El aviso usa el
 * estilo de llamada de Android; con el teléfono bloqueado abre [IncomingCallActivity] a
 * pantalla completa (Android 14 o más: solo si la persona lo permitió; si no, queda como
 * aviso). «Contestar» pasa por esa actividad y abre Express con `call_id` y la acción;
 * «Rechazar» avisa al servidor sin abrir la app. Con la app visible no hay aviso: suena
 * la pantalla de Flutter.
 */
object CallNotifier {
    private const val TAG = "ExpressCall"
    private const val CHANNEL_ID = "express_calls"
    private const val TAG_PREFIX = "express_call:"
    private const val MAX_RING_MS = 30_000L
    const val EXTRA_CALL_ID = "call_id"
    const val EXTRA_CALL_ACTION = "call_action"
    // Canal con Dart y acción pendiente (arranque en frío).
    const val CHANNEL = "express/call_actions"
    private const val PENDING_PREFS = "express_call_action_pending_v1"
    private const val PENDING_MAX_AGE_MS = 2L * 60 * 1000

    fun handle(context: Context, data: Map<String, String>) {
        val callId = data["call_id"]?.takeIf { it.isNotBlank() } ?: return
        if (data["type"] == "call_ended") {
            cancel(context, callId)
            return
        }
        if (ExpressMessagingService.isAppVisible()) return
        val expiresAt = data["expires_at_millis"]?.toLongOrNull() ?: return
        val remaining = minOf(expiresAt - System.currentTimeMillis(), MAX_RING_MS)
        if (remaining <= 0L) return
        if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) {
            Log.w(TAG, "avisos de Express desactivados: la llamada no puede mostrarse")
            return
        }
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        ensureChannel(manager)

        val name = data["caller_name"]?.takeIf { it.isNotBlank() } ?: "Express"
        val until = System.currentTimeMillis() + remaining
        val screen = incomingScreen(context, callId, name, until, "open", 0)
        val answer = incomingScreen(context, callId, name, until, "accept", 1)
        val decline = PendingIntent.getBroadcast(
            context,
            callId.hashCode() + 2,
            Intent(context, CallDeclineReceiver::class.java).putExtra(EXTRA_CALL_ID, callId),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        fun base() = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_express)
            .setColor(0xFF0B57D0.toInt())
            .setContentTitle(name)
            .setContentText("Te está llamando por Express")
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setPriority(NotificationCompat.PRIORITY_MAX)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE))
            .setTimeoutAfter(remaining)
            .setOngoing(true)
            .setContentIntent(screen)
            .setFullScreenIntent(screen, true)

        fun post(builder: NotificationCompat.Builder): Boolean = runCatching {
            val notification = builder.build()
            // El tono se repite hasta que se atienda, se rechace o venza.
            notification.flags = notification.flags or android.app.Notification.FLAG_INSISTENT
            manager.notify(TAG_PREFIX + callId, 0, notification)
        }.onFailure { Log.w(TAG, "no se pudo mostrar la llamada", it) }.isSuccess

        val person = Person.Builder().setName(name).setImportant(true).build()
        val asCall = base().setStyle(
            NotificationCompat.CallStyle.forIncomingCall(person, decline, answer),
        )
        // Si Android rechaza el estilo de llamada, sale como aviso con botones.
        if (!post(asCall)) {
            post(base().addAction(0, "Rechazar", decline).addAction(0, "Contestar", answer))
        }
    }

    fun cancel(context: Context, callId: String) {
        context.getSystemService(NotificationManager::class.java)?.cancel(TAG_PREFIX + callId, 0)
        IncomingCallActivity.finishFor(callId)
    }

    /**
     * Guarda la llamada tocada en el aviso (Dart la lee una vez con `consume`) y
     * quita los extras para que no se repita al recrear la actividad.
     */
    fun capture(context: Context, intent: Intent): Boolean {
        val callId = intent.getStringExtra(EXTRA_CALL_ID) ?: return false
        val action = intent.getStringExtra(EXTRA_CALL_ACTION) ?: "open"
        intent.removeExtra(EXTRA_CALL_ID)
        intent.removeExtra(EXTRA_CALL_ACTION)
        // Reabrir desde «recientes» repite el Intent viejo: no es un toque nuevo.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return false
        cancel(context, callId)
        context.getSharedPreferences(PENDING_PREFS, Context.MODE_PRIVATE).edit()
            .putString("callId", callId)
            .putString("action", action)
            .putLong("atMillis", System.currentTimeMillis())
            .apply()
        return true
    }

    fun consume(context: Context): Map<String, String>? {
        val prefs = context.getSharedPreferences(PENDING_PREFS, Context.MODE_PRIVATE)
        val callId = prefs.getString("callId", null) ?: return null
        val action = prefs.getString("action", null) ?: "open"
        val age = System.currentTimeMillis() - prefs.getLong("atMillis", 0L)
        prefs.edit().clear().apply()
        if (age !in 0L..PENDING_MAX_AGE_MS) return null
        return mapOf("callId" to callId, "action" to action)
    }

    private fun ensureChannel(manager: NotificationManager) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_ID, "Llamadas", NotificationManager.IMPORTANCE_HIGH).apply {
                setSound(
                    RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE),
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
                enableVibration(true)
                vibrationPattern = longArrayOf(0, 900, 600, 900)
                lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
            },
        )
    }

    // No se limpia la pila: la actividad es singleInstance.
    fun openAppIntent(context: Context, callId: String, action: String): Intent? =
        context.packageManager.getLaunchIntentForPackage(context.packageName)?.apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra(EXTRA_CALL_ID, callId)
            putExtra(EXTRA_CALL_ACTION, action)
        }

    private fun incomingScreen(
        context: Context,
        callId: String,
        name: String,
        until: Long,
        action: String,
        code: Int,
    ): PendingIntent = PendingIntent.getActivity(
        context,
        callId.hashCode() + code,
        IncomingCallActivity.intent(context, callId, name, until, action),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
}

/**
 * «Rechazar» desde el aviso: lo quita y avisa al servidor con la sesión guardada.
 * No refresca la sesión (lo hace la app): si venció, solo se quita el aviso.
 */
class CallDeclineReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val callId = intent.getStringExtra(CallNotifier.EXTRA_CALL_ID) ?: return
        CallNotifier.cancel(context, callId)
        val token = savedAccessToken(context) ?: return
        val pending = goAsync()
        Thread {
            try {
                val connection = URL(FUNCTION_URL).openConnection() as HttpURLConnection
                connection.requestMethod = "POST"
                connection.connectTimeout = 4000
                connection.readTimeout = 4000
                connection.doOutput = true
                connection.setRequestProperty("Content-Type", "application/json")
                connection.setRequestProperty("apikey", PUBLISHABLE_KEY)
                connection.setRequestProperty("Authorization", "Bearer $token")
                val body = JSONObject()
                    .put("action", "event")
                    .put("callID", callId)
                    .put("event", "declined")
                connection.outputStream.use { it.write(body.toString().toByteArray()) }
                val code = connection.responseCode
                if (code >= 300) Log.w("ExpressCall", "rechazo no registrado: $code")
                connection.disconnect()
            } catch (error: Exception) {
                Log.w("ExpressCall", "rechazo no enviado: ${error.javaClass.simpleName}")
            } finally {
                pending.finish()
            }
        }.start()
    }

    // Sesión de Supabase que guarda Flutter (shared_preferences).
    private fun savedAccessToken(context: Context): String? = runCatching {
        val raw = context
            .getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
            .getString(SESSION_KEY, null) ?: return null
        val session = JSONObject(raw)
        val expiresAt = session.optLong("expires_at") * 1000L
        if (expiresAt <= System.currentTimeMillis()) return null
        session.optString("access_token").takeIf { it.isNotBlank() }
    }.getOrNull()

    private companion object {
        // Los mismos valores públicos de lib/core/supabase_client.dart.
        const val FUNCTION_URL = "https://zgpijrznvaskgcmauwxx.supabase.co/functions/v1/zego-call"
        const val PUBLISHABLE_KEY = "sb_publishable_MALGs-X8KdmJSq-QQzeazQ_p5xsfrZP"
        const val SESSION_KEY = "flutter.sb-zgpijrznvaskgcmauwxx-auth-token"
    }
}
