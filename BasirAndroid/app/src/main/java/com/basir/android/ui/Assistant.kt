package com.basir.android.ui

import android.content.Intent
import android.provider.CalendarContract
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Event
import androidx.compose.material.icons.filled.Help
import androidx.compose.material.icons.filled.Send
import androidx.compose.material.icons.filled.Summarize
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.basir.android.docx.Block
import com.basir.android.docx.DocxReader
import com.basir.android.net.Assist
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId

/** Questions about one result, answered only from its text, with the quotes that support the answer. */
@Composable
fun DocumentAssistScreen(nav: NavHostController, path: String) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val file = File(path)
    var text by remember { mutableStateOf<String?>(null) }
    var question by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var status by remember { mutableStateOf("") }
    var answer by remember { mutableStateOf<Assist.Answer?>(null) }
    var brief by remember { mutableStateOf<Assist.Brief?>(null) }
    var events by remember { mutableStateOf<List<Assist.Event>?>(null) }
    LaunchedEffect(path) { text = withContext(Dispatchers.IO) { runCatching { DocxReader.plainText(DocxReader.read(file)) }.getOrNull() } }

    fun go(label: String, block: suspend (Assist, String) -> Unit) {
        val content = text ?: return
        if (busy) return
        busy = true; status = label
        scope.launch {
            val result = runCatching { block(Assist(api(context)), content) }
            busy = false
            status = result.exceptionOrNull()?.let(::friendly) ?: ""
        }
    }

    Page {
        ScreenTitle("اسأل عن المستند")
        BodyText(file.nameWithoutExtension, muted = true)
        if (text == null) { BodyText("جارٍ فتح المستند…"); return@Page }
        OutlinedTextField(question, { question = it }, label = { Text("سؤالك، مثل: ما آخر موعد للسداد؟") }, modifier = Modifier.fillMaxWidth())
        PrimaryButton("اسأل", Icons.Filled.Send) {
            if (question.isBlank()) { status = "اكتب سؤالك أولًا."; return@PrimaryButton }
            go("جارٍ البحث في المستند…") { a, t -> answer = a.ask(t, question, file.nameWithoutExtension) }
        }
        SecondaryButton("ماذا يطلب مني هذا المستند؟", Icons.Filled.Help) {
            go("جارٍ القراءة…") { a, t -> brief = a.brief(t, file.nameWithoutExtension) }
        }
        SecondaryButton("المواعيد والتواريخ", Icons.Filled.Event) {
            go("جارٍ استخراج المواعيد…") { a, t -> events = a.dates(t) }
        }
        SecondaryButton("لخّص المستند", Icons.Filled.Summarize) { nav.navigate("summary/new?path=${android.net.Uri.encode(path)}") }
        if (status.isNotBlank()) Announced(status)
        answer?.let { a ->
            SectionTitle("الجواب")
            BasirCard {
                Announced(a.answer)
                if (a.quotes.isNotEmpty()) {
                    Text("من نص المستند:", color = Muted)
                    a.quotes.forEach { Text("«$it»", fontSize = 16.sp) }
                }
            }
        }
        brief?.let { b ->
            SectionTitle("ما يطلبه المستند")
            BasirCard {
                if (b.type.isNotBlank()) Text("نوعه: ${b.type}", fontSize = 17.sp)
                Announced(b.summary)
                listOf("المطلوب منك" to b.requests, "المبالغ" to b.amounts, "أوراق مطلوبة" to b.documents,
                    "للتواصل" to b.contacts, "تنبيهات" to b.warnings).forEach { (title, items) ->
                    if (items.isNotEmpty()) { SectionTitle(title); items.forEach { Text("• $it", fontSize = 17.sp) } }
                }
            }
        }
        events?.let { list ->
            SectionTitle("المواعيد: ${list.size}")
            if (list.isEmpty()) BodyText("لا توجد مواعيد في المستند.")
            list.forEach { e ->
                BasirCard {
                    Text(e.title, fontSize = 18.sp)
                    Text(listOf(e.date, e.time, e.location).filter(String::isNotBlank).joinToString("، "), fontSize = 16.sp)
                    if (e.notes.isNotBlank()) BodyText(e.notes, muted = true)
                    TextButton(onClick = { addToCalendar(context, e) }) { Text("أضفه إلى التقويم") }
                }
            }
        }
    }
}

private fun addToCalendar(context: android.content.Context, e: Assist.Event) {
    val intent = Intent(Intent.ACTION_INSERT).setData(CalendarContract.Events.CONTENT_URI)
        .putExtra(CalendarContract.Events.TITLE, e.title)
        .putExtra(CalendarContract.Events.EVENT_LOCATION, e.location)
        .putExtra(CalendarContract.Events.DESCRIPTION, e.notes)
    runCatching {
        val day = LocalDate.parse(e.date)
        val start = runCatching { LocalTime.parse(e.time) }.getOrNull()
        if (start == null) {
            intent.putExtra(CalendarContract.EXTRA_EVENT_ALL_DAY, true)
                .putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, day.atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli())
        } else {
            val begin = day.atTime(start).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli()
            val end = runCatching { day.atTime(LocalTime.parse(e.endTime)).atZone(ZoneId.systemDefault()).toInstant().toEpochMilli() }
                .getOrDefault(begin + 3_600_000)
            intent.putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, begin).putExtra(CalendarContract.EXTRA_EVENT_END_TIME, end)
        }
    }
    runCatching { context.startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
}

// ------------------------------------------------------------ Compare versions

/** Paragraph-by-paragraph changes between two versions, on the phone; an explanation from Basir on request. */
object TextDiff {
    data class Change(val kind: String, val before: String, val after: String) {
        fun spoken() = when (kind) {
            "added" -> "أُضيف: $after"
            "removed" -> "حُذف: $before"
            else -> "تغيّر من: $before\nإلى: $after"
        }
    }

    private fun key(s: String) = s.replace(Regex("[\\u064B-\\u0652\\u0640]"), "").replace(Regex("\\s+"), " ").trim()

    fun compare(oldAll: List<String>, newAll: List<String>): List<Change> {
        val old = oldAll.take(3000); val new = newAll.take(3000)
        val a = old.map(::key); val b = new.map(::key)
        // Longest common subsequence, then walk both lists.
        val n = a.size; val m = b.size
        val lcs = Array(n + 1) { IntArray(m + 1) }
        for (i in n - 1 downTo 0) for (j in m - 1 downTo 0)
            lcs[i][j] = if (a[i] == b[j]) lcs[i + 1][j + 1] + 1 else maxOf(lcs[i + 1][j], lcs[i][j + 1])
        val raw = mutableListOf<Change>()
        var i = 0; var j = 0
        while (i < n || j < m) {
            when {
                i < n && j < m && a[i] == b[j] -> { i++; j++ }
                i < n && (j == m || lcs[i + 1][j] >= lcs[i][j + 1]) -> { raw += Change("removed", old[i], ""); i++ }
                else -> { raw += Change("added", "", new[j]); j++ }
            }
        }
        // A removal right before an addition is one change.
        val merged = mutableListOf<Change>()
        var k = 0
        while (k < raw.size) {
            val c = raw[k]
            if (c.kind == "removed" && k + 1 < raw.size && raw[k + 1].kind == "added") {
                merged += Change("changed", c.before, raw[k + 1].after); k += 2
            } else { merged += c; k++ }
        }
        return merged
    }

    fun paragraphs(blocks: List<Block>) = blocks.filter { it !is Block.Heading || !it.text.startsWith("الصفحة") }
        .map { it.text.trim() }.filter { it.isNotEmpty() }
}

@Composable
fun CompareScreen() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var oldFile by remember { mutableStateOf<Pair<String, List<Block>>?>(null) }
    var newFile by remember { mutableStateOf<Pair<String, List<Block>>?>(null) }
    var changes by remember { mutableStateOf<List<TextDiff.Change>?>(null) }
    var explanation by remember { mutableStateOf<Assist.Comparison?>(null) }
    var status by remember { mutableStateOf("") }

    fun load(uri: android.net.Uri, set: (Pair<String, List<Block>>) -> Unit) {
        scope.launch {
            val name = Actions.displayName(context.contentResolver, uri)
            val result = withContext(Dispatchers.IO) {
                runCatching {
                    require(name.lowercase().endsWith(".docx")) { "اختر ملف Word. حوّل ملفات PDF أولًا من «جديد»." }
                    val tmp = File(context.cacheDir, "compare-${System.nanoTime()}.docx")
                    context.contentResolver.openInputStream(uri)!!.use { i -> tmp.outputStream().use { i.copyTo(it) } }
                    DocxReader.read(tmp).also { tmp.delete() }
                }
            }
            result.onSuccess { set(name to it); changes = null; explanation = null; status = "اختير: $name" }
                .onFailure { status = friendly(it) }
        }
    }
    val pickOld = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { it?.let { u -> load(u) { f -> oldFile = f } } }
    val pickNew = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { it?.let { u -> load(u) { f -> newFile = f } } }
    val docx = arrayOf("application/vnd.openxmlformats-officedocument.wordprocessingml.document")

    Page {
        ScreenTitle("مقارنة نسختين")
        BodyText("المقارنة الدقيقة تتم على هاتفك فقرة بفقرة. ويمكنك بعدها طلب شرح لأهم التغييرات.", muted = true)
        SecondaryButton("النسخة القديمة: ${oldFile?.first ?: "لم تُختر"}") { pickOld.launch(docx) }
        SecondaryButton("النسخة الجديدة: ${newFile?.first ?: "لم تُختر"}") { pickNew.launch(docx) }
        PrimaryButton("قارن") {
            val o = oldFile; val n = newFile
            if (o == null || n == null) { status = "اختر النسختين أولًا."; return@PrimaryButton }
            changes = TextDiff.compare(TextDiff.paragraphs(o.second), TextDiff.paragraphs(n.second))
            status = if (changes!!.isEmpty()) "النسختان متطابقتان في النص." else "عدد التغييرات: ${changes!!.size}"
        }
        if (status.isNotBlank()) Announced(status)
        changes?.takeIf { it.isNotEmpty() }?.let { list ->
            SecondaryButton("اشرح لي أهم التغييرات") {
                status = "جارٍ الشرح…"
                scope.launch {
                    runCatching {
                        Assist(api(context)).compare(DocxReader.plainText(oldFile!!.second), DocxReader.plainText(newFile!!.second))
                    }.onSuccess { explanation = it; status = "" }.onFailure { status = friendly(it) }
                }
            }
            explanation?.let { e ->
                SectionTitle("الشرح")
                BasirCard { Announced(e.summary); e.changes.forEach { Text("• $it", fontSize = 16.sp) } }
            }
            SectionTitle("التغييرات")
            list.forEachIndexed { index, c -> BasirCard { Text("${index + 1}. ${c.spoken()}", fontSize = 17.sp) } }
        }
    }
}
