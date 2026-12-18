package com.express.usuario1

import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

/**
 * Notificación fija del pasajero con el seguimiento del conductor.
 *
 * El servidor arma todo el contenido (título, texto, progreso) y lo manda como FCM de solo
 * datos (`type=trip_tracking`). Aquí solo se dibuja: una única notificación por viaje
 * (misma etiqueta y mismo id) que se reemplaza en cada actualización. Suena solo cuando
 * `alert=1` (asignación, llegada, fin o cancelación); el resto se actualiza en silencio.
 *
 * Las acciones solo abren Express con los extras `trip_action` y `trip_id`. Nunca se
 * llama al servidor desde código nativo.
 */
object TripTrackingNotifier {
    private const val TAG = "ExpressTripTracking"
    const val CHANNEL_LIVE = "express_trip_live"
    private const val CHANNEL_URGENT = "express_urgent"
    private const val TAG_PREFIX = "express_trip:"
    const val EXTRA_TRIP_ACTION = "trip_action"
    const val EXTRA_TRIP_ID = "trip_id"
    private const val ONGOING_SAFETY_TIMEOUT_MS = 6L * 60 * 60 * 1000
    private const val FINISHED_TIMEOUT_MS = 2L * 60 * 60 * 1000

    fun handle(context: Context, data: Map<String, String>) {
        val tripId = data["trip_id"]?.takeIf { it.isNotBlank() } ?: return
        val phase = data["phase"] ?: return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        val tag = TAG_PREFIX + tripId

        if (!NotificationManagerCompat.from(context).areNotificationsEnabled()) {
            Log.w(TAG, "avisos de Express desactivados: sin seguimiento fijo")
            return
        }

        val alert = data["alert"] == "1"
        val finished = phase == "completed" || phase == "cancelled"
        ensureChannels(manager)

        val title = data["title"]?.takeIf { it.isNotBlank() } ?: "Express"
        val text = data["text"].orEmpty()
        val subtext = data["subtext"].orEmpty()

        val builder = NotificationCompat.Builder(
            context,
            if (alert) CHANNEL_URGENT else CHANNEL_LIVE,
        )
            .setSmallIcon(R.drawable.ic_stat_express)
            .setColor(0xFF0B57D0.toInt())
            .setContentTitle(title)
            .setContentText(text)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setCategory(NotificationCompat.CATEGORY_PROGRESS)
            .setOnlyAlertOnce(!alert)
            .setPriority(if (alert) NotificationCompat.PRIORITY_HIGH else NotificationCompat.PRIORITY_LOW)
            .setOngoing(!finished)
            .setAutoCancel(finished)
            .setContentIntent(openAppIntent(context, tripId, null, 0))

        if (subtext.isNotBlank()) {
            builder.setSubText(subtext)
            builder.setStyle(
                NotificationCompat.BigTextStyle()
                    .bigText(if (text.isBlank()) subtext else text + "\n" + subtext),
            )
        }

        // Barra de progreso del acercamiento o del viaje.
        val progress = data["progress"]?.toIntOrNull()
        if (!finished && progress != null && (phase == "approach" || phase == "trip")) {
            builder.setProgress(100, progress.coerceIn(0, 100), false)
        }

        // Cronómetro de espera desde que llegó el conductor.
        val waitingSince = data["waiting_since_millis"]?.toLongOrNull() ?: 0L
        if (phase == "waiting" && waitingSince > 0L) {
            builder.setWhen(waitingSince).setShowWhen(true).setUsesChronometer(true)
        } else {
            builder.setShowWhen(false)
        }

        when (phase) {
            "approach" -> {
                builder.addAction(0, "Contactar", openAppIntent(context, tripId, "contact", 1))
                builder.addAction(0, "Compartir", openAppIntent(context, tripId, "share", 2))
            }
            "waiting" -> {
                builder.addAction(0, "Ya voy", openAppIntent(context, tripId, "coming", 3))
                builder.addAction(0, "Contactar", openAppIntent(context, tripId, "contact", 1))
            }
            "trip" -> {
                builder.addAction(0, "Compartir viaje", openAppIntent(context, tripId, "share", 2))
                builder.addAction(0, "SOS", openAppIntent(context, tripId, "sos", 4))
            }
            "completed" -> {
                builder.addAction(0, "Calificar", openAppIntent(context, tripId, "rate", 5))
            }
        }

        builder.setTimeoutAfter(if (finished) FINISHED_TIMEOUT_MS else ONGOING_SAFETY_TIMEOUT_MS)

        runCatching { manager.notify(tag, 0, builder.build()) }
            .onFailure { Log.w(TAG, "no se pudo mostrar el seguimiento", it) }
    }

    private fun ensureChannels(manager: NotificationManager) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        if (manager.getNotificationChannel(CHANNEL_LIVE) == null) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_LIVE,
                    "Seguimiento del viaje",
                    NotificationManager.IMPORTANCE_LOW,
                ).apply {
                    setSound(null, null)
                    enableVibration(false)
                },
            )
        }
        if (manager.getNotificationChannel(CHANNEL_URGENT) == null) {
            manager.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_URGENT,
                    "Viajes y ofertas Express",
                    NotificationManager.IMPORTANCE_HIGH,
                ),
            )
        }
    }

    // Abre Express. Cada acción usa su propio requestCode para que los extras no se pisen.
    private fun openAppIntent(
        context: Context,
        tripId: String,
        action: String?,
        requestCode: Int,
    ): PendingIntent {
        val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
            ?.apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                putExtra(EXTRA_TRIP_ID, tripId)
                if (action != null) putExtra(EXTRA_TRIP_ACTION, action)
            } ?: Intent()
        val flags = PendingIntent.FLAG_UPDATE_CURRENT or
            (if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) PendingIntent.FLAG_IMMUTABLE else 0)
        return PendingIntent.getActivity(context, tripId.hashCode() + requestCode, launch, flags)
    }
}
