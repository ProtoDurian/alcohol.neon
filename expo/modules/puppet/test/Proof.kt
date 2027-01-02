package trial.puppet

import java.io.File
import kotlin.math.abs
import kotlin.math.max
import org.json.JSONArray
import org.json.JSONObject

private fun rig(pose: String) = JSONObject(File("expo/assets/wisp-$pose.puppet.json").readText())

private fun fixtures(pose: String, aspect: Double, vararg clips: String) {
    val file = rig(pose)
    val stage = file.getJSONObject("stage")
    check(abs(stage.getDouble("w") / stage.getDouble("h") - aspect) < 1e-6)
    check(file.getJSONObject("clips").keys().asSequence().toSet() == clips.toSet())

    val cases = JSONArray(File("test/fixtures/puppet/wisp-$pose.expected.json").readText())
    val engine = Engine(file, emptySet())
    var worst = 0.0
    for (i in 0 until cases.length()) {
        val frame = cases.getJSONObject(i)
        val clip = frame.getString("clip")
        val time = frame.getDouble("t")
        // Start each sample from rest so earlier clips cannot contribute held parameters.
        engine.tick(clip, 0.0, true, null, false)
        engine.tick(clip, time, false, null, false)
        check(engine.count == frame.getInt("count")) { "$pose $clip at $time, count ${engine.count}" }
        check(engine.count % 3 == 0)
        for (j in 0 until engine.count) {
            check((engine.indices[j].toInt() and 0xffff) < engine.colors.size)
        }
        for (j in engine.count until engine.indices.size) check(engine.indices[j] == 0.toShort())
        val points = frame.getJSONArray("points")
        for (j in 0 until points.length()) {
            val point = points.getJSONArray(j)
            val offset = point.getInt(0) * 2
            worst = max(worst, abs(engine.vertices[offset] - point.getDouble(1)))
            worst = max(worst, abs(engine.vertices[offset + 1] - point.getDouble(2)))
            worst = max(worst, abs(engine.textures[offset] - point.getDouble(3)))
            worst = max(worst, abs(engine.textures[offset + 1] - point.getDouble(4)))
        }
    }
    println("$pose ${cases.length()} frames, worst error $worst")
    check(worst < 0.01)
}

private fun playback() {
    val file = rig("hanging")
    val engine = Engine(file, emptySet())
    engine.tick("climb", 10.0, false, null, false)
    val along = engine.parameter("along")
    check(along > 0.2)
    repeat(20) {
        engine.tick("swing", 0.1, false, null, false)
        check(abs(engine.parameter("along") - along) < 0.01)
    }
    engine.tick("climb", 0.1, false, null, false)
    check(abs(engine.parameter("along") - along) < 0.01)
    engine.tick("climb", 3.0, false, null, false)
    check(engine.parameter("along") > along + 0.05)
    check(!engine.tick("swing", 1.0, true, null, false))
    val params = file.getJSONObject("params")
    for (name in params.keys()) {
        check(engine.parameter(name) == params.getJSONObject(name).getDouble("rest"))
    }

    val sitting = Engine(rig("sitting"), emptySet())
    check(!sitting.tick("cheer", 3.9, false, null, false))
    check(sitting.tick("cheer", 0.1, false, null, false))
    check(!sitting.tick("cheer", 0.1, false, null, false))
    sitting.tick("wave", 0.4, false, null, false)
    check(!sitting.tick("cheer", 0.4, false, null, false))
    val restarted = Engine(rig("sitting"), emptySet())
    restarted.tick("cheer", 0.4, false, null, false)
    check(sitting.vertices.contentEquals(restarted.vertices))
    check(!sitting.tick("cheer", 10.0, true, null, false))
    val sample = Engine(rig("sitting"), emptySet())
    sample.tick("cheer", 1.1, false, null, false)
    check(sitting.count == sample.count)
    check(sitting.indices.contentEquals(sample.indices))
    for (j in 0 until sitting.count) {
        val index = sitting.indices[j].toInt()
        check(sitting.colors[index] == sample.colors[index])
        for (offset in index * 2..index * 2 + 1) {
            check(sitting.vertices[offset] == sample.vertices[offset])
            check(sitting.textures[offset] == sample.textures[offset])
        }
    }
}

private fun hill() {
    val file = rig("crawling")
    val engine = Engine(file, emptySet())
    val rest = Engine(file, emptySet())
    engine.tick("rest", 1.0, true, false, false)
    rest.tick("rest", 3.0, false, null, false)
    check(engine.vertices.contentEquals(rest.vertices))
    engine.tick("rest", 1.0, true, true, true)
    check(engine.parameter("head") == -7.0)
    check(engine.parameter("wing") == 0.0)
    check(engine.parameter("blink") == 0.0)
    check(engine.parameter("breath") == 0.5)
    check(abs(engine.parameter("smile") - 0.2) < 1e-9)

    val waking = Engine(file, emptySet())
    waking.tick("rest", 0.0, false, false, false)
    waking.tick("rest", 0.21, false, true, false)
    val idle = Engine(file, emptySet())
    idle.tick("rest", 0.21 * 0.8, false, null, false)
    check(abs(waking.parameter("smile") - (idle.parameter("smile") + 1) / 2) < 1e-9)
    waking.tick("rest", 0.34, false, true, false)
    check(abs(waking.parameter("wing") - 48) < 1e-9)
    waking.tick("rest", 1.7, false, true, false)
    check(abs(waking.parameter("wing") - 48) < 1e-9)
    waking.tick("rest", 1.25, false, true, false)
    check(abs(waking.parameter("blink") - 1) < 1e-9)
    waking.tick("rest", 0.6, false, false, false)
    val sleeping = Engine(file, emptySet())
    sleeping.tick("rest", 4.1 * 0.8, false, null, false)
    check(waking.vertices.contentEquals(sleeping.vertices))
}

private fun hiddenParts() {
    val file = rig("hanging")
    val hidden = setOf("branch0", "branch1", "branch2", "wingFar", "bug", "wingNear")
    val full = Engine(file, emptySet())
    val filtered = Engine(file, hidden)
    full.tick("swing", 0.0, false, null, false)
    filtered.tick("swing", 0.0, false, null, false)
    val parts = file.getJSONArray("parts")
    var start = 0
    var end = 0
    for (i in 0 until parts.length()) {
        val part = parts.getJSONObject(i)
        val name = part.getString("name")
        if (name.startsWith("branch")) start += part.getInt("vertices")
        if (name !in hidden) end += part.getInt("vertices")
    }
    end += start
    val visible = full.indices.take(full.count).filter { it.toInt() in start until end }
    check(filtered.indices.take(filtered.count) == visible)
    for (index in visible) {
        val i = index.toInt()
        check(filtered.colors[i] == full.colors[i])
        check(filtered.vertices[i * 2] == full.vertices[i * 2])
        check(filtered.vertices[i * 2 + 1] == full.vertices[i * 2 + 1])
    }
}

private fun timing(pose: String, clip: String, awake: Boolean? = null) {
    val engine = Engine(rig(pose), emptySet())
    repeat(1000) { engine.tick(clip, 1.0 / 60, false, awake, false) }
    val elapsed = LongArray(1500) {
        val start = System.nanoTime()
        engine.tick(clip, 1.0 / 60, false, awake, false)
        System.nanoTime() - start
    }
    elapsed.sort()
    val median = elapsed[elapsed.size / 2] / 1e6
    val p95 = elapsed[elapsed.size * 95 / 100] / 1e6
    println("$pose $clip JVM tick median %.3f ms, p95 %.3f ms".format(median, p95))
}

fun main() {
    fixtures("sitting", 1.0, "dream", "flight", "wave", "sway", "cheer", "sleepy")
    fixtures("crawling", 860.0 / 540, "crawl", "rest", "nap")
    fixtures("hanging", 776.0 / 484, "climb", "swing", "nap")
    playback()
    hill()
    hiddenParts()
    println("Playback, still poses, hill and hidden parts passed")
    timing("sitting", "cheer")
    timing("crawling", "crawl")
    timing("crawling", "rest", true)
    timing("hanging", "climb")
}
