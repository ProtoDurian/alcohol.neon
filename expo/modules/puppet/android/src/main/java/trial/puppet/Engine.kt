package trial.puppet

import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.util.Base64
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin
import org.json.JSONArray
import org.json.JSONObject

private fun JSONObject.keyList() = keys().asSequence().toList()

private fun JSONArray?.objects() = if (this == null) emptyList() else List(length()) { getJSONObject(it) }

private fun JSONObject.bytes(key: String) = Base64.getDecoder().decode(getString(key))

private fun JSONObject.shorts(key: String): ShortArray {
    val data = ByteBuffer.wrap(bytes(key)).order(ByteOrder.LITTLE_ENDIAN).asShortBuffer()
    return ShortArray(data.remaining()).also { data.get(it) }
}

private fun JSONObject.coordinates(key: String): IntArray {
    val data = shorts(key)
    return IntArray(data.size) { data[it].toInt() }
}

private fun smooth(t: Double) = t * t * (3 - 2 * t)

// Clip tracks use monotone cubic interpolation. Driver factors use linear interpolation.
private class Curve(keys: JSONArray, cubic: Boolean) {
    private val times = DoubleArray(keys.length()) { keys.getJSONArray(it).getDouble(0) }
    private val values = DoubleArray(keys.length()) { keys.getJSONArray(it).getDouble(1) }
    private val tangents = if (cubic) DoubleArray(times.size) { i ->
        if (i == 0 || i == times.lastIndex) 0.0 else {
            val a = (values[i] - values[i - 1]) / (times[i] - times[i - 1])
            val b = (values[i + 1] - values[i]) / (times[i + 1] - times[i])
            if (a * b <= 0) 0.0 else 2 * a * b / (a + b)
        }
    } else null

    fun at(t: Double): Double {
        if (t <= times.first()) return values.first()
        if (t >= times.last()) return values.last()
        var i = 0
        while (t >= times[i + 1]) i++
        val h = times[i + 1] - times[i]
        val u = (t - times[i]) / h
        if (tangents == null) return values[i] + (values[i + 1] - values[i]) * u
        val u2 = u * u
        val u3 = u2 * u
        return (2 * u3 - 3 * u2 + 1) * values[i] +
            (u3 - 2 * u2 + u) * h * tangents[i] +
            (-2 * u3 + 3 * u2) * values[i + 1] +
            (u3 - u2) * h * tangents[i + 1]
    }
}

private class Track(json: JSONObject) {
    private val keys = json.optJSONArray("keys")?.let { Curve(it, true) }
    private val amplitude: Curve?
    private val frequency: Double
    private val phase: Double

    init {
        val osc = json.optJSONObject("osc")
        amplitude = osc?.let { Curve(it.getJSONArray("amp"), true) }
        frequency = 2 * PI * (osc?.getDouble("hz") ?: 0.0)
        phase = osc?.optDouble("phase", 0.0) ?: 0.0
    }

    fun at(t: Double, rest: Double): Double {
        val base = keys?.at(t) ?: rest
        return if (amplitude == null) base else base + amplitude.at(t) * sin(frequency * t + phase)
    }
}

private class Clip(json: JSONObject, names: List<String>) {
    val duration = json.getDouble("duration")
    val once = json.optBoolean("once")
    val tracks = names.map { json.getJSONObject("tracks").optJSONObject(it)?.let(::Track) }
    var stopped = 0.0
}

private class Factor(json: JSONArray, parameters: Map<String, Int>) {
    val index = parameters.getValue(json.getString(0))
    val curve = json.optJSONArray(1)?.let { Curve(it, false) }
}

private class Term(json: JSONArray, parameters: Map<String, Int>) {
    val coefficient = json.getDouble(0)
    val factors = Array(json.length() - 1) { Factor(json.getJSONArray(it + 1), parameters) }
}

private class Driver(json: JSONArray, parameters: Map<String, Int>) {
    private val terms = Array(json.length()) { Term(json.getJSONArray(it), parameters) }

    fun value(pose: DoubleArray): Double {
        var sum = 0.0
        for (term in terms) {
            var value = term.coefficient
            for (factor in term.factors) {
                val parameter = pose[factor.index]
                value *= factor.curve?.at(parameter) ?: parameter
                if (value == 0.0) break
            }
            sum += value
        }
        return sum
    }
}

private fun JSONObject.driver(key: String, parameters: Map<String, Int>) =
    optJSONArray(key)?.let { Driver(it, parameters) }

private class Matrix {
    var a = 0.0
    var b = 0.0
    var c = 0.0
    var d = 0.0
    var e = 0.0
    var f = 0.0

    fun x(x: Double, y: Double) = a * x + c * y + e
    fun y(x: Double, y: Double) = b * x + d * y + f
}

private class Follow(json: JSONObject, parameters: Map<String, Int>, matrices: Map<String, Matrix>) {
    val weight = Driver(json.getJSONArray("by"), parameters)
    val matrix = matrices.getValue(json.getString("bone"))
    val x = json.getJSONArray("point").getDouble(0)
    val y = json.getJSONArray("point").getDouble(1)
}

private class Bone(json: JSONObject, parameters: Map<String, Int>, matrices: Map<String, Matrix>) {
    private val matrix = matrices.getValue(json.getString("name"))
    private val parent = matrices[json.optString("parent")]
    private val x = json.getDouble("x")
    private val y = json.getDouble("y")
    private val rotation = json.driver("rot", parameters)
    private val scaleX = json.driver("sx", parameters)
    private val scaleY = json.driver("sy", parameters)
    private val translateX = json.driver("tx", parameters)
    private val translateY = json.driver("ty", parameters)
    private val follows = json.optJSONArray("follow").objects().map {
        Follow(it, parameters, matrices)
    }.toTypedArray()

    fun transform(pose: DoubleArray) {
        val angle = (rotation?.value(pose) ?: 0.0) * PI / 180
        val sx = scaleX?.value(pose) ?: 1.0
        val sy = scaleY?.value(pose) ?: 1.0
        var tx = translateX?.value(pose) ?: 0.0
        var ty = translateY?.value(pose) ?: 0.0
        for (follow in follows) {
            val weight = follow.weight.value(pose)
            if (weight == 0.0) continue
            tx += weight * (follow.matrix.x(follow.x, follow.y) - follow.x)
            ty += weight * (follow.matrix.y(follow.x, follow.y) - follow.y)
        }

        val cosine = cos(angle)
        val sine = sin(angle)
        val a = cosine * sx
        val b = sine * sx
        val c = -sine * sy
        val d = cosine * sy
        val e = x + tx - a * x - c * y
        val f = y + ty - b * x - d * y
        matrix.a = if (parent == null) a else parent.a * a + parent.c * b
        matrix.b = if (parent == null) b else parent.b * a + parent.d * b
        matrix.c = if (parent == null) c else parent.a * c + parent.c * d
        matrix.d = if (parent == null) d else parent.b * c + parent.d * d
        matrix.e = parent?.x(e, f) ?: e
        matrix.f = parent?.y(e, f) ?: f
    }
}

private class Morph(val driver: Driver, val xy: IntArray?, val uv: IntArray?) {
    var weight = 0.0

    fun mirrored() = Morph(driver, xy?.let { data ->
        IntArray(data.size) { if (it % 2 == 0) -data[it] else data[it] }
    }, uv)
}

private fun channel(value: Double) = (value * 255).roundToInt().coerceIn(0, 255)

private class Part(
    json: JSONObject,
    val from: Int,
    source: Part?,
    parameters: Map<String, Int>,
    matrices: Map<String, Matrix>,
) {
    val size: Int = source?.size ?: json.getInt("vertices")
    val triangles: ShortArray = source?.triangles ?: json.shorts("tri")
    val opacity = json.driver("opacity", parameters)
    val bones: Array<Matrix> = json.optJSONArray("bones")?.let { names ->
        Array(names.length()) { matrices.getValue(names.getString(it)) }
    } ?: requireNotNull(source).bones
    val weights: ByteArray = source?.weights ?: if (json.has("weights")) json.bytes("weights") else ByteArray(0)
    val tint: Int = source?.tint ?: json.optJSONArray("tint")?.let {
        (channel(it.getDouble(0)) shl 16) or (channel(it.getDouble(1)) shl 8) or channel(it.getDouble(2))
    } ?: 0xffffff
    val uv: ShortArray = source?.uv ?: json.shorts("uv")
    val xy: DoubleArray = if (source == null) {
        val data = json.shorts("xy")
        DoubleArray(data.size) { data[it].toDouble() }
    } else {
        val mirror = json.optDouble("mirror", 0.0) * 64
        DoubleArray(source.xy.size) { i ->
            if (i % 2 == 0) mirror - source.xy[i] else source.xy[i]
        }
    }
    val morphs: Array<Morph> = source?.morphs?.map { it.mirrored() }?.toTypedArray()
        ?: json.optJSONArray("morphs").objects().map {
            Morph(
                Driver(it.getJSONArray("by"), parameters),
                if (it.has("xy")) it.coordinates("xy") else null,
                if (it.has("uv")) it.coordinates("uv") else null,
            )
        }.toTypedArray()
}

class Engine(file: JSONObject, hidden: Set<String>) {
    private val parameters: Map<String, Int>
    private val resume = file.getJSONObject("params").has("along")
    private val rest: DoubleArray
    private val pose: DoubleArray
    private val held: DoubleArray
    private val clips: Map<String, Clip>
    private val transforms: Array<Bone>
    private val head: Matrix?
    private val parts: Array<Part>

    val vertices: FloatArray
    val textures: FloatArray
    val colors: IntArray
    val indices: ShortArray
    var count = 0
        private set

    init {
        val params = file.getJSONObject("params")
        val names = params.keyList()
        parameters = names.withIndex().associate { it.value to it.index }
        rest = DoubleArray(names.size) { params.getJSONObject(names[it]).getDouble("rest") }
        pose = rest.copyOf()
        held = rest.copyOf()
        val animations = file.getJSONObject("clips")
        clips = animations.keyList().associateWith { Clip(animations.getJSONObject(it), names) }
        val bones = file.getJSONArray("bones").objects()
        val matrices = bones.associate { it.getString("name") to Matrix() }
        head = matrices["head"]
        transforms = bones.map { Bone(it, parameters, matrices) }.toTypedArray()

        // Assign offsets before hiding parts so indices and mirrored sources remain stable.
        val made = mutableMapOf<String, Part>()
        var size = 0
        var capacity = 0
        for (json in file.getJSONArray("parts").objects()) {
            val source = if (json.has("like")) made.getValue(json.getString("like")) else null
            val part = Part(json, size, source, parameters, matrices)
            made[json.getString("name")] = part
            size += part.size
            capacity += part.triangles.size
        }
        parts = made.filterKeys { it !in hidden }.values.toTypedArray()
        vertices = FloatArray(size * 2)
        textures = FloatArray(size * 2)
        colors = IntArray(size) { -1 }
        indices = ShortArray(capacity)
    }

    private var active: Clip? = null
    private var time = 0.0
    private var blend = 0.0
    private var awakeTarget: Boolean? = null
    private var woke = 0.0
    private var care = 0.0
    private var startCare = 0.0
    private var careElapsed = 0.0
    private var wasStill = false

    internal fun parameter(name: String) = pose[parameters.getValue(name)]

    // The sign-in bubble follows the same bone point as the Flutter hill.
    fun headX() = head?.x(676.0, 190.0) ?: 676.0
    fun headY() = head?.y(676.0, 190.0) ?: 190.0

    private fun sample(clip: Clip, seconds: Double, mix: Double = 1.0) {
        val duration = clip.duration
        val t = if (clip.once) seconds.coerceIn(0.0, duration)
            else ((seconds % duration) + duration) % duration
        for (i in pose.indices) {
            val track = clip.tracks[i]
            val value = track?.at(t, rest[i]) ?: if (resume && active != null) held[i] else rest[i]
            pose[i] = held[i] + (value - held[i]) * mix
        }
    }

    private fun play(clip: Clip, delta: Double): Boolean {
        val previous = active
        if (previous !== clip) {
            if (resume) previous?.stopped = time
            pose.copyInto(held)
            blend = if (previous == null) 1.0 else 0.0
            time = if (resume && previous != null) clip.stopped else 0.0
            active = clip
        }
        val before = (time / clip.duration).toLong()
        time += delta
        blend = (blend + delta / 0.35).coerceAtMost(1.0)
        sample(clip, time, smooth(blend))
        return (time / clip.duration).toLong() > before
    }

    private fun mix(name: String, target: Double) {
        val i = parameters.getValue(name)
        pose[i] += (target - pose[i]) * care
    }

    private fun flap(since: Double, start: Double): Double {
        val t = (since - start) / 0.7
        return if (t > 0 && t < 1) 48 * sin(t * PI) else 0.0
    }

    private fun hill(delta: Double, still: Boolean, awake: Boolean, error: Boolean) {
        if (awake != awakeTarget || still != wasStill) {
            if (awakeTarget == null && awake) care = 1.0
            if (awake) woke = time
            awakeTarget = awake
            startCare = care
            careElapsed = 0.0
        }
        val target = if (awake) 1.0 else 0.0
        if (still) {
            care = target
        } else {
            time += delta
            careElapsed += delta
            val duration = if (awake) 0.42 else 0.6
            care = startCare + (target - startCare) * smooth((careElapsed / duration).coerceAtMost(1.0))
        }
        sample(clips.getValue("rest"), if (still) 3.0 else time * 0.8)
        val idle = if (still) 0.0 else time
        val since = if (still) 0.0 else time - woke
        val blink = since % 3.7
        mix("gait", 0.53)
        mix("head", -7 + 0.8 * sin(2 * PI * idle * 0.2))
        mix("turn", 0.35)
        mix("gazeY", -2.6)
        mix("smile", if (error) 0.2 else 1.0)
        mix("blink", if (blink > 3.3) sin((blink - 3.3) / 0.4 * PI) else 0.0)
        mix("wing", flap(since, 0.2) + flap(since, 1.9))
        mix("breath", 0.5 + 0.5 * sin(2 * PI * idle * 0.24))
    }

    fun tick(clip: String, delta: Double, still: Boolean, awake: Boolean?, error: Boolean): Boolean {
        val loop = when {
            awake != null -> {
                active = null
                hill(delta, still, awake, error)
                false
            }
            still -> {
                active = null
                if (clip == "cheer") sample(clips.getValue(clip), 1.1) else rest.copyInto(pose)
                false
            }
            else -> play(clips.getValue(clip), delta)
        }
        if (awake == null) {
            awakeTarget = null
            care = 0.0
        }
        wasStill = still
        update()
        return loop
    }

    private fun update() {
        for (bone in transforms) bone.transform(pose)
        count = 0
        for (part in parts) {
            val opacity = part.opacity?.value(pose)?.coerceIn(0.0, 1.0) ?: 1.0
            if (opacity < 0.003) continue
            val color = (channel(opacity) shl 24) or part.tint
            for (morph in part.morphs) morph.weight = morph.driver.value(pose)
            for (i in 0 until part.size) {
                val offset = i * 2
                var x = part.xy[offset]
                var y = part.xy[offset + 1]
                var u = (part.uv[offset].toInt() and 0xffff).toDouble()
                var v = (part.uv[offset + 1].toInt() and 0xffff).toDouble()
                for (morph in part.morphs) {
                    val weight = morph.weight
                    if (abs(weight) <= 1e-4) continue
                    if (morph.xy != null) {
                        x += weight * morph.xy[offset]
                        y += weight * morph.xy[offset + 1]
                    }
                    if (morph.uv != null) {
                        u += weight * morph.uv[offset]
                        v += weight * morph.uv[offset + 1]
                    }
                }
                x /= 32
                y /= 32
                var transformedX = 0.0
                var transformedY = 0.0
                var total = 0
                for (b in part.bones.indices) {
                    val weight = if (part.bones.size == 1) 1
                        else part.weights[i * part.bones.size + b].toInt() and 0xff
                    if (weight == 0) continue
                    val matrix = part.bones[b]
                    transformedX += weight * matrix.x(x, y)
                    transformedY += weight * matrix.y(x, y)
                    total += weight
                }
                val index = part.from + i
                vertices[index * 2] = (transformedX / total).toFloat()
                vertices[index * 2 + 1] = (transformedY / total).toFloat()
                textures[index * 2] = (u / 32).toFloat()
                textures[index * 2 + 1] = (v / 32).toFloat()
                colors[index] = color
            }
            for (triangle in part.triangles) indices[count++] = (part.from + triangle).toShort()
        }
        indices.fill(0, count)
    }
}
