package trial.measure

import android.app.Activity
import android.os.Debug
import android.os.Handler
import android.os.Looper
import android.os.Process
import android.os.SystemClock
import android.view.FrameMetrics
import android.view.ViewTreeObserver
import android.view.Window

class Meter(private val activity: Activity) {
    private val main = Handler(Looper.getMainLooper())
    private val window = activity.window
    private val view = window.decorView
    private var cold: Long? = null
    private var ready = false
    private var frames: Frames? = null
    private var paused = false
    private var planted = false
    private val memory = object : Runnable {
        override fun run() {
            val run = frames ?: return
            run.memory(Debug.getPss() / 1024.0)
            main.postDelayed(this, 1000)
        }
    }
    private val listener = Window.OnFrameMetricsAvailableListener { _, metrics, lost ->
        val start = metrics.getMetric(FrameMetrics.INTENDED_VSYNC_TIMESTAMP)
        val duration = metrics.getMetric(FrameMetrics.TOTAL_DURATION)
        if (ready && cold == null && duration > 0) {
            cold = SystemClock.elapsedRealtime() - Process.getStartElapsedRealtime()
        }
        @Suppress("DEPRECATION")
        val hz = activity.windowManager.defaultDisplay.refreshRate.toDouble()
        // FrameMetrics measures UI phases, not JS execution or CPU time.
        // Exclude sync, GPU work and buffer waits from the comparison.
        val ui = metrics.getMetric(FrameMetrics.INPUT_HANDLING_DURATION) +
            metrics.getMetric(FrameMetrics.ANIMATION_DURATION) +
            metrics.getMetric(FrameMetrics.LAYOUT_MEASURE_DURATION) +
            metrics.getMetric(FrameMetrics.DRAW_DURATION)
        frames?.record(start, duration, hz, lost, ui)
    }

    init { window.addOnFrameMetricsAvailableListener(listener, main) }

    fun ready() {
        ready = true
        view.postInvalidateOnAnimation()
    }

    fun start(pause: Boolean) {
        stop()
        frames = Frames(System.nanoTime())
        paused = pause
        planted = false
        main.post(memory)
        if (pause) main.postDelayed({
            val observer = view.viewTreeObserver
            observer.addOnPreDrawListener(object : ViewTreeObserver.OnPreDrawListener {
                override fun onPreDraw(): Boolean {
                    if (observer.isAlive) observer.removeOnPreDrawListener(this)
                    if (frames != null && paused && !planted) {
                        planted = true
                        Thread.sleep(200)
                    }
                    return true
                }
            })
            view.postInvalidateOnAnimation()
        }, 26000)
    }

    fun finish(): String {
        val result = frames?.report(cold, planted) ?: "No run"
        stop()
        return result
    }

    fun stop() {
        main.removeCallbacksAndMessages(null)
        frames = null
    }

    fun close() {
        stop()
        window.removeOnFrameMetricsAvailableListener(listener)
    }
}
