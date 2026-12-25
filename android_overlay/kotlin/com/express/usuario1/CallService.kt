package com.express.usuario1

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.Person
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/**
 * Llamada en curso: aviso fijo arriba con «Colgar» y micrófono activo con la app en
 * segundo plano o la pantalla bloqueada. Arranca solo con la app visible y el micrófono
 * concedido (Android 14 lo exige); si no puede, se registra y la llamada sigue.
 */
class CallService : Service() {
    private var callId: String? = null
    private val handler = Handler(Looper.getMainLooper())
    private val limit = Runnable { stopSelf() }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_HANG_UP) {
            intent.getStringExtra(EXTRA_ID)?.let { FloatingOfferPlugin.emitCallHangUp(it) }
            stopSelf()
            return START_NOT_STICKY
        }
        val id = intent?.getStringExtra(EXTRA_ID)
        if (intent == null || id == null) {
            stopSelf()
            return START_NOT_STICKY
        }
        callId = id
        runCatching {
            ServiceCompat.startForeground(
                this,
                NOTIFICATION_ID,
                build(intent),
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                    ServiceInfo.FOREGROUND_SERVICE_TYPE_MICROPHONE
                } else {
                    0
                },
            )
            instance = this
        }.onFailure {
            Log.w(TAG, "sin servicio de llamada: ${it.javaClass.simpleName}")
            stopSelf()
        }
        handler.removeCallbacks(limit)
        // Límite de seguridad: duración máxima de la llamada más un margen.
        handler.postDelayed(limit, (intent.getIntExtra(EXTRA_MAX, 300) + 90) * 1000L)
        return START_NOT_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        callId?.let { FloatingOfferPlugin.emitCallHangUp(it) }
        stopSelf()
    }

    override fun onDestroy() {
        handler.removeCallbacks(limit)
        if (instance === this) instance = null
        ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        super.onDestroy()
    }

    private fun build(intent: Intent): Notification {
        val manager = getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            manager.getNotificationChannel(CHANNEL_ID) == null
        ) {
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "Llamada en curso", NotificationManager.IMPORTANCE_LOW)
                    .apply {
                        setSound(null, null)
                        enableVibration(false)
                        lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                    },
            )
        }
        val id = intent.getStringExtra(EXTRA_ID).orEmpty()
        val name = intent.getStringExtra(EXTRA_NAME)?.takeIf { it.isNotBlank() } ?: "Express"
        val connectedAt = intent.getLongExtra(EXTRA_CONNECTED_AT, 0L)
        val hangUp = PendingIntent.getService(
            this,
            id.hashCode() + 3,
            Intent(this, CallService::class.java).setAction(ACTION_HANG_UP).putExtra(EXTRA_ID, id),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        // Sin pila nueva: vuelve a Express tal como estaba.
        val open = packageManager.getLaunchIntentForPackage(packageName)
            ?.apply { flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP }
        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(R.drawable.ic_stat_express)
            .setColor(0xFF0B57D0.toInt())
            .setContentTitle(name)
            .setContentText(intent.getStringExtra(EXTRA_STATUS))
            .setCategory(NotificationCompat.CATEGORY_CALL)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .setContentIntent(
                PendingIntent.getActivity(
                    this,
                    NOTIFICATION_ID,
                    open ?: Intent(),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            .setStyle(
                NotificationCompat.CallStyle.forOngoingCall(
                    Person.Builder().setName(name).setImportant(true).build(),
                    hangUp,
                ),
            )
        // Cronómetro solo desde que la otra persona está dentro.
        if (connectedAt > 0L) {
            builder.setWhen(connectedAt).setShowWhen(true).setUsesChronometer(true)
        } else {
            builder.setShowWhen(false)
        }
        return builder.build()
    }

    companion object {
        private const val TAG = "ExpressCall"
        private const val CHANNEL_ID = "express_call_ongoing"
        private const val NOTIFICATION_ID = 4301
        private const val ACTION_HANG_UP = "com.express.usuario1.call.HANG_UP"
        private const val EXTRA_ID = "callId"
        private const val EXTRA_NAME = "callName"
        private const val EXTRA_STATUS = "callStatus"
        private const val EXTRA_CONNECTED_AT = "callConnectedAt"
        private const val EXTRA_MAX = "callMaxSeconds"

        @Volatile
        private var instance: CallService? = null

        /** Arranca o actualiza. Devuelve false si todavía no se puede. */
        fun show(
            context: Context,
            callId: String,
            name: String,
            status: String,
            connectedAtMillis: Long,
            maxSeconds: Int,
        ): Boolean {
            if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) !=
                PackageManager.PERMISSION_GRANTED
            ) {
                Log.w(TAG, "sin permiso de micrófono: no arranca el servicio de llamada")
                return false
            }
            val intent = Intent(context, CallService::class.java)
                .putExtra(EXTRA_ID, callId)
                .putExtra(EXTRA_NAME, name)
                .putExtra(EXTRA_STATUS, status)
                .putExtra(EXTRA_CONNECTED_AT, connectedAtMillis)
                .putExtra(EXTRA_MAX, maxSeconds)
            val running = instance
            if (running != null && running.callId == callId) {
                // Solo se redibuja: volver a startForeground desde atrás puede fallar.
                return runCatching {
                    context.getSystemService(NotificationManager::class.java)
                        .notify(NOTIFICATION_ID, running.build(intent))
                }.isSuccess
            }
            if (!ExpressMessagingService.isAppVisible()) return false
            // startService (no startForegroundService): si Android no deja pasar a primer
            // plano, el servicio se detiene sin tumbar la app.
            return runCatching { context.startService(intent) != null }
                .onFailure { Log.w(TAG, "no arranca el servicio de llamada: ${it.javaClass.simpleName}") }
                .getOrDefault(false)
        }

        fun stop(context: Context) {
            instance = null
            runCatching { context.stopService(Intent(context, CallService::class.java)) }
        }
    }
}
