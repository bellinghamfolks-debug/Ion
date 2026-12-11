package com.basir.android.ui

import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Description
import androidx.compose.material.icons.filled.MenuBook
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.Summarize
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.basir.android.data.BasirJob
import com.basir.android.data.DocumentSummary
import com.basir.android.data.JobStatus
import com.basir.android.data.JobStore
import com.basir.android.data.ModelChoice
import com.basir.android.data.Operation
import com.basir.android.data.SummaryPoint
import com.basir.android.data.TaskOptions
import com.basir.android.docx.DocxReader
import com.basir.android.net.Assist
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonArray
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.put
import java.io.File
import java.util.UUID

private val templates = linkedMapOf("auto" to "تلقائي", "general" to "عام", "contract" to "عقد", "financial" to "مالي", "letter" to "خطاب",
    "medical" to "طبي", "study" to "مذاكرة", "report" to "تقرير", "meeting" to "اجتماع")

/** Starts a summary of one or more documents: at once when short, as a background task when long. */
@Composable
fun SummaryNewScreen(nav: NavHostController, path: String?) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val chosen = remember { mutableStateMapOf<String, String>() } // name -> text
    var template by remember { mutableStateOf("auto") }
    var study by remember { mutableStateOf(false) }
    var model by remember { mutableStateOf(ModelChoice.AUTO) }
    var status by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    val jobs by JobStore.jobs.collectAsState()

    fun addFile(file: File, name: String = file.nameWithoutExtension) {
        scope.launch {
            val text = withContext(Dispatchers.IO) { runCatching { DocxReader.plainText(DocxReader.read(file)) } }
            text.onSuccess { if (it.isBlank()) status = "لا يوجد نص في $name." else { chosen[name] = it; status = "أُضيف: $name" } }
                .onFailure { status = "تعذّر فتح $name." }
        }
    }
    androidx.compose.runtime.LaunchedEffect(path) { path?.let { addFile(File(it)) } }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        uris.forEach { uri ->
            val name = Actions.displayName(context.contentResolver, uri)
            if (!name.lowercase().endsWith(".docx")) { status = "اختر ملفات Word. حوّل ملفات PDF أولًا من «جديد» ثم لخّصها."; return@forEach }
            val tmp = File(context.cacheDir, "sum-${UUID.randomUUID()}.docx")
            context.contentResolver.openInputStream(uri)?.use { i -> tmp.outputStream().use { i.copyTo(it) } }
            addFile(tmp, name.substringBeforeLast('.'))
        }
    }

    Page {
        ScreenTitle("تلخيص مستند")
        BodyText("كل نقطة في الملخص مربوطة برقم صفحتها، ويتحقق بصير من الأرقام والاقتباسات في النص الأصلي.", muted = true)
        SectionTitle("المستندات: ${chosen.size}")
        chosen.keys.forEach { name -> Text("• $name", fontSize = 17.sp) }
        SecondaryButton("أضف ملف Word من الهاتف", Icons.Filled.Description) {
            picker.launch(arrayOf("application/vnd.openxmlformats-officedocument.wordprocessingml.document"))
        }
        val ready = jobs.filter { it.options.operation.makesWord && it.resultPath != null && File(it.resultPath).exists() }.take(8)
        if (ready.isNotEmpty()) {
            SectionTitle("أو اختر من ملفاتك")
            ready.forEach { job -> SecondaryButton(File(job.resultPath!!).nameWithoutExtension) { addFile(File(job.resultPath)) } }
        }
        SectionTitle("نوع المستند")
        templates.forEach { (k, v) ->
            Text((if (template == k) "◉ " else "○ ") + v, fontSize = 17.sp, modifier = Modifier.fillMaxWidth()
                .clickable { template = k }.semantics { role = Role.RadioButton; stateDescription = if (template == k) "محدد" else "غير محدد" })
        }
        SettingSwitch("بطاقات مراجعة واختبار قصير", study, "للمذاكرة: أسئلة اختيار من متعدد مع الإجابة والشرح.") { study = it }
        SectionTitle("الدقة")
        ModelChoice.entries.forEach { m ->
            Text((if (model == m) "◉ " else "○ ") + m.arabic, fontSize = 17.sp, modifier = Modifier.fillMaxWidth()
                .clickable { model = m }.semantics { role = Role.RadioButton; stateDescription = if (model == m) "محدد" else "غير محدد" })
        }
        PrimaryButton(if (busy) "جارٍ التلخيص…" else "لخّص", Icons.Filled.Summarize) {
            if (busy) return@PrimaryButton
            if (chosen.isEmpty()) { status = "أضف مستندًا أولًا."; return@PrimaryButton }
            busy = true; status = "جارٍ التلخيص. قد يستغرق دقيقة أو أكثر للمستندات الطويلة."
            val names = chosen.keys.toList()
            val title = if (names.size == 1) names.first() else "ملخص ${names.size} مستندات"
            val request = buildJsonObject {
                if (names.size == 1) put("text", chosen[names.first()]!!)
                else put("files", buildJsonArray { names.forEach { n -> add(buildJsonObject { put("name", n.take(190)); put("text", chosen[n]!!) }) } })
                put("title", title.take(290)); put("language", "ar")
                put("template", if (names.size > 1 && template == "auto") "multi" else template)
                put("include_study", study); put("choice", model.wire)
            }.toString()
            scope.launch {
                val result = runCatching { saveOrStart(context, request, title, model) }
                busy = false
                result.onSuccess { id -> status = ""; nav.navigate(if (JobStore.get(id)?.status == JobStatus.COMPLETED) "summary/view/$id" else "job/$id") }
                    .onFailure { status = friendly(it) }
            }
        }
        if (status.isNotBlank()) Announced(status)
    }
}

/** A short document is summarized at once; a long one becomes a background task (with its notification). */
private suspend fun saveOrStart(context: android.content.Context, request: String, title: String, model: ModelChoice): String {
    val api = api(context)
    val summary = Assist(api).summarize(request)
    if (summary == null) {
        val file = File(context.cacheDir, "summary.json").apply { writeText(request) }
        return Actions.startFile(context, file, "$title.json",
            TaskOptions(operation = Operation.SUMMARIZE, rawMode = "summary", model = model, outputName = title.take(110))).getOrThrow()
    }
    val id = UUID.randomUUID().toString().uppercase()
    val data = File(File(context.filesDir, "data").apply { mkdirs() }, "summary-$id.json").apply { writeText(summary) }
    val docx = withContext(Dispatchers.IO) {
        runCatching {
            val bytes = api.postJson("/api/summaries/document", "{\"summary\":$summary,\"title\":${JsonPrimitive(title)}}", 60,
                "application/vnd.openxmlformats-officedocument.wordprocessingml.document")
            File(File(context.filesDir, "results").apply { mkdirs() }, "${title.replace(Regex("[\\\\/:*?\"<>|]"), " ")} (ملخص).docx")
                .apply { writeBytes(bytes) }
        }.getOrNull()
    }
    JobStore.add(BasirJob(id = id, sourcePath = "", sourceName = title, sourceBytes = 0,
        options = TaskOptions(operation = Operation.SUMMARIZE, rawMode = "summary", model = model),
        status = JobStatus.COMPLETED, percent = 100, resultPath = docx?.absolutePath, dataPath = data.absolutePath))
    return id
}

@Composable
fun SummaryViewScreen(nav: NavHostController, id: String) {
    val context = LocalContext.current
    val jobs by JobStore.jobs.collectAsState()
    val job = jobs.firstOrNull { it.id == id }
    val summary = remember(job?.dataPath) { job?.dataPath?.let { runCatching { DocumentSummary.parse(File(it).readText()) }.getOrNull() } }
    Page {
        ScreenTitle("الملخص")
        if (job == null || summary == null) { BodyText("الملخص غير متاح."); return@Page }
        BodyText(job.sourceName, muted = true)
        job.resultPath?.let { path ->
            PrimaryButton("اقرأ الملخص كاملًا في القارئ", Icons.Filled.MenuBook) { nav.openReader(path) }
            SecondaryButton("مشاركة ملف Word للملخص", Icons.Filled.Share) { Actions.shareFile(context, File(path)) }
        }
        if (summary.pagesTotal > 0 || summary.pointsTotal > 0) {
            BodyText("تحقق بصير من ${summary.pointsVerified} من ${summary.pointsTotal} نقطة في النص الأصلي، وغطّى ${summary.pagesCovered} من ${summary.pagesTotal} صفحة.", muted = true)
        }
        if (summary.oneLine.isNotBlank()) { SectionTitle("في سطر"); BodyText(summary.oneLine) }
        if (summary.short.isNotBlank()) { SectionTitle("باختصار"); BodyText(summary.short) }
        if (summary.keyPoints.isNotEmpty()) { SectionTitle("النقاط الرئيسية"); summary.keyPoints.forEach { PointRow(it) } }
        summary.groups.forEach { g -> SectionTitle(g.heading); g.points.forEach { PointRow(it) } }
        listOf("تنبيهات" to summary.warnings, "أوراق مطلوبة" to summary.documentsNeeded, "للتواصل" to summary.contacts).forEach { (t, items) ->
            if (items.isNotEmpty()) { SectionTitle(t); items.forEach { Text("• $it", fontSize = 17.sp) } }
        }
        if (summary.sections.isNotEmpty()) {
            SectionTitle("الأقسام")
            summary.sections.forEach { s ->
                BasirCard {
                    Text(s.title + if (s.firstPage > 0) " (الصفحات ${s.firstPage} إلى ${s.lastPage})" else "", fontSize = 18.sp)
                    BodyText(s.summary)
                }
            }
        }
        if (summary.easyRead.isNotBlank()) { SectionTitle("بلغة سهلة"); BodyText(summary.easyRead) }
        if (summary.cards.isNotEmpty()) {
            SectionTitle("بطاقات المراجعة: ${summary.cards.size}")
            summary.cards.forEach { card ->
                var flipped by remember { mutableStateOf(false) }
                BasirCard(Modifier.clickable(onClickLabel = if (flipped) "اعرض السؤال" else "اعرض الجواب") { flipped = !flipped }) {
                    Announced(if (flipped) "الجواب: ${card.back}" else card.front)
                }
            }
        }
        if (summary.quiz.isNotEmpty()) {
            SectionTitle("اختبر نفسك: ${summary.quiz.size} أسئلة")
            summary.quiz.forEachIndexed { qi, q ->
                var picked by remember { mutableIntStateOf(-1) }
                BasirCard {
                    Text("${qi + 1}. ${q.question}", fontSize = 18.sp)
                    q.choices.forEachIndexed { i, choice ->
                        Text((if (picked == i) "◉ " else "○ ") + choice, fontSize = 17.sp, modifier = Modifier.fillMaxWidth()
                            .clickable { picked = i }.semantics { role = Role.RadioButton })
                    }
                    if (picked >= 0) Announced((if (picked == q.answer) "صحيح. " else "غير صحيح. الصواب: ${q.choices.getOrNull(q.answer) ?: ""}. ") + q.explanation)
                }
            }
        }
        if (summary.notice.isNotBlank()) BodyText(summary.notice, muted = true)
    }
}

@Composable
private fun PointRow(p: SummaryPoint) {
    Text("• " + p.spoken() + if (!p.verified && p.quote.isNotBlank()) " (لم يُعثر على نصها حرفيًا)" else "", fontSize = 17.sp)
}
