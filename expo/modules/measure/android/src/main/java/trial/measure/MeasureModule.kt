package trial.measure

import expo.modules.kotlin.modules.Module
import expo.modules.kotlin.modules.ModuleDefinition
import expo.modules.kotlin.functions.Queues

class MeasureModule : Module() {
    private var meter: Meter? = null
    private fun instance() = meter ?: Meter(checkNotNull(appContext.currentActivity)).also { meter = it }
    override fun definition() = ModuleDefinition {
        Name("Measure")
        AsyncFunction("ready") { instance().ready() }.runOnQueue(Queues.MAIN)
        AsyncFunction("start") { pause: Boolean -> instance().start(pause) }.runOnQueue(Queues.MAIN)
        AsyncFunction("finish") { instance().finish() }.runOnQueue(Queues.MAIN)
        AsyncFunction("stop") { meter?.stop() }.runOnQueue(Queues.MAIN)
        OnActivityEntersBackground { meter?.stop() }
        OnActivityDestroys { meter?.close(); meter = null }
    }
}
