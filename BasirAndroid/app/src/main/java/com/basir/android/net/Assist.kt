package com.basir.android.net

import android.util.Base64
import com.basir.android.data.asObject
import com.basir.android.data.looseJson
import com.basir.android.data.objects
import com.basir.android.data.str
import com.basir.android.data.strings
import com.basir.android.data.bool
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import kotlinx.serialization.json.putJsonArray
import java.time.LocalDate

/** Questions about a document or a photo (POST /api/assist), answered from its own content. */
class Assist(private val api: BasirApi) {
    data class Answer(val found: Boolean, val answer: String, val quotes: List<String>)
    data class Brief(val type: String, val summary: String, val requests: List<String>, val amounts: List<String>,
                     val contacts: List<String>, val documents: List<String>, val warnings: List<String>)
    data class Event(val title: String, val date: String, val time: String, val endTime: String, val location: String, val notes: String)
    data class TableNote(val overview: String, val columns: List<String>, val highlights: List<String>, val totals: List<String>)
    data class Comparison(val summary: String, val changes: List<String>)

    private suspend fun run(task: String, build: kotlinx.serialization.json.JsonObjectBuilder.() -> Unit): JsonObject {
        val body = buildJsonObject {
            put("task", task)
            put("language", "ar")
            put("today", LocalDate.now().toString())
            build()
        }.toString()
        val reply = looseJson.parseToJsonElement(api.postJson("/api/assist", body, 150).decodeToString()).asObject()
        return reply["result"].let { it?.asObject() ?: JsonObject(emptyMap()) }
    }

    suspend fun ask(text: String, question: String, title: String = ""): Answer {
        val r = run("ask") { put("text", text.take(590_000)); put("question", question); put("title", title.take(290)) }
        return Answer(r.bool("found"), r.str("answer"), r.strings("quotes"))
    }

    suspend fun brief(text: String, title: String = ""): Brief {
        val r = run("brief") { put("text", text.take(590_000)); put("title", title.take(290)) }
        return Brief(r.str("document_type"), r.str("summary"),
            r.objects("requests").map { listOf(it.str("action"), it.str("deadline").let { d -> if (d.isBlank()) "" else "الموعد: $d" }, it.str("details")).filter(String::isNotBlank).joinToString("، ") },
            r.objects("amounts").map { "${it.str("label")}: ${it.str("value")}" },
            r.strings("contacts"), r.strings("documents_needed"), r.strings("warnings"))
    }

    suspend fun dates(text: String): List<Event> {
        val r = run("dates") { put("text", text.take(590_000)) }
        return r.objects("events").map { Event(it.str("title"), it.str("date"), it.str("time"), it.str("end_time"), it.str("location"), it.str("notes")) }
    }

    suspend fun table(rows: List<List<String>>, title: String = ""): TableNote {
        val r = run("table") {
            put("title", title.take(290))
            putJsonArray("table") { rows.take(600).forEach { row -> add(JsonArray(row.map { JsonPrimitive(it.take(2000)) })) } }
        }
        return TableNote(r.str("overview"), r.objects("columns").map { "${it.str("name")}: ${it.str("meaning")}" },
            r.strings("highlights"), r.strings("totals"))
    }

    suspend fun compare(oldText: String, newText: String): Comparison {
        val r = run("compare") { put("text", newText.take(590_000)); put("other_text", oldText.take(590_000)) }
        val kinds = mapOf("added" to "أُضيف", "removed" to "حُذف", "changed" to "تغيّر")
        return Comparison(r.str("summary"), r.objects("changes").map {
            buildString {
                if (it.bool("important")) append("مهم: ")
                append(kinds[it.str("kind")] ?: "تغيّر")
                if (it.str("where").isNotBlank()) append(" في ").append(it.str("where"))
                if (it.str("before").isNotBlank()) append(". كان: ").append(it.str("before"))
                if (it.str("after").isNotBlank()) append(". أصبح: ").append(it.str("after"))
            }
        })
    }

    suspend fun translate(segments: List<String>, target: String): List<String> {
        val r = run("translate") {
            put("target", target)
            putJsonArray("segments") { segments.forEach { add(JsonPrimitive(it.take(6000))) } }
        }
        return r.strings("translations")
    }

    /** A question about a photo. Returns the answer and any text seen in it. */
    suspend fun image(jpeg: ByteArray, question: String): Pair<String, String> {
        val r = run("image") {
            put("question", question)
            put("image_base64", Base64.encodeToString(jpeg, Base64.NO_WRAP))
            put("image_mime", "image/jpeg")
        }
        return r.str("answer") to r.str("visible_text")
    }

    /** Asks a described video a question; the description goes with it. */
    suspend fun askVideo(question: String, description: JsonObject, jobId: String?, youtubeUrl: String?): Pair<String, List<Int>> {
        val body = buildJsonObject {
            put("question", question); put("language", "ar"); put("description", description)
            jobId?.let { put("job_id", it) }; youtubeUrl?.let { put("youtube_url", it) }
        }.toString()
        val o = looseJson.parseToJsonElement(api.postJson("/api/videos/ask", body, 180).decodeToString()).asObject()
        return o.str("answer") to ((o["times"] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.content?.toDoubleOrNull()?.toInt() } ?: emptyList())
    }

    /** Summarizes at once; null when the document is long and needs a background task. */
    suspend fun summarize(requestJson: String): String? = try {
        val o = looseJson.parseToJsonElement(api.postJson("/api/summaries", requestJson, 300).decodeToString()).asObject()
        o["summary"]?.toString()
    } catch (e: ServerException) {
        if (e.code == 413) null else throw e
    }
}
