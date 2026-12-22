package com.express.usuario1

import android.app.ActivityManager
import android.content.Context
import android.content.Intent

/** Abre Express desde la tarjeta o la burbuja, sin crear una segunda Activity. */
object ExpressTask {
    /**
     * Trae al frente la tarea de la app si sigue viva; si no, la arranca. Solo vale la
     * tarea de la Activity principal: la pantalla de bloqueo ([LockOfferActivity]) y las
     * llamadas también son de este paquete, y traer una de ellas no abre Express.
     *
     * ZEGO exige singleInstance: una segunda Activity dejaría una superficie negra.
     */
    fun open(context: Context): Boolean {
        val launch = context.packageManager.getLaunchIntentForPackage(context.packageName)
            ?: return false
        val main = launch.component?.className
        val restored = runCatching {
            val activityManager =
                context.getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            val ownTask = activityManager.appTasks.firstOrNull { task ->
                main != null && task.taskInfo.baseIntent.component?.className == main
            }
            ownTask?.moveToFront()
            ownTask != null
        }.getOrDefault(false)
        if (restored) return true
        // Do not combine NEW_TASK with REORDER_TO_FRONT / CLEAR_TOP against singleInstance.
        launch.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return runCatching { context.startActivity(launch) }.isSuccess
    }
}
