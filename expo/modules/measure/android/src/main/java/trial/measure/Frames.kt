package trial.measure

import kotlin.math.ceil

// Both apps use the same monotonic origin and assign frames by their start,
// even if a slow frame finishes after the next part starts.
class Frames(val origin: Long) {
    private val parts = listOf("Wisp", "Scroll", "Pencil", "Sheet")
    private val samples = parts.map { mutableListOf<Double>() }
    private val uiSamples = parts.map { mutableListOf<Double>() }
    private val late = IntArray(parts.size)
    private var dropped = 0
    private var hz = 0.0
    private var peak = 0.0

    fun record(start: Long, duration: Long, rate: Double, lost: Int = 0, ui: Long? = null) {
        val elapsed = start - origin
        if (elapsed < 0 || elapsed >= 60_000_000_000L || rate <= 0 || duration <= 0) return
        val part = when {
            elapsed < 24_000_000_000L -> 0
            elapsed < 32_000_000_000L -> 1
            elapsed < 40_000_000_000L -> 2
            else -> 3
        }
        val ms = duration / 1e6
        samples[part].add(ms)
        if (ui != null && ui >= 0) uiSamples[part].add(ui / 1e6)
        if (ms > 1000.0 / rate) late[part]++
        dropped += lost
        hz = rate
    }

    fun memory(mib: Double) { peak = maxOf(peak, mib) }

    private fun stats(data: List<Double>): String {
        val n = data.size
        val middle = (data[(n - 1) / 2] + data[n / 2]) / 2
        val p95 = data[ceil(n * .95).toInt() - 1]
        return "Median %.2f · p95 %.2f · worst %.2f ms".format(middle, p95, data.last())
    }

    fun report(cold: Long?, pause: Boolean): String = buildString {
        appendLine("Android FrameMetrics · %.1f Hz".format(hz))
        appendLine("First Today frame: ${cold?.let { "$it ms" } ?: "unavailable"}")
        appendLine("Peak sampled PSS: %.1f MiB · dropped reports: %d".format(peak, dropped))
        if (pause) appendLine("200 ms test pause in Scroll")
        val total = samples.sumOf { it.size }
        if (total > 0) {
            val count = late.sum()
            appendLine("Overall · %d frames".format(total))
            appendLine("Late %.1f%% (%d) · worst %.2f ms".format(
                100.0 * count / total, count, samples.maxOf { it.maxOrNull() ?: 0.0 }
            ))
        } else {
            appendLine("Overall: no frames")
        }
        for (i in parts.indices) {
            val data = samples[i].sorted()
            val n = data.size
            if (n == 0) {
                appendLine("${parts[i]}: no frames")
                continue
            }
            appendLine("%s · %d frames".format(parts[i], n))
            appendLine(stats(data))
            appendLine("Late %.1f%% (%d)".format(100.0 * late[i] / n, late[i]))
            val ui = uiSamples[i].sorted()
            if (ui.isNotEmpty()) appendLine("UI input + animation + layout + draw (${ui.size} frames) · ${stats(ui)}")
        }
    }
}
