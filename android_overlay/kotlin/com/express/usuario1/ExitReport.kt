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

    /** Lectura única del último cierre; null si no hay uno nuevo. */
    fun take(context: Context): Map<String, Any?>? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return null
        val manager = context.getSystemService(ActivityManager::class.java) ?: return null
        val last = runCatching {
            manager.getHistoricalProcessExitReasons(context.packageName, 0, 5)
        }.getOrNull()?.firstOrNull { it.processName == context.packageName } ?: return null
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (last.timestamp <= prefs.getLong("at", 0L)) return null
        val stack = prefs.getString("stack", null)
        prefs.edit().putLong("at", last.timestamp).remove("stack").apply()
        return mapOf(
            "reason" to name(last.reason),
            "description" to last.description,
            "importance" to last.importance,
            "atMillis" to last.timestamp,
            "stack" to if (last.reason == ApplicationExitInfo.REASON_CRASH) stack else null,
        )
    }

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
