package com.express.usuario1

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.util.AttributeSet
import android.view.View

/** Anillo de la barra de oferta: se vacía con los segundos que quedan. */
class OfferCountdownRing @JvmOverloads constructor(
    context: Context,
    attrs: AttributeSet? = null,
) : View(context, attrs) {
    private val stroke = 4f * resources.displayMetrics.density
    private val track = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = stroke
        color = Color.argb(31, 255, 255, 255)
    }
    private val arc = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = stroke
        strokeCap = Paint.Cap.ROUND
        color = Color.rgb(59, 130, 246)
    }
    private val bounds = RectF()

    /** 0..1 del tiempo que queda. */
    var fraction: Float = 1f
        set(value) {
            val next = value.coerceIn(0f, 1f)
            if (next != field) {
                field = next
                invalidate()
            }
        }

    fun setColor(value: Int) {
        if (arc.color == value) return
        arc.color = value
        invalidate()
    }

    fun setTrackColor(value: Int) {
        track.color = value
        invalidate()
    }

    init {
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val half = stroke / 2f
        bounds.set(half, half, width - half, height - half)
        canvas.drawOval(bounds, track)
        if (fraction > 0f) canvas.drawArc(bounds, -90f, 360f * fraction, false, arc)
    }
}
