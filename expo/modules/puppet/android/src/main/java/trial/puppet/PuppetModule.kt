package trial.puppet

import android.content.Context
import android.graphics.BitmapFactory
import android.graphics.BitmapShader
import android.graphics.Canvas
import android.graphics.BlendMode
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.Shader
import android.os.Handler
import android.os.Looper
import android.view.Choreographer
import expo.modules.kotlin.AppContext
import expo.modules.kotlin.modules.Module
import expo.modules.kotlin.modules.ModuleDefinition
import expo.modules.kotlin.viewevent.EventDispatcher
import expo.modules.kotlin.views.ExpoView
import org.json.JSONObject
import java.util.concurrent.Executors

class PuppetModule : Module() {
    override fun definition() = ModuleDefinition {
        Name("Puppet")
        View(PuppetView::class) {
            Events("onLoop")
            Prop("pose") { view, pose: String -> view.pose = pose }
            Prop("clip") { view, clip: String -> view.clip = clip }
            Prop("hide") { view, hide: List<String> -> view.hidden = hide.toSet() }
            Prop("still") { view, still: Boolean -> view.still = still }
            Prop("awake") { view, awake: Boolean? -> view.awake = awake }
            Prop("error") { view, error: Boolean -> view.error = error }
            Prop("notifyLoop") { view, notify: Boolean -> view.notifyLoop = notify }
            Prop("paused") { view, paused: Boolean -> view.paused = paused }
            Prop("headRight") { view, right: Double -> view.headRight = right.toFloat() }
            OnViewDidUpdateProps { view -> view.refresh() }
        }
    }
}

private class Artwork(val file: JSONObject, val shader: BitmapShader) {
    val stage = file.getJSONObject("stage")
    val x = stage.getDouble("x").toFloat()
    val y = stage.getDouble("y").toFloat()
    val width = stage.getDouble("w").toFloat()
}

class PuppetView(context: Context, appContext: AppContext) :
    ExpoView(context, appContext), Choreographer.FrameCallback {
    private companion object {
        val worker = Executors.newSingleThreadExecutor()
        val cache = mutableMapOf<String, Artwork>()
        val main = Handler(Looper.getMainLooper())
    }

    var pose = ""
    var clip = ""
    var hidden = emptySet<String>()
    var still = false
    var awake: Boolean? = null
    var error = false
    var notifyLoop = false
    var paused = false
    var headRight = 0f
    private val onLoop by EventDispatcher()
    private val clock = Choreographer.getInstance()
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    private val fade = Paint().apply { blendMode = BlendMode.DST_IN }
    private var artwork: Artwork? = null
    private var engine: Engine? = null
    private var requested: Pair<String, Set<String>>? = null
    private var last = 0L
    private var scheduled = false
    private val bounds = Rect()
    private val visibilityCheck = android.view.ViewTreeObserver.OnPreDrawListener {
        schedule()
        true
    }

    init {
        setWillNotDraw(false)
        clipChildren = false
        clipToPadding = false
    }

    override fun onSizeChanged(w: Int, h: Int, oldw: Int, oldh: Int) {
        super.onSizeChanged(w, h, oldw, oldh)
        if (w > 0) fade.shader = LinearGradient(
            0f, 0f, w.toFloat(), 0f, intArrayOf(0, -1, -1, 0),
            floatArrayOf(0f, .07f, .93f, 1f), Shader.TileMode.CLAMP
        )
    }

    fun refresh() {
        val key = pose to hidden
        if (key == requested) {
            render(0.0)
            return
        }
        requested = key
        engine = null
        stop()
        val assets = context.applicationContext.assets
        worker.execute {
            val art = cache.getOrPut(key.first) {
                val file = assets.open("wisp-${key.first}.puppet.json").bufferedReader().use { JSONObject(it.readText()) }
                val bitmap = assets.open("wisp-${key.first}.webp").use { BitmapFactory.decodeStream(it) }
                Artwork(file, BitmapShader(bitmap, Shader.TileMode.CLAMP, Shader.TileMode.CLAMP))
            }
            val rig = Engine(art.file, key.second)
            main.post {
                if (requested === key) {
                    artwork = art
                    paint.shader = art.shader
                    engine = rig
                    render(0.0)
                }
            }
        }
    }

    private fun stop() {
        if (scheduled) clock.removeFrameCallback(this)
        scheduled = false
        last = 0L
    }

    override fun onAttachedToWindow() {
        super.onAttachedToWindow()
        viewTreeObserver.addOnPreDrawListener(visibilityCheck)
        schedule()
    }

    override fun onDetachedFromWindow() {
        viewTreeObserver.removeOnPreDrawListener(visibilityCheck)
        stop()
        super.onDetachedFromWindow()
    }

    private fun visible(): Boolean {
        if (!isShown || windowVisibility != VISIBLE || !getGlobalVisibleRect(bounds)) return false
        var ancestor: android.view.View? = this
        while (ancestor != null) {
            if (ancestor.alpha <= 0f) return false
            ancestor = ancestor.parent as? android.view.View
        }
        return true
    }

    private fun schedule() {
        if (still || paused || !isAttachedToWindow || engine == null || !visible()) {
            stop()
        } else if (!scheduled) {
            scheduled = true
            clock.postFrameCallback(this)
        }
    }

    override fun doFrame(frameTimeNanos: Long) {
        scheduled = false
        if (!visible()) {
            stop()
            return
        }
        val delta = if (last == 0L) 0.0 else (frameTimeNanos - last) / 1e9
        last = frameTimeNanos
        render(delta)
    }

    private fun render(delta: Double) {
        val rig = engine ?: return
        if (rig.tick(clip, delta, still, awake, error) && notifyLoop) onLoop(emptyMap())
        invalidate()
        schedule()
    }

    override fun onDraw(canvas: Canvas) {
        val art = artwork ?: return
        val rig = engine ?: return
        val scale = width / art.width
        val mask = pose == "hanging" && "branch0" !in hidden
        if (mask) canvas.saveLayer(0f, 0f, width.toFloat(), height.toFloat(), null)
        canvas.save()
        canvas.scale(scale, scale)
        canvas.translate(-art.x, -art.y)
        canvas.drawVertices(
            Canvas.VertexMode.TRIANGLES, rig.vertices.size, rig.vertices, 0,
            rig.textures, 0, rig.colors, 0, rig.indices, 0, rig.count, paint
        )
        canvas.restore()
        if (mask) {
            canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), fade)
            canvas.restore()
        }
    }

    override fun dispatchDraw(canvas: Canvas) {
        val art = artwork
        val rig = engine
        val bubble = getChildAt(0)
        if (bubble == null || art == null || rig == null) {
            super.dispatchDraw(canvas)
            return
        }
        val scale = width / art.width
        val density = resources.displayMetrics.density
        val x = (rig.headX().toFloat() - art.x) * scale + 12f * density
        val y = (rig.headY().toFloat() - art.y) * scale - 20f * density
        canvas.save()
        canvas.translate(minOf(x, headRight * density - bubble.width), y)
        super.dispatchDraw(canvas)
        canvas.restore()
    }
}
