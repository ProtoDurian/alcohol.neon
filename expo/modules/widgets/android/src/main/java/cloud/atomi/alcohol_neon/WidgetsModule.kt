package cloud.atomi.alcohol_neon

import android.content.Context
import expo.modules.kotlin.modules.Module
import expo.modules.kotlin.modules.ModuleDefinition

/** What the app writes for the home widgets and the "Next up" notification. */
class WidgetsModule : Module() {
    private val context: Context
        get() = requireNotNull(appContext.reactContext).applicationContext

    override fun definition() = ModuleDefinition {
        Name("NeonWidgets")

        // A null value removes its key; the widgets redraw afterwards.
        AsyncFunction("save") { values: Map<String, String?> ->
            val edit = context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE).edit()
            for ((key, value) in values) {
                if (value == null) edit.remove(key) else edit.putString(key, value)
            }
            edit.commit()
            TodayWidgets.refreshAll(context)
        }

        AsyncFunction("showNextUp") { values: Map<String, Any?> -> NextUpNotification.show(context, values) }

        AsyncFunction("endNextUp") { NextUpNotification.end(context) }
    }
}
