package com.express.usuario1

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build

/**
 * Por qué se cerró Express la última vez, según Android (error, memoria, cierre del
 * usuario). Dart lo registra una vez al volver a abrir: un cierre nativo no pasa por
 * los avisos de error de Flutter. No guarda datos de la persona ni del viaje.
 */
object ExitReport {
    private const val PREFS = "express_exit_report_v1"
    private var installed = false

    fun install(context: Context) {
        if (installed) return
        installed = true
        val app = context.applicationContext
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            // commit: el proceso muere justo después.
            runCatching {
                app.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                    .putString("stack", error.stackTraceToString().take(6000))
                    .commit()
            }
            previous?.uncaughtException(thread, error)
        }
    }

    /** Lectura única de los últimos cierres (hasta 5); lista vacía si no hay nuevos. */
    fun take(context: Context): List<Map<String, Any?>> {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return emptyList()
        val manager = context.getSystemService(ActivityManager::class.java) ?: return emptyList()
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val seen = prefs.getLong("at", 0L)
        val exits = runCatching {
            manager.getHistoricalProcessExitReasons(context.packageName, 0, 5)
        }.getOrDefault(emptyList())
            .filter { it.processName == context.packageName && it.timestamp > seen }
        if (exits.isEmpty()) return emptyList()
        val stack = prefs.getString("stack", null)
        prefs.edit().putLong("at", exits.maxOf { it.timestamp }).remove("stack").apply()
        // La pila de Java guardada es del cierre por error más reciente.
        val lastCrash = exits.firstOrNull { it.reason == ApplicationExitInfo.REASON_CRASH }
        return exits.map {
            mapOf(
                "reason" to name(it.reason),
                "description" to it.description,
                "importance" to it.importance,
                "atMillis" to it.timestamp,
                "stack" to when {
                    it === lastCrash -> stack
                    it.reason == ApplicationExitInfo.REASON_CRASH_NATIVE -> nativeStack(it)
                    else -> null
                },
            )
        }
    }

    // Android 12 o más guarda el informe del cierre nativo. Se lee solo el motivo y la
    // pila del hilo que falló: el informe completo trae memoria y registros del teléfono.
    private fun nativeStack(exit: ApplicationExitInfo): String? = runCatching {
        exit.traceInputStream?.use { NativeTombstone.summary(it.readBytes()) }
    }.getOrNull()

    private fun name(reason: Int): String = when (reason) {
        ApplicationExitInfo.REASON_CRASH -> "crash"
        ApplicationExitInfo.REASON_CRASH_NATIVE -> "crash_native"
        ApplicationExitInfo.REASON_ANR -> "anr"
        ApplicationExitInfo.REASON_LOW_MEMORY -> "low_memory"
        ApplicationExitInfo.REASON_USER_REQUESTED -> "user_requested"
        ApplicationExitInfo.REASON_SIGNALED -> "signaled"
        ApplicationExitInfo.REASON_EXIT_SELF -> "exit_self"
        else -> "other_$reason"
    }
}
