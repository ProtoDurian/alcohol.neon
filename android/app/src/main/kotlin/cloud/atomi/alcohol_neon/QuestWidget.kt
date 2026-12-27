package cloud.atomi.alcohol_neon

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject

/**
 * The friend quest widget: the quest that needs you most (written by the app's
 * WidgetService.syncQuest as `quest_widget`), its streak number, today's faces
 * and one action. Check in completes the quest habit through the same
 * WidgetActionReceiver as the Today widgets. Never distance or Strava.
 */
object QuestWidgets {
    private const val PREFS = "HomeWidgetPreferences"
    private const val QUEST = "quest_widget"
    private const val TODAY = "today_schedule"
    private const val WIDE_DP = 200

    data class Face(val letter: String, val done: Boolean)
    data class Quest(
        val id: String, val name: String, val streak: Int, val done: Boolean,
        val versionId: String?, val faces: List<Face>,
    )

    private fun load(context: Context): Quest? {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        return try {
            val j = JSONObject(prefs.getString(QUEST, null) ?: return null)
            val versionId = j.optString("versionId").ifEmpty { null }
            val faces = j.optJSONArray("faces")
            val list = (0 until (faces?.length() ?: 0)).map {
                val f = faces!!.getJSONObject(it)
                Face(f.optString("l"), f.optBoolean("d"))
            }
            Quest(
                j.getString("id"), j.optString("name"), j.optInt("streak"),
                j.optBoolean("done") || doneToday(prefs.getString(TODAY, null), versionId),
                versionId, list,
            )
        } catch (_: Exception) {
            null
        }
    }

    /** A Check in from a widget marks the habit done in today's schedule. */
    private fun doneToday(raw: String?, versionId: String?): Boolean {
        if (raw == null || versionId == null) return false
        return try {
            val items = JSONObject(raw).optJSONArray("items") ?: return false
            (0 until items.length()).any {
                val i = items.getJSONObject(it)
                i.optString("id") == versionId && i.optBoolean("done")
            }
        } catch (_: Exception) {
            false
        }
    }

    fun refreshAll(context: Context) {
        val mgr = AppWidgetManager.getInstance(context)
        for (id in mgr.getAppWidgetIds(ComponentName(context, QuestWidget::class.java))) {
            val width = mgr.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
            mgr.updateAppWidget(id, draw(context, width == 0 || width >= WIDE_DP))
        }
    }

    private fun openQuest(context: Context, id: String?) = PendingIntent.getActivity(
        context, (id ?: "").hashCode(),
        if (id == null) context.packageManager.getLaunchIntentForPackage(context.packageName)
        else Intent(context, MainActivity::class.java)
            .setAction(Intent.ACTION_VIEW)
            .setData(Uri.parse("${context.packageName}://quest?id=${Uri.encode(id)}"))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    private fun checkIn(context: Context, versionId: String) = PendingIntent.getBroadcast(
        context, versionId.hashCode(),
        Intent(context, WidgetActionReceiver::class.java)
            .setAction(TodayWidgets.COMPLETE)
            .putExtra("versionId", versionId),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )

    private val faceIds = intArrayOf(R.id.face0, R.id.face1, R.id.face2, R.id.face3)

    private fun draw(context: Context, wide: Boolean): RemoteViews {
        val views = RemoteViews(
            context.packageName,
            if (wide) R.layout.widget_quest_wide else R.layout.widget_quest,
        )
        val q = load(context)
        views.setOnClickPendingIntent(R.id.root, openQuest(context, q?.id))
        if (q == null) {
            views.setTextViewText(R.id.name, "No quest today")
            views.setTextViewText(R.id.streak, "")
            views.setViewVisibility(R.id.check_in, View.GONE)
            views.setViewVisibility(R.id.done, View.GONE)
            for (f in faceIds) views.setViewVisibility(f, View.GONE)
            return views
        }
        views.setTextViewText(R.id.name, q.name)
        views.setTextViewText(R.id.streak, q.streak.toString())
        views.setContentDescription(R.id.streak, "${q.streak} in a row")
        faceIds.forEachIndexed { i, id ->
            val f = q.faces.getOrNull(i)
            if (f == null) {
                views.setViewVisibility(id, View.GONE)
            } else {
                views.setViewVisibility(id, View.VISIBLE)
                views.setTextViewText(id, f.letter)
                views.setInt(
                    id, "setBackgroundResource",
                    if (f.done) R.drawable.quest_face_done else R.drawable.quest_face_open,
                )
            }
        }
        val canCheck = !q.done && q.versionId != null
        views.setViewVisibility(R.id.done, if (q.done) View.VISIBLE else View.GONE)
        views.setViewVisibility(R.id.check_in, if (q.done) View.GONE else View.VISIBLE)
        views.setOnClickPendingIntent(
            R.id.check_in,
            if (canCheck) checkIn(context, q.versionId!!) else openQuest(context, q.id),
        )
        return views
    }
}

/** The friend quest widget: square or wide. */
class QuestWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, mgr: AppWidgetManager, ids: IntArray) =
        QuestWidgets.refreshAll(context)

    /** Resized: the wide layout has the "Check in" button, the square a ring. */
    override fun onAppWidgetOptionsChanged(context: Context, mgr: AppWidgetManager, id: Int, options: Bundle) =
        QuestWidgets.refreshAll(context)
}
