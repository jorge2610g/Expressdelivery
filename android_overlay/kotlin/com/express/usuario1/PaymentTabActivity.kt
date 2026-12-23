package com.express.usuario1

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle

/**
 * Abre Mercado Pago en la ventana integrada del navegador (Custom Tab), encima de Express.
 * Mercado Pago no admite WebView.
 *
 * Es la raíz transparente de su propia tarea: así Express puede cerrar la ventana cuando
 * el servidor confirma el pago, aunque Mercado Pago no devuelva solo.
 */
class PaymentTabActivity : Activity() {
    private var opened = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        opened = savedInstanceState?.getBoolean(OPENED) ?: false
        current = this
    }

    override fun onResume() {
        super.onResume()
        // La segunda vez que queda al frente es porque el cliente cerró la ventana.
        val url = intent.data
        if (opened || url == null) {
            close()
            return
        }
        opened = true
        val tab = Intent(Intent.ACTION_VIEW, url)
            .putExtra(SHOW_TITLE, 1)
            // Sin sesión: basta esta clave para que el navegador use la ventana integrada.
            .putExtras(Bundle().apply { putBinder(SESSION, null) })
        if (runCatching { startActivity(tab) }.isFailure) close()
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean(OPENED, opened)
    }

    override fun onDestroy() {
        if (current === this) current = null
        super.onDestroy()
    }

    companion object {
        private const val OPENED = "opened"
        private const val SESSION = "android.support.customtabs.extra.SESSION"
        private const val SHOW_TITLE = "android.support.customtabs.extra.TITLE_VISIBILITY"
        private var current: PaymentTabActivity? = null

        fun open(context: Context, url: String): Boolean {
            val uri = Uri.parse(url)
            if (uri.scheme != "https") return false
            close()
            val intent = Intent(context, PaymentTabActivity::class.java)
                .setData(uri)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            return runCatching { context.startActivity(intent) }.isSuccess
        }

        /** Cierra la ventana y su tarea; debajo queda Express. */
        fun close() {
            current?.finishAndRemoveTask()
            current = null
        }
    }
}
