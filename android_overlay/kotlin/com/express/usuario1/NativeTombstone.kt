package com.express.usuario1

/**
 * Lee del informe de un cierre nativo de Android (protobuf «Tombstone») solo el
 * motivo y la pila del hilo que falló. Todo lo demás (memoria, registros) se ignora.
 */
object NativeTombstone {
    private const val MAX_FRAMES = 40

    fun summary(bytes: ByteArray): String? {
        var tid = -1L
        var signal: String? = null
        var abort: String? = null
        val causes = ArrayList<String>()
        val threads = HashMap<Long, ByteArray>()
        fields(bytes) { field, number, data ->
            when (field) {
                6 -> tid = number
                10 -> if (data != null) signal = text(data, 2)
                14 -> if (data != null) abort = String(data)
                15 -> if (data != null) text(data, 1)?.let { causes.add(it) }
                16 -> if (data != null) {
                    var id = -1L
                    var thread: ByteArray? = null
                    fields(data) { f, n, d -> if (f == 1) id = n else if (f == 2) thread = d }
                    thread?.let { threads[id] = it }
                }
            }
        }
        val lines = ArrayList<String>()
        signal?.let { lines.add("signal: $it") }
        abort?.let { lines.add("abort: ${it.take(600)}") }
        causes.forEach { lines.add("cause: ${it.take(300)}") }
        var frames = 0
        threads[tid]?.let { thread ->
            fields(thread) { f, _, frame ->
                if (f == 4 && frame != null && frames < MAX_FRAMES) {
                    val file = text(frame, 6)?.substringAfterLast('/')
                    lines.add("#${frames++} $file ${text(frame, 4) ?: ""}".trim())
                }
            }
        }
        return lines.takeIf { it.isNotEmpty() }?.joinToString("\n")
    }

    private fun text(message: ByteArray, wanted: Int): String? {
        var found: String? = null
        fields(message) { f, _, d -> if (f == wanted && d != null) found = String(d) }
        return found
    }

    private fun fields(data: ByteArray, visit: (Int, Long, ByteArray?) -> Unit) {
        var at = 0
        fun varint(): Long {
            var value = 0L
            var shift = 0
            while (true) {
                val b = data[at++].toInt()
                value = value or ((b and 0x7f).toLong() shl shift)
                if (b and 0x80 == 0) return value
                shift += 7
            }
        }
        while (at < data.size) {
            val key = varint()
            val field = (key ushr 3).toInt()
            when ((key and 7).toInt()) {
                0 -> visit(field, varint(), null)
                1 -> at += 8
                2 -> {
                    val size = varint().toInt()
                    visit(field, 0L, data.copyOfRange(at, at + size))
                    at += size
                }
                5 -> at += 4
                else -> return
            }
        }
    }
}
