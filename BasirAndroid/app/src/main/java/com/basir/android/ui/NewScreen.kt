package com.basir.android.ui

import android.app.Activity
import android.content.ClipboardManager
import android.content.Context
import android.net.Uri
import android.text.format.DateUtils
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.IntentSenderRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.Role
import androidx.compose.foundation.border
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.navigation.NavHostController
import com.basir.android.data.JobStore
import com.basir.android.data.LANGUAGES
import com.basir.android.data.ModelChoice
import com.basir.android.data.Operation
import com.basir.android.data.Settings
import com.basir.android.data.TaskOptions
import com.basir.android.data.VideoScope
import com.google.mlkit.vision.documentscanner.GmsDocumentScannerOptions
import com.google.mlkit.vision.documentscanner.GmsDocumentScanning
import com.google.mlkit.vision.documentscanner.GmsDocumentScanningResult
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

private val imageExtensions = setOf("jpg", "jpeg", "png", "heic", "webp")

/** The iPhone's New screen (TaskComposerView), section for section. */
@Composable
fun NewTaskScreen(nav: NavHostController, incoming: MutableState<List<Uri>>) {
    val context = LocalContext.current
    val view = LocalView.current
    val p = LocalPalette.current
    val settings = remember { Settings(context) }
    val scope = rememberCoroutineScope()
    val jobs by JobStore.jobs.collectAsState()
    var operation by remember { mutableStateOf(Operation.CONVERT) }
    val pending = remember { mutableStateListOf<Uri>() }
    var error by remember { mutableStateOf<String?>(null) }
    var pages by remember { mutableStateOf("") }
    var outputName by remember { mutableStateOf("") }
    var language by remember { mutableStateOf(settings.targetLanguage) }
    var includeSummary by remember { mutableStateOf(settings.includeSummary) }
    var confirm by remember { mutableStateOf(false) }
    var addMenu by remember { mutableStateOf(false) }
    val isTranslation = operation == Operation.TRANSLATE

    fun name(uri: Uri) = Actions.displayName(context.contentResolver, uri)

    fun handleSelected(uris: List<Uri>, autoStart: Boolean = false) {
        if (uris.isEmpty()) return
        error = null
        scope.launch {
            // A video goes to the video describer.
            uris.firstOrNull { (context.contentResolver.getType(it) ?: "").startsWith("video/") || name(it).substringAfterLast('.').lowercase() in Actions.videos }?.let { video ->
                Actions.start(context, video, TaskOptions(operation = Operation.DESCRIBE_VIDEO, rawMode = VideoScope.DESCRIBE.wire,
                    outputName = name(video).substringBeforeLast('.').take(110))).onSuccess { nav.navigate("job/$it") }
                    .onFailure { error = friendly(it) }
                return@launch
            }
            // Several photos become one PDF, as on the iPhone.
            val list = if (uris.size > 1 && uris.all { name(it).substringAfterLast('.').lowercase() in imageExtensions }) {
                runCatching { listOf(Uri.fromFile(imagesToPdf(context, uris, "صور مجمعة"))) }.getOrElse { error = friendly(it); return@launch }
            } else uris
            list.forEach { if (it !in pending) pending += it }
            if (autoStart) { start(context, nav, pending.toList(), operation, language, pages, outputName, includeSummary) { error = it }; pending.clear(); return@launch }
            view.announceForAccessibility("الملفات المضافة: ${list.size}. راجع الخيارات ثم ابدأ المهمة.")
        }
    }

    val files = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { handleSelected(it) }
    val photos = rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia()) { handleSelected(it) }
    val camera = rememberCamera { handleSelected(listOf(Uri.fromFile(it))) }
    val scanner = rememberLauncherForActivityResult(ActivityResultContracts.StartIntentSenderForResult()) { result ->
        if (result.resultCode == Activity.RESULT_OK) {
            GmsDocumentScanningResult.fromActivityResultIntent(result.data)?.pdf?.uri?.let { handleSelected(listOf(it)) }
        }
    }
    fun openScanner() {
        val activity = context as? Activity ?: return
        GmsDocumentScanning.getClient(GmsDocumentScannerOptions.Builder().setGalleryImportAllowed(true)
            .setResultFormats(GmsDocumentScannerOptions.RESULT_FORMAT_PDF)
            .setScannerMode(GmsDocumentScannerOptions.SCANNER_MODE_FULL).build())
            .getStartScanIntent(activity)
            .addOnSuccessListener { scanner.launch(IntentSenderRequest.Builder(it).build()) }
            .addOnFailureListener { error = "المسح الضوئي غير متاح على هذا الجهاز. يمكنك اختيار ملف أو صورة." }
    }
    fun paste() {
        val clip = (context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager).primaryClip
        val uris = (0 until (clip?.itemCount ?: 0)).mapNotNull { clip?.getItemAt(it)?.uri }
        if (uris.isEmpty()) error = "لا توجد صورة في الحافظة." else handleSelected(uris)
    }
    val mimeTypes = arrayOf("application/pdf", "image/*", "audio/*", "video/*",
        "application/vnd.openxmlformats-officedocument.presentationml.presentation",
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document")
    fun addFrom(index: Int) = when (index) {
        0 -> files.launch(mimeTypes)
        1 -> nav.navigate("tool/capture")
        2 -> openScanner()
        3 -> camera.take()
        4 -> paste()
        else -> photos.launch(androidx.activity.result.PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
    }
    val sources = listOf(
        Triple("ملف", "من تطبيق الملفات", Icons.Filled.Folder),
        Triple("تصوير موجَّه", "إرشادات صوتية لتصوير الصفحة كاملة", Icons.Filled.CenterFocusStrong),
        Triple("مسح ضوئي", "مستند متعدد الصفحات", Icons.Filled.DocumentScanner),
        Triple("كاميرا", "التقاط صورة", Icons.Filled.PhotoCamera),
        Triple("لصق", "صورة من الحافظة", Icons.Filled.ContentPaste),
        Triple("الصور", "من مكتبة الصور", Icons.Filled.PhotoLibrary),
    )

    // Shared to Basir: start at once with the usual settings.
    LaunchedEffect(incoming.value) {
        if (incoming.value.isNotEmpty()) { val uris = incoming.value; incoming.value = emptyList(); handleSelected(uris, autoStart = settings.autoStartShared) }
    }

    Page {
        // The latest result first: after a task it is what you want.
        val latest = jobs.firstOrNull { it.resultPath != null && File(it.resultPath).exists() }
        if (pending.isEmpty() && latest != null) {
            SectionTitle("آخر نتيجة")
            BasirCard {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Filled.Description, contentDescription = null, tint = p.cyan)
                    Text(if (latest.options.operation == Operation.DESCRIBE_VIDEO) latest.sourceName else File(latest.resultPath!!).nameWithoutExtension,
                        style = TextStyles.headline, color = p.primaryText)
                }
                Text(DateUtils.getRelativeTimeSpanString(latest.updatedAt).toString(), style = TextStyles.footnote, color = p.secondaryText)
                latest.quality?.let { Text(it.summarySentence(), style = TextStyles.footnote, color = p.secondaryText) }
                if (latest.options.operation == Operation.DESCRIBE_VIDEO) {
                    PrimaryButton("افتح وصف الفيديو", Icons.Filled.PlayCircle) { nav.navigate("video/${latest.id}") }
                } else {
                    PrimaryButton("قراءة في بصير", Icons.Filled.MenuBook) { nav.openReader(latest.resultPath!!) }
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        CardActionButton("معاينة", Icons.Filled.Visibility, modifier = Modifier.weight(1f)) { Actions.openWith(context, File(latest.resultPath!!)) }
                        CardActionButton("مشاركة", Icons.Filled.IosShare, modifier = Modifier.weight(1f)) { Actions.shareFile(context, File(latest.resultPath!!)) }
                    }
                }
            }
        }

        OperationPicker(operation) { operation = it }

        if (pending.isEmpty()) {
            SectionTitle("أضف ملفًا")
            TileGrid(sources) { addFrom(it) }
            if (!isTranslation) Text("حوّل ملفات PDF والعروض التقديمية والصور والتسجيلات الصوتية إلى Word.",
                style = TextStyles.footnote, color = p.secondaryText)
            ToolsSection(nav)
        } else {
            BasirCard(accent = p.success) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Row(Modifier.weight(1f)) { CardTitle("الملفات المختارة: ${pending.size}", Icons.Filled.CheckCircle) }
                    Column {
                        TextButton(onClick = { addMenu = true }) {
                            Icon(Icons.Filled.Add, contentDescription = null, tint = p.cyan); Text("إضافة ملفات", color = p.cyan)
                        }
                        DropdownMenu(expanded = addMenu, onDismissRequest = { addMenu = false }) {
                            sources.forEachIndexed { i, (t, _, icon) ->
                                DropdownMenuItem(text = { Text(t) }, leadingIcon = { Icon(icon, null) }, onClick = { addMenu = false; addFrom(i) })
                            }
                        }
                    }
                }
                val words = pending.filter { name(it).lowercase().endsWith(".docx") }
                if (words.isNotEmpty()) {
                    CardActionButton(if (words.size > 1) "تلخيص الملفات مباشرة" else "تلخيص الملف مباشرة", Icons.Filled.Summarize,
                        modifier = Modifier.fillMaxWidth()) {
                        scope.launch {
                            val copy = withContext(Dispatchers.IO) {
                                File(context.cacheDir, "sum-${System.nanoTime()}.docx").also { f ->
                                    context.contentResolver.openInputStream(words.first())!!.use { i -> f.outputStream().use { i.copyTo(it) } }
                                }
                            }
                            nav.navigate("summary/new?path=${Uri.encode(copy.absolutePath)}")
                        }
                    }
                }
                pending.toList().forEach { uri ->
                    Column(Modifier.fillMaxWidth().clip(RoundedCornerShape(16.dp)).background(p.subtleFill).padding(Spacing.m),
                        verticalArrangement = Arrangement.spacedBy(Spacing.s)) {
                        Text(name(uri), style = TextStyles.headline, color = p.primaryText)
                        Text(describe(context, uri), style = TextStyles.footnote, color = p.secondaryText)
                        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            CardActionButton("معاينة", Icons.Filled.Visibility, modifier = Modifier.weight(1f)) { preview(context, uri) }
                            CardActionButton("إزالة", Icons.Filled.Delete, modifier = Modifier.weight(1f)) { pending.remove(uri) }
                        }
                    }
                }
            }
            if (pending.any { name(it).lowercase().endsWith(".pdf") }) {
                BasirCard {
                    CardTitle("الصفحات المطلوبة", Icons.Filled.FileCopy)
                    Text("حدّد الصفحات التي تحتاجها لتقليل وقت المعالجة. مثلًا: 1-10 للصفحات من 1 إلى 10، أو 3، 7، 12 لصفحات متفرقة. اترك الحقل فارغًا لمعالجة كل الصفحات.",
                        style = TextStyles.footnote, color = p.secondaryText)
                    OutlinedTextField(pages, { pages = it }, placeholder = { Text("كل الصفحات") }, singleLine = true, modifier = Modifier.fillMaxWidth())
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        CardActionButton("أول 10 صفحات", Icons.Filled.LooksOne, modifier = Modifier.weight(1f)) { pages = "1-10" }
                        CardActionButton("كل الصفحات", Icons.Filled.SelectAll, modifier = Modifier.weight(1f)) { pages = "" }
                    }
                }
            }
            if (isTranslation) {
                BasirCard {
                    CardTitle("لغة الترجمة", Icons.Filled.Translate)
                    Choice("اختر لغة الترجمة", LANGUAGES.toList(), language) { language = it; settings.targetLanguage = it }
                    Text(translationSummary(settings), style = TextStyles.footnote, color = p.secondaryText)
                    CardActionButton("خيارات الترجمة", Icons.Filled.Tune, modifier = Modifier.fillMaxWidth()) { nav.navigate("translation-settings") }
                }
            }
            BasirCard {
                CardTitle("خيارات المهمة", Icons.Filled.Tune)
                Text("المحتوى: ${settings.outputMode.arabic}. إدراج الصور: ${if (settings.embedVisuals) "نعم" else "لا"}. شرح المعادلات: ${if (settings.includeMath) "نعم" else "لا"}. طريقة المعالجة: ${settings.model.arabic}.",
                    style = TextStyles.subheadline, color = p.secondaryText)
                SettingSwitch("إضافة ملخص في بداية الملف", includeSummary,
                    "يضيف بصير ملخصًا في بداية ملف Word ويراجع نقاطه بالرجوع إلى النص الأصلي. تجد الملخص والملف في «ملفاتي».") {
                    includeSummary = it; settings.includeSummary = it
                }
                TextButton(onClick = { nav.navigate("settings/advanced") }) {
                    Icon(Icons.Filled.Settings, null, tint = p.cyan); Text(" تعديل الخيارات", color = p.cyan, style = TextStyles.subheadline.copy(fontWeight = FontWeight.SemiBold))
                }
            }
            BasirCard {
                CardTitle("اسم الملف بعد المعالجة (اختياري)", Icons.Filled.Edit)
                OutlinedTextField(outputName, { outputName = it }, placeholder = { Text("اتركه فارغًا للاحتفاظ بالاسم الأصلي") },
                    singleLine = true, modifier = Modifier.fillMaxWidth())
            }
        }
        error?.let { InlineMessage(it, isError = true) }
        if (pending.isNotEmpty()) {
            PrimaryButton(if (isTranslation) "ابدأ الترجمة" else "ابدأ التحويل", Icons.Filled.PlayArrow) { confirm = true }
        }
    }
    if (confirm) {
        AlertDialog(onDismissRequest = { confirm = false },
            title = { Text("إرسال الملفات للمعالجة؟") },
            text = { Text("سيرسل بصير الملفات المحددة إلى خادمه لمعالجتها، ثم ينزّل النتائج إلى جهازك. عدد الملفات: ${pending.size}.") },
            confirmButton = { TextButton(onClick = {
                confirm = false
                val list = pending.toList(); pending.clear()
                scope.launch { start(context, nav, list, operation, language, pages, outputName, includeSummary) { error = it } }
            }) { Text(if (isTranslation) "ابدأ الترجمة" else "ابدأ التحويل") } },
            dismissButton = { TextButton(onClick = { confirm = false }) { Text("إلغاء") } })
    }
}

@Composable
private fun OperationPicker(operation: Operation, onChange: (Operation) -> Unit) {
    val p = LocalPalette.current
    Row(horizontalArrangement = Arrangement.spacedBy(Spacing.s), modifier = Modifier.semantics { }) {
        listOf(Triple(Operation.CONVERT, "تحويل إلى Word", Icons.Filled.Description),
            Triple(Operation.TRANSLATE, "ترجمة", Icons.Filled.Translate)).forEach { (kind, title, icon) ->
            val selected = operation == kind
            val shape = RoundedCornerShape(16.dp)
            Row(Modifier.weight(1f).clip(shape).background(if (selected) p.cyan else p.surface)
                .then(if (selected) Modifier else Modifier.border(1.dp, p.stroke, shape))
                .clickable(role = Role.Tab) { onChange(kind) }
                .semantics(mergeDescendants = true) { this.selected = selected }
                .padding(vertical = 14.dp), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
                Icon(icon, null, tint = if (selected) p.onAccent else p.primaryText)
                Text("  $title", style = TextStyles.headline, color = if (selected) p.onAccent else p.primaryText)
            }
        }
    }
}

/** "أدوات أخرى (9)": folded, with search, in the iPhone's two groups. */
@Composable
private fun ToolsSection(nav: NavHostController) {
    val p = LocalPalette.current
    val context = LocalContext.current
    val prefs = remember { context.getSharedPreferences("basir_ui", Context.MODE_PRIVATE) }
    var expanded by remember { mutableStateOf(prefs.getBoolean("tools_expanded", false)) }
    var search by remember { mutableStateOf("") }
    val groups = listOf(
        "الكاميرا والمشاهدة" to listOf(
            Tool("tool/scene", "مساعد الكاميرا", "أسئلة مترابطة حول المشهد الملتقط", Icons.Filled.CameraEnhance),
            Tool("tool/find", "العثور على غرض", "موضع الغرض داخل الصورة مع إشارات اهتزازية", Icons.Filled.CenterFocusWeak),
            Tool("tool/image", "الاستفسار عن صورة", "وصف الصورة وقراءة نصوصها والإجابة عنها", Icons.Filled.RemoveRedEye),
            Tool("tool/currency", "التعرّف على العملات", "قراءة قيمة الورقة النقدية بالكاميرا", Icons.Filled.Payments),
            Tool("video/new", "وصف الفيديو وترجمة الحوار", "تحليل المشاهد والنصوص والحوار", Icons.Filled.VideoLibrary),
        ),
        "إعداد المستندات وحمايتها" to listOf(
            Tool("tool/instant", "القراءة السريعة", "استخراج نص PDF على الجهاز، والصفحات المصوّرة عبر بصير", Icons.Filled.Bolt),
            Tool("tool/images-pdf", "إنشاء PDF من الصور", "ترتيب الصور وتجميعها في مستند واحد", Icons.Filled.Collections),
            Tool("tool/redact", "حماية بيانات المستند", "حجب المعلومات الحساسة محليًا قبل المشاركة", Icons.Filled.FrontHand),
            Tool("tool/compare", "مقارنة المستندات", "عرض الإضافات والحذف والتغييرات بين نسختين", Icons.Filled.CompareArrows),
        ),
    )
    val count = groups.sumOf { it.second.size }
    Row(Modifier.fillMaxWidth().clickable(onClickLabel = if (expanded) "طي" else "توسيع") {
        expanded = !expanded; prefs.edit().putBoolean("tools_expanded", expanded).apply()
    }.semantics(mergeDescendants = true) { heading() }.padding(vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Text("أدوات أخرى ($count)", style = TextStyles.headline, color = p.primaryText, modifier = Modifier.weight(1f))
        Icon(if (expanded) Icons.Filled.ExpandLess else Icons.Filled.ExpandMore, contentDescription = if (expanded) "موسّعة" else "مطويّة", tint = p.cyan)
    }
    if (!expanded) return
    OutlinedTextField(search, { search = it }, placeholder = { Text("البحث في الأدوات") }, singleLine = true, modifier = Modifier.fillMaxWidth())
    groups.forEach { (title, tools) ->
        val visible = tools.filter { search.isBlank() || (it.title + it.detail).contains(search, ignoreCase = true) }
        if (visible.isNotEmpty()) {
            SectionTitle(title)
            TileGrid(visible.map { Triple(it.title, it.detail, it.icon) }) { nav.navigate(visible[it].route) }
        }
    }
}

private data class Tool(val route: String, val title: String, val detail: String, val icon: androidx.compose.ui.graphics.vector.ImageVector)

private suspend fun start(context: Context, nav: NavHostController, uris: List<Uri>, operation: Operation, language: String,
                          pages: String, outputName: String, summary: Boolean, onError: (String) -> Unit) {
    val settings = Settings(context)
    val normalized = pages.map { c ->
        when (c) { in '٠'..'٩' -> '0' + (c - '٠'); in '۰'..'۹' -> '0' + (c - '۰'); '،', '؛', ';' -> ','; '–', '—', '−' -> '-'; else -> c }
    }.joinToString("").trim()
    var last: String? = null
    for (uri in uris) {
        val options = TaskOptions(operation = operation, outputMode = settings.outputMode, targetLanguage = language,
            embedVisuals = settings.embedVisuals, skipBlankPages = settings.skipBlankPages, preferPdfText = settings.preferPdfText,
            preserveLinks = settings.preserveLinks, pdfQuality = settings.pdfQuality, pageSelection = normalized,
            outputName = outputName.trim().take(110).ifEmpty { null }, wantsSummary = summary, includeMath = settings.includeMath,
            speakerNotes = settings.speakerNotes, hiddenSlides = settings.hiddenSlides, model = settings.model,
            translation = if (operation == Operation.TRANSLATE) settings.translation else null)
        Actions.start(context, uri, options).onSuccess { last = it }.onFailure { onError(friendly(it)) }
    }
    last?.let { nav.navigate("job/$it") }
}

private fun describe(context: Context, uri: Uri): String {
    val size = runCatching { context.contentResolver.openFileDescriptor(uri, "r")?.use { it.statSize } }.getOrNull() ?: -1
    val type = Actions.displayName(context.contentResolver, uri).substringAfterLast('.', "").uppercase()
    val bytes = when { size < 0 -> ""; size > 1_000_000 -> "%.1f ميجابايت".format(size / 1e6); else -> "%d كيلوبايت".format(size / 1000) }
    return listOf(type, bytes).filter { it.isNotBlank() }.joinToString("، ")
}

private fun preview(context: Context, uri: Uri) {
    val target = if (uri.scheme == "file") androidx.core.content.FileProvider.getUriForFile(context, "${context.packageName}.files", File(uri.path!!)) else uri
    runCatching {
        context.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW).setData(target)
            .addFlags(android.content.Intent.FLAG_GRANT_READ_URI_PERMISSION or android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
    }
}

private fun translationSummary(settings: Settings): String {
    val t = settings.translation
    if (t == com.basir.android.data.TranslationPrefs()) return "الترجمة أمينة للأصل ورسمية، مع الإبقاء على الأسماء والاقتباسات."
    val style = mapOf("faithful" to "أمينة للأصل", "natural" to "طبيعية", "plain" to "بلغة بسيطة")[t.style]
    return "الأسلوب: $style. الرسمية: ${if (t.formality == "formal") "رسمية" else "محايدة"}." +
        if (t.usableGlossary.isNotEmpty()) " قاموسك: ${t.usableGlossary.size} مصطلحات." else ""
}

/** Photos into one PDF page each (A4, fitted), as the iPhone does when several photos are chosen. */
suspend fun imagesToPdf(context: Context, uris: List<Uri>, title: String): File = withContext(Dispatchers.IO) {
    val out = File(File(context.cacheDir, "camera").apply { mkdirs() }, "$title.pdf")
    val document = android.graphics.pdf.PdfDocument()
    try {
        uris.forEachIndexed { index, uri ->
            val bitmap = Images.load(context, uri, 2400)
            val w = 595; val h = 842
            val page = document.startPage(android.graphics.pdf.PdfDocument.PageInfo.Builder(w, h, index + 1).create())
            val scale = minOf(w.toFloat() / bitmap.width, h.toFloat() / bitmap.height)
            val bw = bitmap.width * scale; val bh = bitmap.height * scale
            page.canvas.drawColor(android.graphics.Color.WHITE)
            page.canvas.drawBitmap(bitmap, null, android.graphics.RectF((w - bw) / 2, (h - bh) / 2, (w + bw) / 2, (h + bh) / 2),
                android.graphics.Paint(android.graphics.Paint.FILTER_BITMAP_FLAG))
            document.finishPage(page); bitmap.recycle()
        }
        out.outputStream().use { document.writeTo(it) }
    } finally { document.close() }
    out
}
