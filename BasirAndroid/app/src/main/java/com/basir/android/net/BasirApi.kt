package com.basir.android.net

import com.basir.android.BuildConfig
import com.basir.android.data.ReviewPage
import com.basir.android.data.TaskOptions
import com.basir.android.data.Operation
import kotlinx.coroutines.delay
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.longOrNull
import kotlinx.serialization.json.put
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import okhttp3.Response
import java.io.File
import java.io.IOException
import java.io.RandomAccessFile
import java.util.UUID
import java.util.concurrent.TimeUnit

class ServerException(val code: Int, message: String) : IOException(message) {
    /** A temporary server fault: retried by itself later. */
    val isServerUnavailable get() = code in setOf(429, 500, 502, 503, 504)
}

data class CreatedJob(val jobId: String, val uploadUrl: String?, val uploadHeaders: Map<String, String>, val resume: Boolean)

data class JobStatusAnswer(
    val status: String,
    val current: Int,
    val total: Int,
    val succeeded: Int,
    val percent: Int,
    val detail: String?,
    val error: String?,
    val failedItems: List<Int>,
    val skippedBlank: List<Int>,
    val estimatedFinishAt: Long?,
    val sourcePages: Int?,
    val retainedPages: Int?,
    val reviewPages: List<ReviewPage>,
    val warnings: List<String>,
) {
    val isFinished get() = status in setOf("completed", "partial", "failed", "cancelled", "canceled")
    val hasResult get() = status == "completed" || status == "partial"
}

/** Talks to the Basir server exactly as the iPhone app does (api_contract_v3). */
class BasirApi(private val token: String, private val baseUrl: String = BuildConfig.BASIR_SERVER_URL) {
    private val json = Json { ignoreUnknownKeys = true }
    private val client = OkHttpClient.Builder()
        .connectTimeout(30, TimeUnit.SECONDS)
        .readTimeout(90, TimeUnit.SECONDS)
        .writeTimeout(10, TimeUnit.MINUTES)
        .retryOnConnectionFailure(true)
        .build()

    private fun Request.Builder.basir(requestId: String) = apply {
        header("User-Agent", "Basir-Android/${BuildConfig.VERSION_NAME}")
        header("X-Request-ID", requestId)
        header("Idempotency-Key", requestId)
        header("X-Basir-Client-Version", BuildConfig.VERSION_NAME)
        header("X-Basir-Client-Token", token)
    }

    private fun check(response: Response): Response {
        if (response.isSuccessful) return response
        val body = response.body?.string()?.take(600).orEmpty()
        response.close()
        throw ServerException(response.code, "Server HTTP ${response.code}: $body")
    }

    /** Retries network failures and temporary server faults, with backoff. */
    private suspend fun <T> retrying(attempts: Int = 4, call: () -> T): T {
        var last: Exception? = null
        repeat(attempts) { attempt ->
            try {
                return call()
            } catch (e: ServerException) {
                if (!e.isServerUnavailable) throw e
                last = e
            } catch (e: IOException) {
                last = e
            }
            delay(minOf(30_000L, 2_000L shl attempt))
        }
        throw last ?: IOException("Request failed")
    }

    suspend fun health(): Boolean = retrying {
        val request = Request.Builder().url("$baseUrl/api/health").basir(UUID.randomUUID().toString()).build()
        client.newCall(request).execute().use { response ->
            if (response.code == 401 || response.code == 403) throw ServerException(response.code, "unauthorized")
            check(response)
            val body = json.parseToJsonElement(response.body!!.string()).jsonObject
            val contract = body["api_contract"]?.jsonPrimitive?.contentOrNull
            val capabilities = (body["capabilities"] as? JsonArray)?.map { it.jsonPrimitive.content } ?: emptyList()
            contract == "api_contract_v3" || "api_contract_v3" in capabilities
        }
    }

    suspend fun createJob(requestId: String, file: File, mimeType: String, sha256: String, options: TaskOptions): CreatedJob =
        retrying {
            val body = buildJsonObject {
                put("filename", if (options.operation == Operation.DESCRIBE_VIDEO && file.extension == "json") "video.json" else file.name)
                put("content_type", mimeType)
                put("content_length", file.length())
                put("source_sha256", sha256)
                put("operation", options.operation.wire)
                put("mode", options.encodedMode)
                put("target_language", if (options.operation == Operation.TRANSLATE) options.targetLanguage else "")
                put("interface_language", "ar")
                put("page_selection", options.pageSelection)
                options.outputName?.let { put("output_name", it) }
                put("preferred_model", options.model.wire)
                options.mediaSeconds?.let { put("media_seconds", it) }
                if (options.operation == Operation.TRANSLATE) options.translation?.let { t ->
                    put("translation", buildJsonObject {
                        put("source_language", t.sourceLanguage); put("style", t.style); put("formality", t.formality)
                        put("names", t.names); put("terms", t.terms); put("quotations", t.quotations)
                        put("numerals", t.numerals); put("notes", t.notes); put("image_text", t.imageText)
                        put("glossary", JsonArray(t.usableGlossary.map { (a, b) -> buildJsonObject { put("source", a); put("target", b) } }))
                    })
                }
            }.toString()
            val request = Request.Builder().url("$baseUrl/api/jobs").basir(requestId)
                .post(body.toRequestBody("application/json".toMediaType())).build()
            client.newCall(request).execute().use { response ->
                check(response)
                val created = json.parseToJsonElement(response.body!!.string()).jsonObject
                CreatedJob(
                    jobId = created["job_id"]!!.jsonPrimitive.content,
                    uploadUrl = created["upload_url"]?.jsonPrimitive?.contentOrNull,
                    uploadHeaders = (created["upload_headers"] as? JsonObject)
                        ?.mapValues { it.value.jsonPrimitive.content } ?: emptyMap(),
                    resume = created["resume"]?.jsonPrimitive?.booleanOrNull ?: false,
                )
            }
        }

    /** Uploads in 8 MB pieces to the task's own resumable upload. */
    suspend fun upload(created: CreatedJob, file: File, mimeType: String, progress: (Long) -> Unit) {
        val url = requireNotNull(created.uploadUrl) { "no upload url" }
        require(url.startsWith("https://")) { "unsafe upload url" }
        val total = file.length()
        val chunk = 8 * 1024 * 1024
        var offset = 0L
        RandomAccessFile(file, "r").use { input ->
            while (offset < total) {
                val size = minOf(chunk.toLong(), total - offset).toInt()
                val bytes = ByteArray(size)
                input.seek(offset)
                input.readFully(bytes)
                val end = offset + size - 1
                retrying {
                    val request = Request.Builder().url(url)
                        .apply { created.uploadHeaders.forEach { (k, v) -> header(k, v) } }
                        .header("Content-Range", "bytes $offset-$end/$total")
                        .put(bytes.toRequestBody(mimeType.toMediaType()))
                        .build()
                    client.newCall(request).execute().use { response ->
                        val last = end + 1 == total
                        if (!(response.isSuccessful || (!last && response.code == 308))) check(response)
                    }
                }
                offset = end + 1
                progress(offset)
            }
        }
    }

    suspend fun commit(requestId: String, jobId: String, sha256: String, length: Long) = retrying {
        val body = buildJsonObject { put("source_sha256", sha256); put("content_length", length) }.toString()
        val request = Request.Builder().url("$baseUrl/api/jobs/$jobId/commit").basir(requestId)
            .post(body.toRequestBody("application/json".toMediaType())).build()
        client.newCall(request).execute().use { check(it) }
    }

    suspend fun status(requestId: String, jobId: String): JobStatusAnswer = retrying {
        val request = Request.Builder().url("$baseUrl/api/jobs/$jobId").basir(requestId).build()
        client.newCall(request).execute().use { response ->
            check(response)
            parseStatus(response.body!!.string())
        }
    }

    fun parseStatus(text: String): JobStatusAnswer {
        val o = json.parseToJsonElement(text).jsonObject
        fun int(key: String, from: JsonObject = o) = from[key]?.jsonPrimitive?.intOrNull
        fun ints(key: String, from: JsonObject = o) =
            (from[key] as? JsonArray)?.mapNotNull { it.jsonPrimitive.intOrNull } ?: emptyList()
        val metrics = o["quality_metrics"] as? JsonObject ?: JsonObject(emptyMap())
        val review = (metrics["review_pages"] as? JsonArray)?.mapNotNull { element ->
            val item = element as? JsonObject ?: return@mapNotNull null
            ReviewPage(
                page = item["page"]?.jsonPrimitive?.intOrNull ?: return@mapNotNull null,
                reasons = (item["reasons"] as? JsonArray)?.map { it.jsonPrimitive.content } ?: emptyList(),
                more = item["more"]?.jsonPrimitive?.intOrNull ?: 0,
            )
        } ?: emptyList()
        return JobStatusAnswer(
            status = o["status"]?.jsonPrimitive?.content?.lowercase() ?: "processing",
            current = int("current") ?: 0,
            total = int("total") ?: 0,
            succeeded = int("succeeded") ?: 0,
            percent = int("percent") ?: 0,
            detail = o["detail"]?.jsonPrimitive?.contentOrNull,
            error = o["error"]?.jsonPrimitive?.contentOrNull,
            failedItems = ints("failed_items"),
            skippedBlank = ints("skipped_blank_items"),
            estimatedFinishAt = o["estimated_finish_at"]?.jsonPrimitive?.longOrNull,
            sourcePages = int("source_pages", metrics),
            retainedPages = (metrics["retained_page_numbers"] as? JsonArray)?.size,
            reviewPages = review,
            warnings = (o["quality_warnings"] as? JsonArray)?.map { it.jsonPrimitive.content } ?: emptyList(),
        )
    }

    sealed class DownloadStep {
        data object Done : DownloadStep()
        data class PreparingCompact(val retryAfterSeconds: Long) : DownloadStep()
    }

    /**
     * Downloads the result into [partial], continuing from the bytes already
     * there (Range + If-Range), then verifies the whole file's SHA-256.
     */
    fun download(requestId: String, jobId: String, compact: Boolean, partial: File, etagFile: File,
                 progress: (Long, Long) -> Unit): DownloadStep {
        val url = "$baseUrl/api/jobs/$jobId/result" + if (compact) "?variant=compact" else ""
        val have = if (partial.exists()) partial.length() else 0L
        val etag = if (etagFile.exists()) etagFile.readText() else ""
        val builder = Request.Builder().url(url).basir(requestId)
        if (have > 0 && etag.isNotBlank()) {
            builder.header("Range", "bytes=$have-").header("If-Range", etag)
        }
        client.newCall(builder.build()).execute().use { response ->
            if (response.code == 202) {
                return DownloadStep.PreparingCompact(response.header("Retry-After")?.toLongOrNull() ?: 15)
            }
            if (response.code == 416) { partial.delete(); etagFile.delete(); throw IOException("range not satisfiable") }
            check(response)
            val total = response.header("X-Basir-Result-Bytes")?.toLongOrNull() ?: -1L
            val continuing = response.code == 206 &&
                response.header("Content-Range")?.startsWith("bytes $have-") == true
            if (!continuing) {
                partial.delete()
                response.header("ETag")?.let { etagFile.writeText(it) } ?: etagFile.delete()
            }
            var received = if (continuing) have else 0L
            java.io.FileOutputStream(partial, continuing).use { out ->
                response.body!!.byteStream().use { input ->
                    val buffer = ByteArray(256 * 1024)
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        out.write(buffer, 0, read)
                        received += read
                        progress(received, total)
                    }
                }
            }
            if (total > 0 && received != total) throw IOException("incomplete download $received/$total")
            val expected = response.header("X-Content-SHA256")?.lowercase()
            if (!expected.isNullOrBlank() && com.basir.android.util.Hashing.sha256(partial) != expected) {
                partial.delete(); etagFile.delete()
                throw IOException("checksum mismatch")
            }
            etagFile.delete()
            return DownloadStep.Done
        }
    }

    suspend fun cancel(requestId: String) = retrying(2) {
        val request = Request.Builder().url("$baseUrl/api/jobs/cancel").basir(requestId)
            .post(ByteArray(0).toRequestBody(null)).build()
        client.newCall(request).execute().use { if (it.code != 404) check(it) }
    }

    suspend fun deleteServerCopy(requestId: String, jobId: String) = retrying(2) {
        val request = Request.Builder().url("$baseUrl/api/jobs/$jobId").basir(requestId).delete().build()
        client.newCall(request).execute().use { if (it.code != 404) check(it) }
    }

    companion object {
        /**
         * A new install asks the server once for its own key (no shared secret).
         * Returns the key, or throws a ServerException (503 when the server has
         * not turned this on yet).
         */
        fun registerDevice(baseUrl: String = BuildConfig.BASIR_SERVER_URL): String {
            val body = buildJsonObject { put("platform", "android"); put("app_version", BuildConfig.VERSION_NAME) }.toString()
            val request = Request.Builder().url("$baseUrl/api/devices/register")
                .header("User-Agent", "Basir-Android/${BuildConfig.VERSION_NAME}")
                .post(body.toRequestBody("application/json".toMediaType())).build()
            OkHttpClient.Builder().connectTimeout(20, TimeUnit.SECONDS).readTimeout(30, TimeUnit.SECONDS).build()
                .newCall(request).execute().use { response ->
                    if (!response.isSuccessful) throw ServerException(response.code, "register ${response.code}")
                    val key = Json { ignoreUnknownKeys = true }.parseToJsonElement(response.body!!.string())
                        .jsonObject["device_key"]?.jsonPrimitive?.contentOrNull
                    require(key != null && key.startsWith("bd1_")) { "bad device key" }
                    return key
                }
        }
    }

    // ------------------------------------------------------------- JSON services

    private val jsonType = "application/json".toMediaType()

    private fun longClient(seconds: Long) = client.newBuilder().readTimeout(seconds, TimeUnit.SECONDS).build()

    /** POST JSON with retries; returns the body text. 413 and 4xx are not retried. */
    suspend fun postJson(path: String, body: String, timeoutSeconds: Long = 150, accept: String = "application/json"): ByteArray =
        retrying {
            val request = Request.Builder().url("$baseUrl$path").basir(UUID.randomUUID().toString())
                .header("Accept", accept).post(body.toRequestBody(jsonType)).build()
            longClient(timeoutSeconds).newCall(request).execute().use { check(it).body!!.bytes() }
        }

    suspend fun getBytes(path: String, requestId: String = UUID.randomUUID().toString()): ByteArray = retrying {
        val request = Request.Builder().url("$baseUrl$path").basir(requestId).build()
        client.newCall(request).execute().use { check(it).body!!.bytes() }
    }

    /** The structured summary of a summary job, or the description of a video job. */
    suspend fun jobSummary(requestId: String, jobId: String): ByteArray = getBytes("/api/jobs/$jobId/summary", requestId)

    /** Pages already read while a long conversion is still running. */
    suspend fun readingPreview(requestId: String, jobId: String): List<Pair<Int, String>> {
        val o = json.parseToJsonElement(getBytes("/api/jobs/$jobId/reading-preview", requestId).decodeToString()).jsonObject
        return (o["pages"] as? JsonArray)?.mapNotNull { element ->
            val page = element as? JsonObject ?: return@mapNotNull null
            val number = page["number"]?.jsonPrimitive?.intOrNull ?: return@mapNotNull null
            number to (page["text"]?.jsonPrimitive?.contentOrNull ?: "")
        } ?: emptyList()
    }

    /** The contact form. Needs no access key, but sending it does no harm. */
    suspend fun contact(body: String): String {
        val o = json.parseToJsonElement(postJson("/api/public/contact", body, 30).decodeToString()).jsonObject
        return o["reference"]?.jsonPrimitive?.contentOrNull ?: ""
    }
}
