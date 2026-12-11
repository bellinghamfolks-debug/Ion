package com.basir.android.ui

import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.customActions
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.basir.android.data.Settings
import com.basir.android.docx.Block
import com.basir.android.docx.DocxReader
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.util.Locale

@Composable
fun ReaderScreen(nav: NavHostController, path: String, page: Int?) {
    val context = LocalContext.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()
    val settings = remember { Settings(context) }
    var blocks by remember { mutableStateOf<List<Block>?>(null) }
    var failed by remember { mutableStateOf(false) }
    val list = rememberLazyListState()
    var speakingFrom by remember { mutableIntStateOf(-1) }
    var askPage by remember { mutableStateOf(false) }
    var bookProgress by remember { mutableStateOf<String?>(null) }
    var helper by remember { mutableStateOf<String?>(null) }

    fun explainTable(rows: List<List<String>>) {
        helper = "جارٍ شرح الجدول…"
        scope.launch {
            helper = runCatching { com.basir.android.net.Assist(api(context)).table(rows, File(path).nameWithoutExtension) }
                .fold({ t -> buildString {
                    appendLine(t.overview)
                    if (t.columns.isNotEmpty()) { appendLine("الأعمدة:"); t.columns.forEach { appendLine("• $it") } }
                    if (t.highlights.isNotEmpty()) { appendLine("أبرز ما فيه:"); t.highlights.forEach { appendLine("• $it") } }
                    if (t.totals.isNotEmpty()) { appendLine("المجاميع:"); t.totals.forEach { appendLine("• $it") } }
                } }, { friendly(it) })
        }
    }
    fun translate(text: String) {
        val arabic = text.count { it in '\u0600'..'\u06FF' } > text.length / 3
        helper = "جارٍ الترجمة…"
        scope.launch {
            helper = runCatching { com.basir.android.net.Assist(api(context)).translate(listOf(text), if (arabic) "en" else "ar").firstOrNull().orEmpty() }
                .fold({ it.ifBlank { "تعذّرت الترجمة." } }, { friendly(it) })
        }
    }

    LaunchedEffect(path) {
        val read = withContext(Dispatchers.IO) { runCatching { DocxReader.read(File(path)) } }
        blocks = read.getOrNull(); failed = read.isFailure
    }
    val pages = remember(blocks) { blocks?.let { DocxReader.pages(it) } ?: emptyList() }
    LaunchedEffect(blocks, page) {
        val target = page?.let { p -> pages.firstOrNull { it.number == p } }
        if (target != null) { list.scrollToItem(target.startBlock + 1); view.announceForAccessibility("الصفحة $page") }
    }

    // Arabic text to speech, reading block after block from where you choose.
    val tts = remember { mutableStateOf<TextToSpeech?>(null) }
    DisposableEffect(Unit) {
        var engine: TextToSpeech? = null
        engine = TextToSpeech(context) { status ->
            if (status == TextToSpeech.SUCCESS) {
                engine?.language = Locale("ar")
                engine?.setSpeechRate(settings.readerSpeechRate)
                tts.value = engine
            }
        }
        onDispose { engine.stop(); engine.shutdown() }
    }
    fun speak(from: Int) {
        val engine = tts.value ?: return
        val all = blocks ?: return
        speakingFrom = from
        engine.stop()
        engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
            override fun onStart(id: String) { speakingFrom = id.toInt() }
            override fun onDone(id: String) { if (id.toInt() == all.lastIndex) speakingFrom = -1 }
            @Deprecated("Deprecated in Java") override fun onError(id: String) { speakingFrom = -1 }
        })
        all.drop(from).forEachIndexed { offset, block ->
            if (block.text.isNotBlank()) engine.speak(com.basir.android.media.Speech.pronounce(block.text), TextToSpeech.QUEUE_ADD, null, (from + offset).toString())
        }
    }
    fun stop() { tts.value?.stop(); speakingFrom = -1 }

    fun firstVisible() = (list.firstVisibleItemIndex - 1).coerceAtLeast(0)
    fun jumpHeading(forward: Boolean) {
        val all = blocks ?: return
        val start = firstVisible()
        val range = if (forward) (start + 1..all.lastIndex) else (start - 1 downTo 0)
        val target = range.firstOrNull { all[it] is Block.Heading }
        if (target == null) { view.announceForAccessibility(if (forward) "لا يوجد عنوان بعده" else "لا يوجد عنوان قبله"); return }
        scope.launch { list.scrollToItem(target + 1) }
        view.announceForAccessibility(all[target].text)
    }

    Column(Modifier.fillMaxSize()) {
        Row(Modifier.fillMaxWidth().background(Surface).padding(8.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            TextButton(onClick = { if (speakingFrom >= 0) stop() else speak(firstVisible()) }) {
                Text(if (speakingFrom >= 0) "إيقاف القراءة" else "اقرأ بصوت")
            }
            TextButton(onClick = { jumpHeading(false) }) { Text("العنوان السابق") }
            TextButton(onClick = { jumpHeading(true) }) { Text("العنوان التالي") }
            if (pages.isNotEmpty()) TextButton(onClick = { askPage = true }) { Text("انتقل إلى صفحة") }
        }
        Row(Modifier.fillMaxWidth().background(Surface).padding(horizontal = 8.dp), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            TextButton(onClick = { nav.navigate("assist?path=${android.net.Uri.encode(path)}") }) { Text("اسأل عن المستند") }
            TextButton(onClick = {
                val all = blocks ?: return@TextButton
                if (bookProgress != null) return@TextButton
                bookProgress = "جارٍ إنشاء الملف الصوتي…"
                scope.launch {
                    val out = File(File(context.cacheDir, "shared").apply { mkdirs() }, "${File(path).nameWithoutExtension}.wav")
                    val result = runCatching {
                        com.basir.android.media.Speech.audioBook(context, all.map { it.text }, out) { done, total ->
                            bookProgress = "الملف الصوتي: $done من $total"
                        }
                    }
                    bookProgress = null
                    result.onSuccess { Actions.shareFile(context, out, "audio/wav") }
                        .onFailure { view.announceForAccessibility(friendly(it)) }
                }
            }) { Text(bookProgress ?: "حفظه ملفًا صوتيًا") }
        }
        bookProgress?.let { Announced(it, size = 15) }
        when {
            failed -> BodyText("تعذّر فتح الملف في القارئ. جرّب «فتح بتطبيق آخر».")
            blocks == null -> BodyText("جارٍ فتح الملف…")
            else -> LazyColumn(state = list, modifier = Modifier.fillMaxSize().padding(horizontal = 16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)) {
                item { ScreenTitle(File(path).nameWithoutExtension) }
                itemsIndexed(blocks!!) { index, block ->
                    val highlight = if (index == speakingFrom) Modifier.background(Surface) else Modifier
                    val actions = androidx.compose.ui.Modifier.semantics {
                        customActions = listOfNotNull(
                            androidx.compose.ui.semantics.CustomAccessibilityAction("اقرأ بصوت من هنا") { speak(index); true },
                            if (block is Block.Table) androidx.compose.ui.semantics.CustomAccessibilityAction("اشرح الجدول") { explainTable(block.rows); true } else null,
                            if (block is Block.Paragraph) androidx.compose.ui.semantics.CustomAccessibilityAction("ترجم هذه الفقرة") { translate(block.text); true } else null,
                        )
                    }
                    when (block) {
                        is Block.Heading -> Text(block.text, fontSize = (26 - block.level * 2).coerceAtLeast(18).sp,
                            fontWeight = FontWeight.Bold, color = Accent,
                            modifier = highlight.then(actions).fillMaxWidth().semantics { heading() })
                        is Block.Paragraph -> Text(block.text, fontSize = 18.sp, modifier = highlight.then(actions).fillMaxWidth())
                        is Block.Table -> BasirCard(highlight.then(actions)) {
                            Text("جدول من ${block.rows.size} صفوف", color = Muted)
                            block.rows.forEach { row -> Text(row.joinToString("  |  "), fontSize = 17.sp) }
                        }
                        is Block.Image -> Text("صورة: ${block.description}", fontSize = 17.sp, color = Muted,
                            modifier = highlight.then(actions).fillMaxWidth())
                    }
                }
            }
        }
    }
    helper?.let { text ->
        AlertDialog(onDismissRequest = { helper = null }, title = { Text("بصير") },
            text = { Column(Modifier.verticalScroll(rememberScrollState())) { Announced(text) } },
            confirmButton = { TextButton(onClick = { helper = null }) { Text("إغلاق") } },
            dismissButton = { TextButton(onClick = { com.basir.android.media.Speech.say(context, text) }) { Text("اقرأ بصوت") } })
    }
    if (askPage) {
        var text by remember { mutableStateOf("") }
        AlertDialog(onDismissRequest = { askPage = false }, title = { Text("انتقل إلى صفحة") },
            text = {
                Column {
                    Text("الصفحات من ${pages.first().number} إلى ${pages.last().number}")
                    OutlinedTextField(value = text, onValueChange = { text = it.filter(Char::isDigit) },
                        label = { Text("رقم الصفحة") }, keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number))
                }
            },
            confirmButton = { TextButton(onClick = {
                val n = text.toIntOrNull()
                val target = pages.firstOrNull { it.number == n }
                askPage = false
                if (target != null) { scope.launch { list.scrollToItem(target.startBlock + 1) }; view.announceForAccessibility("الصفحة $n") }
                else view.announceForAccessibility("هذه الصفحة غير موجودة في الملف")
            }) { Text("انتقال") } },
            dismissButton = { TextButton(onClick = { askPage = false }) { Text("رجوع") } })
    }
}
