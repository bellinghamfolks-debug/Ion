package com.basir.android.ui

import android.content.ContentResolver
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import androidx.core.content.FileProvider
import com.basir.android.data.BasirJob
import com.basir.android.data.JobStatus
import com.basir.android.data.JobStore
import com.basir.android.data.Settings
import com.basir.android.data.TaskOptions
import com.basir.android.net.BasirApi
import com.basir.android.util.DiagnosticLog
import com.basir.android.work.ConversionWorker
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.util.UUID

/** What the screens can do: start, cancel, retry, delete, share and export. */
object Actions {
    private val documents = setOf("pdf", "jpg", "jpeg", "png", "heic", "webp", "pptx", "docx", "mp3", "m4a", "wav", "aac", "ogg", "opus")
    val videos = setOf("mp4", "mov", "3gp", "webm", "mkv", "m4v")

    fun displayName(resolver: ContentResolver, uri: Uri): String =
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) c.getString(0) else null
        } ?: uri.lastPathSegment?.substringAfterLast('/') ?: "ملف"

    /** Copies the chosen file into Basir's own storage and starts the task. */
    suspend fun start(context: Context, uri: Uri, options: TaskOptions): Result<String> = withContext(Dispatchers.IO) {
        runCatching {
            val name = displayName(context.contentResolver, uri)
            val ext = name.substringAfterLast('.', "").lowercase()
            val video = options.operation == com.basir.android.data.Operation.DESCRIBE_VIDEO
            if (video) require(ext in videos) { "اختر ملف فيديو، مثل MP4." }
            else require(ext in documents) { "هذا النوع من الملفات غير مدعوم. اختر PDF أو صورة أو عرضًا تقديميًا أو تسجيلًا صوتيًا." }
            val id = UUID.randomUUID().toString().uppercase()
            val dir = File(context.filesDir, "sources").apply { mkdirs() }
            val copy = File(dir, "$id.$ext")
            context.contentResolver.openInputStream(uri)!!.use { input -> copy.outputStream().use { input.copyTo(it) } }
            require(copy.length() > 0) { "الملف فارغ." }
            if (video) {
                if (copy.length() > 4L * 1024 * 1024 * 1024) { copy.delete(); error("الفيديو أكبر من 4 جيجابايت.") }
            } else if (copy.length() > 400L * 1024 * 1024) { copy.delete(); error("حجم الملف أكبر من 400 ميجابايت.") }
            var opts = options
            if (video) {
                val seconds = com.basir.android.media.VideoCompressor.durationSeconds(copy)
                if (seconds != null && seconds > 3600 + 90) { copy.delete(); error("الفيديو أطول من ساعة. اختر فيديو حتى ساعة واحدة.") }
                opts = opts.copy(mediaSeconds = seconds?.coerceIn(1, 5400))
            }
            register(context, id, copy, name, opts)
        }
    }

    /** Starts a task on a file Basir made itself (a PDF from photos, a summary request, a YouTube link). */
    suspend fun startFile(context: Context, file: File, name: String, options: TaskOptions): Result<String> =
        withContext(Dispatchers.IO) {
            runCatching {
                val id = UUID.randomUUID().toString().uppercase()
                val dir = File(context.filesDir, "sources").apply { mkdirs() }
                val copy = File(dir, "$id.${file.extension}")
                if (file.parentFile == dir) file.renameTo(copy) else file.copyTo(copy, overwrite = true)
                register(context, id, copy, name, options)
            }
        }

    private fun register(context: Context, id: String, copy: File, name: String, options: TaskOptions): String {
        JobStore.add(BasirJob(id = id, sourcePath = copy.absolutePath, sourceName = name,
            sourceBytes = copy.length(), options = options))
        DiagnosticLog.job(id, "SESSION START name=$name bytes=${copy.length()} op=${options.operation.wire} mode=${options.encodedMode}")
        ConversionWorker.enqueue(context, id, Settings(context).wifiOnly)
        return id
    }

    fun retry(context: Context, job: BasirJob) {
        JobStore.update(job.id) { it.copy(status = JobStatus.QUEUED, error = null) }
        ConversionWorker.enqueue(context, job.id, Settings(context).wifiOnly)
    }

    suspend fun cancel(context: Context, job: BasirJob) {
        ConversionWorker.cancel(context, job.id)
        JobStore.update(job.id) { it.copy(status = JobStatus.CANCELLED) }
        Settings(context).clientToken?.let { token -> runCatching { BasirApi(token).cancel(job.requestId) } }
        DiagnosticLog.job(job.id, "USER cancelled")
    }

    fun delete(context: Context, job: BasirJob, deleteResult: Boolean) {
        ConversionWorker.cancel(context, job.id)
        if (deleteResult) {
            job.resultPath?.let { File(it).delete() }
            job.dataPath?.let { File(it).delete() }
            File(job.sourcePath).delete()
        }
        JobStore.remove(job.id)
    }

    /** Deletes finished results older than the person chose to keep. */
    fun purgeOld(context: Context) {
        val days = Settings(context).keepDays
        if (days <= 0) return
        val cutoff = System.currentTimeMillis() - days * 86_400_000L
        JobStore.jobs.value.filter { it.status.isFinished && it.updatedAt < cutoff }.forEach { delete(context, it, true) }
    }

    /** Starts any task left queued (after a restart or a lost connection). */
    fun resumeQueued(context: Context) {
        val wifiOnly = Settings(context).wifiOnly
        JobStore.jobs.value.filter { it.status == JobStatus.QUEUED || it.status == JobStatus.WAITING_NETWORK }
            .forEach { ConversionWorker.enqueue(context, it.id, wifiOnly) }
    }

    fun shareFile(context: Context, file: File, mime: String = "application/vnd.openxmlformats-officedocument.wordprocessingml.document") {
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.files", file)
        val intent = Intent(Intent.ACTION_SEND).setType(mime).putExtra(Intent.EXTRA_STREAM, uri)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        context.startActivity(Intent.createChooser(intent, "مشاركة").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    fun openWith(context: Context, file: File) {
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.files", file)
        val intent = Intent(Intent.ACTION_VIEW).setDataAndType(uri,
            "application/vnd.openxmlformats-officedocument.wordprocessingml.document")
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        context.startActivity(Intent.createChooser(intent, "فتح باستخدام").addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    fun exportTo(context: Context, file: File, target: Uri) {
        context.contentResolver.openOutputStream(target)?.use { out -> file.inputStream().use { it.copyTo(out) } }
    }

    /** One file: the task, its log and the app-wide log, ready to share. */
    fun diagnosticReport(context: Context, job: BasirJob): File {
        val dir = File(context.cacheDir, "shared").apply { mkdirs() }
        val file = File(dir, "تقرير بصير - ${job.sourceName.substringBeforeLast('.')}.txt")
        val text = buildString {
            appendLine("=== تقرير بصير التشخيصي (أندرويد) ===")
            appendLine("المهمة: ${job.sourceName} | رقم التطبيق: ${job.id} | رقم الخادم: ${job.serverJobId ?: "لا يوجد"}")
            appendLine("الحالة: ${job.status} | النسبة: ${job.percent} | الخطأ: ${job.error ?: "لا يوجد"}")
            appendLine()
            appendLine("=== سجل المهمة ===")
            appendLine(DiagnosticLog.read(DiagnosticLog.jobFile(job.id)))
            appendLine("=== السجل العام (آخر 3000 سطر) ===")
            appendLine(DiagnosticLog.read(DiagnosticLog.globalFile()).lines().takeLast(3000).joinToString("\n"))
        }
        file.writeText(text)
        return file
    }
}
