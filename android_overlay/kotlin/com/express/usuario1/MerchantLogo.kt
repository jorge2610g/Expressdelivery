package com.express.usuario1

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.Shader
import android.graphics.drawable.BitmapDrawable
import android.os.Handler
import android.os.Looper
import android.widget.TextView
import java.net.HttpURLConnection
import java.net.URL
import kotlin.concurrent.thread
import kotlin.math.max
import kotlin.math.min

/**
 * Logo del local en la tarjeta flotante. Se baja aparte para no retrasar la oferta: mientras
 * llega, o si falla, quedan las iniciales que ya están dibujadas.
 */
internal object MerchantLogo {
    private const val MAX_BYTES = 3 * 1024 * 1024
    private const val SIDE_PX = 192

    fun into(view: TextView, url: String) {
        if (!url.startsWith("https://")) return
        view.tag = url
        thread(name = "merchant-logo", isDaemon = true) {
            val logo = runCatching { download(url)?.let(::circle) }.getOrNull() ?: return@thread
            Handler(Looper.getMainLooper()).post {
                if (view.tag != url) return@post
                view.background = BitmapDrawable(view.resources, logo)
                view.text = ""
            }
        }
    }

    private fun download(url: String): Bitmap? {
        val connection = URL(url).openConnection() as HttpURLConnection
        connection.connectTimeout = 5000
        connection.readTimeout = 5000
        try {
            if (connection.responseCode != 200) return null
            val bytes = connection.inputStream.use { input ->
                val out = java.io.ByteArrayOutputStream()
                val buffer = ByteArray(16 * 1024)
                while (true) {
                    val read = input.read(buffer)
                    if (read < 0) break
                    out.write(buffer, 0, read)
                    if (out.size() > MAX_BYTES) return null
                }
                out.toByteArray()
            }
            val size = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size, size)
            val options = BitmapFactory.Options().apply {
                inSampleSize = max(1, min(size.outWidth, size.outHeight) / SIDE_PX)
            }
            return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
        } finally {
            connection.disconnect()
        }
    }

    // Centro del logo recortado en círculo, con blanco debajo por si es transparente.
    private fun circle(source: Bitmap): Bitmap {
        val side = min(source.width, source.height)
        val result = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(result)
        val half = side / 2f
        val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
        paint.color = Color.WHITE
        canvas.drawCircle(half, half, half, paint)
        paint.shader = BitmapShader(source, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP).apply {
            setLocalMatrix(Matrix().apply {
                setTranslate((side - source.width) / 2f, (side - source.height) / 2f)
            })
        }
        canvas.drawCircle(half, half, half, paint)
        return result
    }
}
