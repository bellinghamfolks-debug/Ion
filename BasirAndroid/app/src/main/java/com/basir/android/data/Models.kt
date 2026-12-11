package com.basir.android.data

import kotlinx.serialization.Serializable

@Serializable
enum class Operation(val wire: String, val arabic: String) {
    CONVERT("convert", "تحويل إلى Word"),
    TRANSLATE("translate", "ترجمة"),
    SUMMARIZE("summarize", "تلخيص"),
    DESCRIBE_VIDEO("describe_video", "وصف فيديو"),
    ;

    val makesWord get() = this == CONVERT || this == TRANSLATE
}

/** What the person asks of a video; the server makes only that. */
@Serializable
enum class VideoScope(val wire: String, val arabic: String) {
    DESCRIBE("video", "وصف المشاهد"),
    BOTH("video_dialogue", "الوصف وترجمة الكلام"),
    TRANSLATE("video_translate", "ترجمة الكلام فقط"),
}

@Serializable
enum class ModelChoice(val wire: String, val arabic: String) {
    AUTO("auto", "تلقائي (موصى به)"), FAST("fast", "سريع"), ACCURATE("accurate", "دقيق"),
}

@Serializable
enum class OutputMode(val wire: String, val arabic: String) {
    FULL("full", "كامل: النص والجداول ووصف الصور"),
    SIMPLE("simple", "مبسّط"),
    TEXT_ONLY("text_only", "النص فقط"),
}

@Serializable
enum class JobStatus(val arabic: String) {
    QUEUED("بانتظار دورها"),
    UPLOADING("جارٍ رفع الملف"),
    PROCESSING("جارٍ المعالجة على الخادم"),
    DOWNLOADING("جارٍ تنزيل النتيجة"),
    COMPLETED("اكتملت"),
    PARTIAL("اكتملت جزئيًا"),
    FAILED("لم تكتمل"),
    CANCELLED("أُلغيت"),
    WAITING_NETWORK("بانتظار الاتصال");

    val isActive get() = this in setOf(QUEUED, UPLOADING, PROCESSING, DOWNLOADING, WAITING_NETWORK)
    val isFinished get() = this in setOf(COMPLETED, PARTIAL, FAILED, CANCELLED)
}

/** The same language codes the iPhone app and the website use. */
val LANGUAGES = linkedMapOf(
    "en" to "الإنجليزية", "ar" to "العربية", "fr" to "الفرنسية", "es" to "الإسبانية", "de" to "الألمانية",
    "it" to "الإيطالية", "pt" to "البرتغالية", "tr" to "التركية", "ru" to "الروسية", "zh" to "الصينية",
    "ja" to "اليابانية", "ko" to "الكورية", "hi" to "الهندية", "ur" to "الأردية", "fa" to "الفارسية",
)

/** The reader's translation preferences, sent with every translation (same as the iPhone app). */
@Serializable
data class TranslationPrefs(
    val sourceLanguage: String = "",
    val style: String = "faithful",
    val formality: String = "formal",
    val names: String = "keep",
    val terms: String = "translate",
    val quotations: String = "keep",
    val numerals: String = "source",
    val notes: Boolean = false,
    val imageText: String = "translate",
    /** "source = target" pairs. */
    val glossary: List<Pair<String, String>> = emptyList(),
) {
    val usableGlossary get() = glossary.map { (a, b) -> a.trim().take(80) to b.trim().take(80) }
        .filter { (a, b) -> a.isNotEmpty() && b.isNotEmpty() && a != b }.take(60)
}

@Serializable
data class TaskOptions(
    val operation: Operation = Operation.CONVERT,
    val outputMode: OutputMode = OutputMode.FULL,
    val targetLanguage: String = "en",
    val embedVisuals: Boolean = true,
    val skipBlankPages: Boolean = true,
    val preferPdfText: Boolean = true,
    val preserveLinks: Boolean = true,
    val pdfQuality: String = "balanced",
    val pageSelection: String = "",
    val outputName: String? = null,
    val wantsSummary: Boolean = false,
    val includeMath: Boolean = false,
    val speakerNotes: Boolean = false,
    val hiddenSlides: Boolean = false,
    val rotation: Int = 0,
    val model: ModelChoice = ModelChoice.AUTO,
    /** Summary and video tasks: the server mode as is. */
    val rawMode: String? = null,
    val mediaSeconds: Int? = null,
    val youtubeUrl: String? = null,
    val translation: TranslationPrefs? = null,
) {
    /** The mode string the server reads (same grammar as the iPhone app). */
    val encodedMode: String
        get() = rawMode ?: buildString {
            append(if (operation == Operation.TRANSLATE) "translate:$targetLanguage" else outputMode.wire)
            if (embedVisuals) append("|visuals")
            append("|pdf:").append(pdfQuality)
            if (preserveLinks) append("|links")
            if (skipBlankPages) append("|skip_blank")
            if (preferPdfText) append("|pdf_text")
            append("|parallel:3")
            if (includeMath) append("|math")
            if (speakerNotes) append("|speaker_notes")
            if (hiddenSlides) append("|hidden_slides")
            if (rotation != 0) append("|rotate:$rotation")
            if (wantsSummary) append("|summary")
        }
}

@Serializable
data class ReviewPage(val page: Int, val reasons: List<String> = emptyList(), val more: Int = 0) {
    /** One sentence for TalkBack: the page number once, then its reasons. */
    fun spoken(): String {
        val cleaned = reasons.map { it.removePrefix("الصفحة $page، ") }
        var text = "الصفحة $page: " + cleaned.joinToString("؛ ")
        if (more > 0) text += " (و$more ملاحظات أخرى)"
        return text
    }
}

@Serializable
data class QualityReport(
    val sourcePages: Int? = null,
    val retainedPages: Int = 0,
    val skippedBlankPages: Int = 0,
    val fallbackPages: List<Int> = emptyList(),
    val warnings: List<String> = emptyList(),
    val reviewPages: List<ReviewPage> = emptyList(),
) {
    fun summarySentence(): String {
        val total = sourcePages ?: (retainedPages + fallbackPages.size + skippedBlankPages)
        val readable = (total - skippedBlankPages).coerceAtLeast(0)
        var text = if (fallbackPages.isEmpty()) "قُرئت كل الصفحات ($retainedPages من $readable)"
        else "قُرئت $retainedPages من $readable صفحة، وتعذّرت قراءة ${fallbackPages.size}"
        if (skippedBlankPages > 0) text += "، وتُخطيت $skippedBlankPages صفحة فارغة"
        text += if (reviewPages.isNotEmpty()) "، و${reviewPages.size} صفحة قد تحتاج مراجعة سريعة." else "."
        return text
    }
}

@Serializable
data class BasirJob(
    val id: String,
    val sourcePath: String,
    val sourceName: String,
    val sourceBytes: Long,
    val options: TaskOptions,
    val status: JobStatus = JobStatus.QUEUED,
    val serverJobId: String? = null,
    val percent: Int = 0,
    val current: Int = 0,
    val total: Int = 0,
    val transferredBytes: Long = 0,
    val totalBytes: Long = 0,
    val detail: String? = null,
    val estimatedFinishAt: Long? = null,
    val resultPath: String? = null,
    /** Summary JSON (summary tasks or a conversion that asked for one) or the video description. */
    val dataPath: String? = null,
    val error: String? = null,
    val failedPages: List<Int> = emptyList(),
    val quality: QualityReport? = null,
    val createdAt: Long = System.currentTimeMillis(),
    val updatedAt: Long = System.currentTimeMillis(),
) {
    val requestId get() = id
}
