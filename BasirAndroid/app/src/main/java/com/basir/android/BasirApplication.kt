package com.basir.android

import android.app.Application
import android.app.NotificationChannel
import android.app.NotificationManager
import com.basir.android.data.JobStore
import com.basir.android.util.DiagnosticLog

class BasirApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        JobStore.init(this)
        var lastWidget = ""
        JobStore.onChange = {
            // Only when what the widget says changes (not on every byte of a download).
            val text = com.basir.android.widget.StatusWidget.text()
            if (text != lastWidget) { lastWidget = text; com.basir.android.widget.StatusWidget.refresh(this) }
        }
        DiagnosticLog.init(this)
        DiagnosticLog.global("APP launched")
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_PROGRESS, getString(R.string.channel_progress), NotificationManager.IMPORTANCE_LOW)
                .apply { description = "تقدم التحويل والتنزيل"; setShowBadge(false) }
        )
        manager.createNotificationChannel(
            NotificationChannel(CHANNEL_RESULTS, getString(R.string.channel_results), NotificationManager.IMPORTANCE_HIGH)
                .apply { description = "إشعار عند اكتمال المهمة أو تعثرها" }
        )
    }

    companion object {
        const val CHANNEL_PROGRESS = "basir_progress"
        const val CHANNEL_RESULTS = "basir_results"
    }
}
