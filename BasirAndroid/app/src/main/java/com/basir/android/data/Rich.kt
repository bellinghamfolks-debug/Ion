package com.basir.android.data

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.intOrNull
import kotlinx.serialization.json.jsonObject

internal val looseJson = Json { ignoreUnknownKeys = true; isLenient = true }

internal fun JsonObject.str(key: String) = (this[key] as? JsonPrimitive)?.contentOrNull ?: ""
internal fun JsonObject.int(key: String) = (this[key] as? JsonPrimitive)?.intOrNull ?: 0
internal fun JsonObject.bool(key: String, default: Boolean = false) = (this[key] as? JsonPrimitive)?.booleanOrNull ?: default
internal fun JsonObject.objects(key: String) = (this[key] as? JsonArray)?.mapNotNull { it as? JsonObject } ?: emptyList()
internal fun JsonObject.strings(key: String) = (this[key] as? JsonArray)?.mapNotNull { (it as? JsonPrimitive)?.contentOrNull } ?: emptyList()
internal fun JsonObject.obj(key: String) = this[key] as? JsonObject ?: JsonObject(emptyMap())

/** m:ss, or h:mm:ss past the hour. */
fun clockTime(seconds: Int): String {
    val h = seconds / 3600; val m = (seconds % 3600) / 60; val s = seconds % 60
    return if (h > 0) "%d:%02d:%02d".format(h, m, s) else "%d:%02d".format(m, s)
}

/** The verified summary the server returns (same shape the iPhone app reads). */
data class SummaryPoint(val text: String, val kind: String, val pages: List<Int>, val verified: Boolean,
                        val owner: String, val deadline: String, val quote: String) {
    fun spoken(): String = buildString {
        append(text)
        if (owner.isNotBlank()) append("، المسؤول: ").append(owner)
        if (deadline.isNotBlank()) append("، الموعد: ").append(deadline)
        if (pages.isNotEmpty()) append("، الصفحة ").append(pages.joinToString("، "))
    }
}
data class SummaryGroup(val heading: String, val points: List<SummaryPoint>)
data class SummarySection(val title: String, val firstPage: Int, val lastPage: Int, val summary: String, val points: List<SummaryPoint>)
data class SummaryCard(val front: String, val back: String)
data class SummaryQuestion(val question: String, val choices: List<String>, val answer: Int, val explanation: String)

data class DocumentSummary(
    val documentType: String, val oneLine: String, val short: String, val easyRead: String,
    val keyPoints: List<SummaryPoint>, val groups: List<SummaryGroup>, val sections: List<SummarySection>,
    val cards: List<SummaryCard>, val quiz: List<SummaryQuestion>, val notice: String,
    val contacts: List<String>, val documentsNeeded: List<String>, val warnings: List<String>,
    val pointsTotal: Int, val pointsVerified: Int, val pagesTotal: Int, val pagesCovered: Int,
) {
    companion object {
        private fun point(o: JsonObject) = SummaryPoint(o.str("text"), o.str("kind"),
            o.objects("locations").map { it.int("page") }.filter { it > 0 }.distinct(), o.bool("verified"),
            o.str("owner"), o.str("deadline"), o.str("quote"))

        fun parse(text: String): DocumentSummary {
            var o = looseJson.parseToJsonElement(text).jsonObject
            (o["summary"] as? JsonObject)?.let { o = it }
            val v = o.obj("verification")
            return DocumentSummary(
                documentType = o.str("document_type"),
                oneLine = o.obj("one_line").str("text"), short = o.obj("short").str("text"),
                easyRead = o.obj("easy_read").str("text"),
                keyPoints = o.objects("key_points").map(::point),
                groups = o.objects("groups").map { g -> SummaryGroup(g.str("heading"), g.objects("points").map(::point)) },
                sections = o.objects("sections").map { s ->
                    SummarySection(s.str("title"), s.int("first_page"), s.int("last_page"), s.str("summary"), s.objects("points").map(::point))
                },
                cards = o.objects("cards").map { SummaryCard(it.str("front"), it.str("back")) },
                quiz = o.objects("quiz").map { SummaryQuestion(it.str("question"), it.strings("choices"), it.int("answer_index"), it.str("explanation")) },
                notice = o.str("notice"), contacts = o.strings("contacts"), documentsNeeded = o.strings("documents_needed"),
                warnings = o.strings("warnings"),
                pointsTotal = v.int("points_total"), pointsVerified = v.int("points_verified"),
                pagesTotal = v.int("pages_total"), pagesCovered = v.int("pages_covered"),
            )
        }
    }
}

/** A video described for listening (GET /api/jobs/{id}/summary of a video task). */
data class VideoDescription(
    val raw: JsonObject,
    val title: String, val kind: String, val oneLine: String, val summary: String, val duration: Int,
    val setting: String, val people: List<String>, val spokenLanguage: String,
    val chapters: List<Chapter>, val scenes: List<Scene>, val screenText: List<Timed>, val speech: List<Timed>,
    val dialogue: List<Line>, val segmentsDescribed: Int, val segmentsTotal: Int, val notes: List<String>,
) {
    data class Chapter(val start: Int, val title: String, val description: String)
    data class Scene(val start: Int, val end: Int, val description: String)
    data class Timed(val time: Int, val text: String, val speaker: String = "")
    data class Line(val start: Int, val end: Int, val speaker: String, val translation: String)

    val isPartial get() = segmentsTotal > 0 && segmentsDescribed < segmentsTotal

    fun scenesIn(chapter: Chapter): List<Scene> {
        val next = chapters.firstOrNull { it.start > chapter.start }?.start ?: Int.MAX_VALUE
        return scenes.filter { it.start >= chapter.start && it.start < next }
    }

    /** What Basir says while the video plays: each scene as it starts, with on-screen text near it. */
    fun cues(withDialogue: Boolean): List<Pair<Int, String>> {
        val list = mutableListOf<Pair<Int, String>>()
        val chapterAt = chapters.associateBy { it.start }
        for (scene in scenes) {
            val text = buildString {
                chapters.firstOrNull { it.start in (scene.start - 2)..(scene.start + 2) }?.let { append("فصل: ").append(it.title).append(". ") }
                append(scene.description)
                val near = screenText.filter { it.time in (scene.start - 4)..(scene.start + 4) }
                if (near.isNotEmpty()) append(". مكتوب على الشاشة: ").append(near.joinToString("، ") { it.text })
            }
            list += scene.start to text
        }
        if (scenes.isEmpty()) chapterAt.values.forEach { list += it.start to "فصل: ${it.title}" }
        if (withDialogue) dialogue.forEach { list += it.start to (if (it.speaker.isNotBlank()) "${it.speaker}: " else "") + it.translation }
        return list.sortedBy { it.first }
    }

    /** All of it as plain text, to read or share. */
    fun asText(): String = buildString {
        if (title.isNotBlank()) appendLine(title)
        if (oneLine.isNotBlank()) appendLine(oneLine)
        if (summary.isNotBlank()) appendLine().appendLine(summary)
        if (people.isNotEmpty()) appendLine().appendLine("الأشخاص: " + people.joinToString("، "))
        if (setting.isNotBlank()) appendLine("المكان: $setting")
        for (chapter in chapters) {
            appendLine().appendLine("${clockTime(chapter.start)} — ${chapter.title}")
            if (chapter.description.isNotBlank()) appendLine(chapter.description)
            scenesIn(chapter).forEach { appendLine("${clockTime(it.start)}: ${it.description}") }
        }
        if (chapters.isEmpty()) scenes.forEach { appendLine("${clockTime(it.start)}: ${it.description}") }
        if (screenText.isNotEmpty()) { appendLine().appendLine("النص على الشاشة"); screenText.forEach { appendLine("${clockTime(it.time)}: ${it.text}") } }
        if (dialogue.isNotEmpty()) { appendLine().appendLine("ترجمة الكلام"); dialogue.forEach { appendLine("${clockTime(it.start)} ${it.speaker}: ${it.translation}") } }
    }

    companion object {
        fun parse(text: String): VideoDescription {
            var o = looseJson.parseToJsonElement(text).jsonObject
            (o["description"] as? JsonObject)?.let { if ("scenes" in it || "chapters" in it) o = it }
            return VideoDescription(
                raw = o, title = o.str("title"), kind = o.str("kind"), oneLine = o.str("one_line"), summary = o.str("summary"),
                duration = o.int("duration_seconds"), setting = o.str("setting"), people = o.strings("people"),
                spokenLanguage = o.str("spoken_language"),
                chapters = o.objects("chapters").map { Chapter(it.int("start"), it.str("title"), it.str("description")) },
                scenes = o.objects("scenes").map { Scene(it.int("start"), it.int("end"), it.str("description")) },
                screenText = o.objects("on_screen_text").map { Timed(it.int("time"), it.str("text")) },
                speech = o.objects("speech").map { Timed(it.int("time"), it.str("summary"), it.str("speaker")) },
                dialogue = o.objects("dialogue").map { Line(it.int("start"), it.int("end"), it.str("speaker"), it.str("translation")) },
                segmentsDescribed = o.int("segments_described"), segmentsTotal = o.int("segments_total"), notes = o.strings("notes"),
            )
        }
    }
}

fun JsonElement.asObject() = this as? JsonObject ?: JsonObject(emptyMap())
