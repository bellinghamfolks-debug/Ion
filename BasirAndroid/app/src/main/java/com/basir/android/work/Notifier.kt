package com.basir.android.work

import android.app.Notification
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.basir.android.BasirApplication
import com.basir.android.R
import com.basir.android.data.BasirJob
import com.basir.android.data.JobStatus
import com.basir.android.ui.MainActivity
import java.text.DateFormat
import java.util.Date
import java.util.Locale

/** The task's one ongoing notification (Android's "live activity") and its final notice. */
object Notifier {
    fun progressId(job: BasirJob) = job.id.hashCode()
    private fun resultId(job: BasirJob) = job.id.hashCode() + 1

    private fun openApp(context: Context, job: BasirJob): PendingIntent {
        val intent = Intent(context, MainActivity::class.java)
            .putExtra(MainActivity.EXTRA_JOB, job.id)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        return PendingIntent.getActivity(context, job.id.hashCode(), intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    fun clock(millis: Long): String =
        DateFormat.getTimeInstance(DateFormat.SHORT, Locale("ar")).format(Date(millis))

    /** One sentence: stage, page, percent, and the expected finish when known. */
    fun statusSentence(job: BasirJob): String = buildString {
        when (job.status) {
            JobStatus.UPLOADING -> if (job.detail == "video_compressing") append("جارٍ تصغير الفيديو قبل إرساله")
                else append("جارٍ رفع الملف، ${job.percent} بالمئة")
            JobStatus.PROCESSING -> {
                append(when (job.options.operation) {
                    com.basir.android.data.Operation.DESCRIBE_VIDEO -> "جارٍ مشاهدة الفيديو ووصفه"
                    com.basir.android.data.Operation.SUMMARIZE -> "جارٍ التلخيص"
                    else -> "جارٍ القراءة"
                })
                if (job.total > 0) append(if (job.options.operation.makesWord) "، الصفحة ${job.current} من ${job.total}" else "، الجزء ${job.current} من ${job.total}")
                append("، ${job.percent} بالمئة")
                job.estimatedFinishAt?.let { append("، يُتوقع الانتهاء نحو الساعة ${clock(it * 1000)}") }
            }
            JobStatus.DOWNLOADING -> {
                if (job.detail == "compact_preparing") append("الخادم يجهّز نسخة أصغر بالنص نفسه")
                else append("جارٍ تنزيل النتيجة، ${job.percent} بالمئة")
            }
            else -> append(job.status.arabic)
        }
    }

    fun progress(context: Context, job: BasirJob): Notification =
        NotificationCompat.Builder(context, BasirApplication.CHANNEL_PROGRESS)
            .setSmallIcon(R.drawable.ic_launcher_foreground)
            .setContentTitle(job.sourceName)
            .setContentText(statusSentence(job))
            .setStyle(NotificationCompat.BigTextStyle().bigText(statusSentence(job)))
            .setProgress(100, job.percent.coerceIn(0, 100), job.percent <= 0)
            .setOngoing(true)
            .setOnlyAlertOnce(true)
            .setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_PROGRESS)
            .setContentIntent(openApp(context, job))
            .setForegroundServiceBehavior(NotificationCompat.FOREGROUND_SERVICE_IMMEDIATE)
            .build()

    fun finished(context: Context, job: BasirJob) {
        val text = when (job.status) {
            JobStatus.COMPLETED -> when (job.options.operation) {
                com.basir.android.data.Operation.SUMMARIZE -> "الملخص جاهز في «ملفاتي»."
                com.basir.android.data.Operation.DESCRIBE_VIDEO -> "وصف الفيديو جاهز. افتحه للاستماع أو للمشاهدة مع الوصف."
                else -> "ملف Word جاهز في «ملفاتي». ${job.quality?.summarySentence() ?: ""}"
            }
            JobStatus.PARTIAL -> "الملف جاهز، وتعذّرت قراءة بعض الصفحات. افتح بصير لإعادة محاولتها."
            JobStatus.FAILED -> (job.error ?: "لم تكتمل المهمة.") + " افتح بصير لإعادة المحاولة."
            else -> return
        }
        val notification = NotificationCompat.Builder(context, BasirApplication.CHANNEL_RESULTS)
            .setSmallIcon(R.drawable.ic_launcher_foreground)
            .setContentTitle(job.sourceName)
            .setContentText(text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(text))
            .setAutoCancel(true)
            .setCategory(NotificationCompat.CATEGORY_STATUS)
            .setContentIntent(openApp(context, job))
            .build()
        runCatching { NotificationManagerCompat.from(context).notify(resultId(job), notification) }
    }

    fun test(context: Context) {
        val notification = NotificationCompat.Builder(context, BasirApplication.CHANNEL_RESULTS)
            .setSmallIcon(R.drawable.ic_launcher_foreground)
            .setContentTitle("بصير")
            .setContentText("هذا إشعار تجريبي. ستصلك إشعارات المهام بهذا الشكل.")
            .setAutoCancel(true)
            .build()
        runCatching { NotificationManagerCompat.from(context).notify(42, notification) }
    }
}
