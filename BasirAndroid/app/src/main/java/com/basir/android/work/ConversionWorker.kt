package com.basir.android.work

import android.content.Context
import android.content.pm.ServiceInfo
import android.os.Build
import androidx.work.BackoffPolicy
import androidx.work.Constraints
import androidx.work.CoroutineWorker
import androidx.work.ExistingWorkPolicy
import androidx.work.ForegroundInfo
import androidx.work.NetworkType
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.OutOfQuotaPolicy
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import com.basir.android.data.BasirJob
import com.basir.android.data.JobStatus
import com.basir.android.data.JobStore
import com.basir.android.data.QualityReport
import com.basir.android.data.Settings
import com.basir.android.net.BasirApi
import com.basir.android.net.ServerException
import com.basir.android.util.DiagnosticLog
import com.basir.android.util.Hashing
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import java.io.File
import java.io.IOException
import java.util.concurrent.TimeUnit

/**
 * Runs one task end to end in the background: upload, follow the server,
 * download (resumable), verify and save. Android keeps it running with the
 * phone locked; a lost connection or a temporary server fault is retried by
 * WorkManager with backoff, continuing from where it stopped.
 */
class ConversionWorker(context: Context, params: WorkerParameters) : CoroutineWorker(context, params) {
    private val jobId = params.inputData.getString(KEY_JOB)!!
    private val settings = Settings(context)

    private fun log(event: String) = DiagnosticLog.job(jobId, event)

    private suspend fun publish(change: (BasirJob) -> BasirJob) {
        JobStore.update(jobId, change)
        JobStore.get(jobId)?.let { setForeground(foreground(it)) }
    }

    private fun foreground(job: BasirJob): ForegroundInfo {
        val notification = Notifier.progress(applicationContext, job)
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            ForegroundInfo(Notifier.progressId(job), notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_DATA_SYNC)
        } else ForegroundInfo(Notifier.progressId(job), notification)
    }

    override suspend fun getForegroundInfo(): ForegroundInfo = foreground(JobStore.get(jobId)!!)

    override suspend fun doWork(): Result {
        val job = JobStore.get(jobId) ?: return Result.failure()
        if (job.status == JobStatus.CANCELLED || job.status.isFinished && job.resultPath != null) return Result.success()
        val token = settings.clientToken ?: return fail("لم يُدخل مفتاح الوصول إلى الخادم. أدخله من الإعدادات.")
        val api = BasirApi(token)
        log("WORK start attempt=$runAttemptCount status=${job.status} server=${job.serverJobId}")
        return try {
            var serverJob = job.serverJobId
            if (serverJob == null) {
                serverJob = uploadAndCommit(api, job)
            }
            val final = follow(api, serverJob)
            if (!final.hasResult) {
                return fail(final.error ?: "لم تكتمل المهمة على الخادم.")
            }
            when (job.options.operation) {
                com.basir.android.data.Operation.SUMMARIZE -> finishSummary(api, serverJob, final)
                com.basir.android.data.Operation.DESCRIBE_VIDEO -> finishVideo(api, serverJob, final)
                else -> {
                    download(api, serverJob, final)
                    if (job.options.wantsSummary) runCatching { saveSummaryOf(api, serverJob) }
                }
            }
            JobStore.get(jobId)?.let { if (settings.notificationsEnabled) Notifier.finished(applicationContext, it) }
            // Video jobs keep their server copy: questions may watch part of the video again.
            if (settings.deleteServerCopy && job.options.operation != com.basir.android.data.Operation.DESCRIBE_VIDEO) {
                runCatching { api.deleteServerCopy(job.requestId, serverJob) }
            }
            Result.success()
        } catch (e: CancellationException) {
            log("WORK stopped by the system or the person")
            throw e
        } catch (e: ServerException) {
            log("ERROR server code=${e.code} ${e.message}")
            when {
                e.code == 401 || e.code == 403 -> fail("رُفض مفتاح الوصول. تحقق منه في الإعدادات.")
                e.code == 413 -> fail("الملف أكبر من الحد المسموح. للفيديو: حتى ساعة واحدة.")
                e.isServerUnavailable && runAttemptCount < 6 -> waitAndRetry("خدمة بصير لا تستجيب الآن بسبب عطل مؤقت. سيعيد بصير المحاولة تلقائيًا.")
                else -> fail("تعذّر إكمال المهمة: خطأ من الخادم ${e.code}.")
            }
        } catch (e: IOException) {
            log("ERROR network ${e.javaClass.simpleName} ${e.message}")
            if (runAttemptCount < 10) waitAndRetry("انقطع الاتصال. سيكمل بصير تلقائيًا من حيث توقف.")
            else fail("تعذّر الاتصال بالخادم بعد عدة محاولات.")
        }
    }

    private suspend fun waitAndRetry(message: String): Result {
        publish { it.copy(status = JobStatus.WAITING_NETWORK, detail = message) }
        return Result.retry()
    }

    private suspend fun fail(message: String): Result {
        log("WORK failed $message")
        JobStore.update(jobId) { it.copy(status = JobStatus.FAILED, error = message) }
        JobStore.get(jobId)?.let { Notifier.finished(applicationContext, it) }
        return Result.failure()
    }

    private suspend fun uploadAndCommit(api: BasirApi, job: BasirJob): String {
        var file = File(job.sourcePath)
        if (!file.exists()) throw ServerException(400, "source missing")
        if (job.options.operation == com.basir.android.data.Operation.DESCRIBE_VIDEO && file.extension != "json" &&
            !file.name.startsWith("small-")) {
            publish { it.copy(status = JobStatus.UPLOADING, percent = 0, detail = "video_compressing") }
            val small = File(file.parentFile, "small-${file.nameWithoutExtension}.mp4")
            val made = runCatching { com.basir.android.media.VideoCompressor.compress(applicationContext, file, small) }
            if (made.isSuccess && small.length() > 0) {
                log("VIDEO compressed ${file.length()} -> ${small.length()}")
                file.delete(); file = small
                JobStore.update(jobId) { it.copy(sourcePath = small.absolutePath, sourceBytes = small.length()) }
            } else {
                log("VIDEO compression failed ${made.exceptionOrNull()?.message}; sending the original")
                small.delete()
            }
            if (file.length() > 390L * 1024 * 1024) {
                throw ServerException(413, "video too large")
            }
        }
        publish { it.copy(status = JobStatus.UPLOADING, percent = 0, detail = null, error = null) }
        if (!api.health()) throw ServerException(426, "server contract")
        val sha = Hashing.sha256(file)
        val mime = mimeType(file.name)
        val created = api.createJob(job.requestId, file, mime, sha, job.options)
        log("JOB created server=${created.jobId} resume=${created.resume}")
        if (!created.resume) {
            var lastPercent = -1
            api.upload(created, file, mime) { sent ->
                val percent = (sent * 100 / file.length().coerceAtLeast(1)).toInt()
                if (percent != lastPercent) {
                    lastPercent = percent
                    JobStore.update(jobId) { it.copy(percent = percent, transferredBytes = sent, totalBytes = file.length()) }
                }
            }
            api.commit(job.requestId, created.jobId, sha, file.length())
        }
        JobStore.update(jobId) { it.copy(serverJobId = created.jobId) }
        return created.jobId
    }

    private suspend fun follow(api: BasirApi, serverJob: String): com.basir.android.net.JobStatusAnswer {
        val job = JobStore.get(jobId)!!
        while (true) {
            val answer = api.status(job.requestId, serverJob)
            publish {
                it.copy(status = JobStatus.PROCESSING, current = answer.current, total = answer.total,
                    percent = answer.percent, estimatedFinishAt = answer.estimatedFinishAt, detail = answer.detail)
            }
            if (answer.isFinished) {
                log("JOB finished status=${answer.status} failed=${answer.failedItems} review=${answer.reviewPages.size}")
                return answer
            }
            delay(3_000)
        }
    }

    private suspend fun download(api: BasirApi, serverJob: String, answer: com.basir.android.net.JobStatusAnswer) {
        val job = JobStore.get(jobId)!!
        val dir = File(applicationContext.filesDir, "results").apply { mkdirs() }
        val partial = File(applicationContext.cacheDir, "download-$jobId.part")
        val etag = File(applicationContext.cacheDir, "download-$jobId.etag")
        publish { it.copy(status = JobStatus.DOWNLOADING, percent = 0, detail = null) }
        var compactWaits = 0
        while (true) {
            var lastPercent = -1
            val step = api.download(job.requestId, serverJob, settings.preferCompactResult && compactWaits < 28, partial, etag) { got, total ->
                if (total > 0) {
                    val percent = (got * 100 / total).toInt()
                    if (percent != lastPercent) {
                        lastPercent = percent
                        JobStore.update(jobId) { it.copy(percent = percent, transferredBytes = got, totalBytes = total, detail = null) }
                    }
                }
            }
            if (step is BasirApi.DownloadStep.PreparingCompact) {
                compactWaits++
                publish { it.copy(detail = "compact_preparing") }
                delay(step.retryAfterSeconds.coerceIn(5, 60) * 1000)
                continue
            }
            break
        }
        val output = uniqueOutput(dir, job)
        if (!partial.renameTo(output)) { partial.copyTo(output, overwrite = true); partial.delete() }
        val quality = QualityReport(
            sourcePages = answer.sourcePages ?: answer.total.takeIf { it > 0 },
            retainedPages = answer.retainedPages ?: answer.succeeded,
            skippedBlankPages = answer.skippedBlank.size,
            fallbackPages = answer.failedItems,
            warnings = answer.warnings,
            reviewPages = answer.reviewPages,
        )
        JobStore.update(jobId) {
            it.copy(status = if (answer.failedItems.isEmpty()) JobStatus.COMPLETED else JobStatus.PARTIAL,
                percent = 100, resultPath = output.absolutePath, failedPages = answer.failedItems,
                quality = quality, detail = null, error = null)
        }
        log("RESULT saved bytes=${output.length()} path=${output.name}")
    }

    private fun dataFile(name: String) = File(applicationContext.filesDir, "data").apply { mkdirs() }.let { File(it, name) }

    private suspend fun saveSummaryOf(api: BasirApi, serverJob: String) {
        val job = JobStore.get(jobId)!!
        val bytes = api.jobSummary(job.requestId, serverJob)
        val file = dataFile("summary-$jobId.json").apply { writeBytes(bytes) }
        JobStore.update(jobId) { it.copy(dataPath = file.absolutePath) }
    }

    /** A summary task: keep the summary, and its accessible Word file. */
    private suspend fun finishSummary(api: BasirApi, serverJob: String, answer: com.basir.android.net.JobStatusAnswer) {
        publish { it.copy(status = JobStatus.DOWNLOADING, percent = 50, detail = null) }
        saveSummaryOf(api, serverJob)
        val job = JobStore.get(jobId)!!
        val summary = File(job.dataPath!!).readText()
        val title = job.options.outputName ?: job.sourceName.substringBeforeLast('.')
        val body = "{\"summary\":$summary,\"title\":${kotlinx.serialization.json.JsonPrimitive(title)}}"
        val docx = api.postJson("/api/summaries/document", body, 60,
            "application/vnd.openxmlformats-officedocument.wordprocessingml.document")
        val dir = File(applicationContext.filesDir, "results").apply { mkdirs() }
        var output = File(dir, "$title (ملخص).docx".replace(Regex("[\\\\/:*?\"<>|]"), " "))
        var n = 2
        while (output.exists()) output = File(dir, "$title (ملخص) ${n++}.docx".replace(Regex("[\\\\/:*?\"<>|]"), " "))
        output.writeBytes(docx)
        JobStore.update(jobId) {
            it.copy(status = JobStatus.COMPLETED, percent = 100, resultPath = output.absolutePath, detail = null, error = null)
        }
        log("SUMMARY saved ${output.name} partial=${answer.status}")
    }

    /** A video task: keep the description (scenes, chapters, dialogue). */
    private suspend fun finishVideo(api: BasirApi, serverJob: String, answer: com.basir.android.net.JobStatusAnswer) {
        publish { it.copy(status = JobStatus.DOWNLOADING, percent = 50, detail = null) }
        saveSummaryOf(api, serverJob)
        JobStore.update(jobId) {
            it.copy(status = if (answer.status == "partial") JobStatus.PARTIAL else JobStatus.COMPLETED,
                percent = 100, resultPath = it.dataPath, detail = null, error = null)
        }
        log("VIDEO description saved")
    }

    private fun uniqueOutput(dir: File, job: BasirJob): File {
        val base = (job.options.outputName ?: job.sourceName.substringBeforeLast('.'))
            .replace(Regex("[\\\\/:*?\"<>|]"), " ").trim().ifEmpty { "مستند بصير" }
        val suffix = if (job.options.operation == com.basir.android.data.Operation.TRANSLATE) " (ترجمة)" else " (Word)"
        var candidate = File(dir, "$base$suffix.docx")
        var n = 2
        while (candidate.exists()) candidate = File(dir, "$base$suffix $n.docx").also { n++ }
        return candidate
    }

    companion object {
        const val KEY_JOB = "job"

        fun mimeType(name: String): String = when (name.substringAfterLast('.', "").lowercase()) {
            "pdf" -> "application/pdf"
            "jpg", "jpeg" -> "image/jpeg"
            "png" -> "image/png"
            "heic" -> "image/heic"
            "webp" -> "image/webp"
            "pptx" -> "application/vnd.openxmlformats-officedocument.presentationml.presentation"
            "docx" -> "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
            "mp3" -> "audio/mpeg"
            "m4a" -> "audio/mp4"
            "wav" -> "audio/wav"
            "aac" -> "audio/aac"
            "ogg", "opus" -> "audio/ogg"
            "mp4" -> "video/mp4"
            "mov" -> "video/quicktime"
            "3gp" -> "video/3gpp"
            "webm" -> "video/webm"
            "json" -> "application/json"
            else -> "application/octet-stream"
        }

        fun enqueue(context: Context, jobId: String, wifiOnly: Boolean) {
            val request = OneTimeWorkRequestBuilder<ConversionWorker>()
                .setInputData(workDataOf(KEY_JOB to jobId))
                .setConstraints(Constraints.Builder()
                    .setRequiredNetworkType(if (wifiOnly) NetworkType.UNMETERED else NetworkType.CONNECTED).build())
                .setBackoffCriteria(BackoffPolicy.EXPONENTIAL, 30, TimeUnit.SECONDS)
                .setExpedited(OutOfQuotaPolicy.RUN_AS_NON_EXPEDITED_WORK_REQUEST)
                .addTag("basir-job")
                .build()
            WorkManager.getInstance(context).enqueueUniqueWork("job-$jobId", ExistingWorkPolicy.KEEP, request)
        }

        fun cancel(context: Context, jobId: String) {
            WorkManager.getInstance(context).cancelUniqueWork("job-$jobId")
        }
    }
}
