package com.basir.android.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import com.basir.android.R
import com.basir.android.data.JobStore
import com.basir.android.ui.MainActivity
import com.basir.android.work.Notifier

/** A home-screen card: the task in progress (stage and percent in tens), or the latest result. */
class StatusWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) = refresh(context)

    companion object {
        fun text(): String {
            val jobs = JobStore.jobs.value
            val active = jobs.firstOrNull { it.status.isActive }
            return when {
                active != null -> "${active.sourceName}\n" + Notifier.statusSentence(active.copy(percent = active.percent / 10 * 10))
                    .substringBefore("، يُتوقع") + if (jobs.count { it.status.isActive } > 1) "\nومهام أخرى: ${jobs.count { it.status.isActive } - 1}" else ""
                jobs.isNotEmpty() -> "آخر مهمة: ${jobs.first().sourceName}\n${jobs.first().status.arabic}"
                else -> "لا توجد مهام. انقر لبدء مهمة جديدة."
            }
        }

        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, StatusWidget::class.java))
            if (ids.isEmpty()) return
            val open = PendingIntent.getActivity(context, 7, Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK), PendingIntent.FLAG_IMMUTABLE)
            val describe = PendingIntent.getActivity(context, 8, Intent(context, MainActivity::class.java)
                .putExtra(MainActivity.EXTRA_ROUTE, "tool/image").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
            val views = RemoteViews(context.packageName, R.layout.widget_status).apply {
                setTextViewText(R.id.widget_text, text())
                setOnClickPendingIntent(R.id.widget_text, open)
                setOnClickPendingIntent(R.id.widget_describe, describe)
            }
            manager.updateAppWidget(ids, views)
        }
    }
}
