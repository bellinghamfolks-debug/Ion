package com.basir.android.ui

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Description
import androidx.compose.material.icons.filled.MenuBook
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Save
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.Stop
import androidx.compose.material.icons.filled.SupportAgent
import androidx.compose.material.icons.filled.VolumeUp
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExposedDropdownMenuBox
import androidx.compose.material3.ExposedDropdownMenuDefaults
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.MenuAnchorType
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.SegmentedButton
import androidx.compose.material3.SegmentedButtonDefaults
import androidx.compose.material3.SingleChoiceSegmentedButtonRow
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableState
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.basir.android.data.BasirJob
import com.basir.android.data.JobStatus
import com.basir.android.data.JobStore
import com.basir.android.data.LANGUAGES
import com.basir.android.data.Operation
import com.basir.android.data.OutputMode
import com.basir.android.data.Settings
import com.basir.android.data.TaskOptions
import com.basir.android.net.BasirApi
import com.basir.android.work.Notifier
import kotlinx.coroutines.launch
import java.io.File

private const val LEGAL_BASE = "https://basir-convert-api-1045442243599.europe-west4.run.app"

@Composable
private fun ScreenColumn(content: @Composable () -> Unit) {
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) { content() }
}

// ---------------------------------------------------------------- Key setup

@Composable
fun KeySetupScreen(onDone: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var key by remember { mutableStateOf("") }
    var message by remember { mutableStateOf<String?>(null) }
    var checking by remember { mutableStateOf(false) }
    ScreenColumn {
        ScreenTitle("مرحبًا بك في بصير")
        BodyText("لتشغيل بصير على هذا الهاتف، أدخل مفتاح الوصول إلى الخادم مرة واحدة. يُحفظ مشفّرًا على جهازك فقط.")
        OutlinedTextField(value = key, onValueChange = { key = it }, label = { Text("مفتاح الوصول") },
            singleLine = true, visualTransformation = PasswordVisualTransformation(), modifier = Modifier.fillMaxWidth())
        PrimaryButton(if (checking) "جارٍ التحقق…" else "تحقق وحفظ") {
            if (checking || key.isBlank()) return@PrimaryButton
            checking = true
            scope.launch {
                val ok = runCatching { BasirApi(key.trim()).health() }
                checking = false
                if (ok.getOrDefault(false)) {
                    Settings(context).clientToken = key.trim()
                    onDone()
                } else {
                    message = if (ok.exceptionOrNull()?.message == "unauthorized") "المفتاح غير صحيح. تحقق منه وأعد المحاولة."
                    else "تعذّر الوصول إلى الخادم. تحقق من الاتصال وأعد المحاولة."
                }
            }
        }
        message?.let { Text(it, color = Danger, modifier = Modifier.semantics { liveRegion = LiveRegionMode.Assertive }) }
    }
}

// ---------------------------------------------------------------- New task

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun NewTaskScreen(nav: NavHostController, incoming: MutableState<List<Uri>>) {
    val context = LocalContext.current
    val settings = remember { Settings(context) }
    val scope = rememberCoroutineScope()
    val jobs by JobStore.jobs.collectAsState()
    var operation by remember { mutableStateOf(Operation.CONVERT) }
    var language by remember { mutableStateOf(settings.targetLanguage) }
    var mode by remember { mutableStateOf(settings.outputMode) }
    var error by remember { mutableStateOf<String?>(null) }
    var advanced by remember { mutableStateOf(false) }
    var pages by remember { mutableStateOf("") }
    var outputName by remember { mutableStateOf("") }
    var wantsSummary by remember { mutableStateOf(false) }
    var math by remember { mutableStateOf(false) }
    var notes by remember { mutableStateOf(false) }
    var hidden by remember { mutableStateOf(false) }
    var rotation by remember { mutableStateOf(0) }
    var quality by remember { mutableStateOf("balanced") }
    var model by remember { mutableStateOf(com.basir.android.data.ModelChoice.AUTO) }

    fun normalizedPages() = pages.map { c ->
        when (c) {
            in '\u0660'..'\u0669' -> '0' + (c - '\u0660'); in '\u06F0'..'\u06F9' -> '0' + (c - '\u06F0')
            '،', '؛', ';' -> ','; '–', '—', '−', '‐', '‑' -> '-'; else -> c
        }
    }.joinToString("").trim()

    fun options() = TaskOptions(operation = operation, outputMode = mode, targetLanguage = language,
        skipBlankPages = settings.skipBlankPages, pageSelection = normalizedPages(),
        outputName = outputName.trim().take(110).ifEmpty { null }, wantsSummary = wantsSummary, includeMath = math,
        speakerNotes = notes, hiddenSlides = hidden, rotation = rotation, pdfQuality = quality, model = model,
        translation = if (operation == Operation.TRANSLATE) settings.translation else null)

    fun startAll(uris: List<Uri>) {
        scope.launch {
            var last: String? = null
            for (uri in uris) {
                val mime = context.contentResolver.getType(uri).orEmpty()
                val name = Actions.displayName(context.contentResolver, uri)
                if (mime.startsWith("video/") || name.substringAfterLast('.').lowercase() in Actions.videos) {
                    Actions.start(context, uri, TaskOptions(operation = Operation.DESCRIBE_VIDEO,
                        rawMode = com.basir.android.data.VideoScope.DESCRIBE.wire, outputName = name.substringBeforeLast('.').take(110)))
                        .onSuccess { last = it }.onFailure { error = friendly(it) }
                } else {
                    Actions.start(context, uri, options()).onSuccess { last = it }.onFailure { error = friendly(it) }
                }
            }
            last?.let { nav.navigate("job/$it") }
        }
    }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenMultipleDocuments()) { uris ->
        if (uris.isNotEmpty()) startAll(uris)
    }
    // Shared to Basir: start at once with the usual settings.
    LaunchedEffect(incoming.value) {
        if (incoming.value.isNotEmpty()) { val uris = incoming.value; incoming.value = emptyList(); startAll(uris) }
    }

    ScreenColumn {
        val latest = jobs.firstOrNull { it.resultPath != null && File(it.resultPath).exists() }
        if (latest != null) {
            SectionTitle("آخر نتيجة")
            BasirCard {
                Text(latest.sourceName, fontSize = 18.sp)
                latest.quality?.let { BodyText(it.summarySentence(), muted = true) }
                if (latest.options.operation == Operation.DESCRIBE_VIDEO) {
                    PrimaryButton("افتح وصف الفيديو", Icons.Filled.MenuBook) { nav.navigate("video/${latest.id}") }
                } else {
                    PrimaryButton("قراءة في بصير", Icons.Filled.MenuBook) { nav.openReader(latest.resultPath!!) }
                    SecondaryButton("اسأل عن المستند") { nav.navigate("assist?path=${Uri.encode(latest.resultPath!!)}") }
                    SecondaryButton("مشاركة", Icons.Filled.Share) { Actions.shareFile(context, File(latest.resultPath!!)) }
                }
            }
        }
        SectionTitle("ماذا تريد أن تفعل؟")
        SingleChoiceSegmentedButtonRow(Modifier.fillMaxWidth()) {
            val ops = listOf(Operation.CONVERT, Operation.TRANSLATE)
            ops.forEachIndexed { index, op ->
                SegmentedButton(selected = operation == op, onClick = { operation = op },
                    shape = SegmentedButtonDefaults.itemShape(index, ops.size)) { Text(op.arabic) }
            }
        }
        if (operation == Operation.TRANSLATE) {
            Choice("لغة الترجمة", LANGUAGES.toList(), language) {
                language = it; settings.targetLanguage = it
            }
            SecondaryButton("تفضيلات الترجمة") { nav.navigate("translation-settings") }
        } else {
            Choice("شكل النتيجة", OutputMode.entries.map { it to it.arabic }, mode) { mode = it; settings.outputMode = it }
        }
        SettingSwitch("خيارات متقدمة", advanced, "الصفحات، اسم الملف، الملخص، المعادلات، الملاحظات، الدقة.") { advanced = it }
        if (advanced) {
            BasirCard {
                OutlinedTextField(value = pages, onValueChange = { pages = it }, label = { Text("الصفحات، مثل: 1-5، 9 (فارغ = الكل)") },
                    singleLine = true, modifier = Modifier.fillMaxWidth())
                OutlinedTextField(value = outputName, onValueChange = { outputName = it }, label = { Text("اسم ملف النتيجة (اختياري)") },
                    singleLine = true, modifier = Modifier.fillMaxWidth())
                SettingSwitch("ملخص مع التحويل", wantsSummary, "ملخص موثّق بالصفحات يُحفظ مع ملف Word.") { wantsSummary = it }
                SettingSwitch("المعادلات الرياضية", math, "تُكتب المعادلات بصيغة يقرؤها قارئ الشاشة.") { math = it }
                SettingSwitch("ملاحظات المتحدث في العروض", notes) { notes = it }
                SettingSwitch("الشرائح المخفية", hidden) { hidden = it }
                Choice("تدوير الصفحات", listOf(0 to "بلا تدوير", 90 to "90 درجة", 180 to "180 درجة", 270 to "270 درجة"), rotation) { rotation = it }
                Choice("جودة قراءة الصفحات المصوّرة", listOf("fast" to "سريعة", "balanced" to "متوازنة (موصى بها)", "accurate" to "أعلى دقة"), quality) { quality = it }
                Choice("نموذج القراءة", com.basir.android.data.ModelChoice.entries.map { it to it.arabic }, model) { model = it }
            }
        }
        PrimaryButton("اختر ملفًا", Icons.Filled.Description) {
            picker.launch(arrayOf("application/pdf", "image/*",
                "application/vnd.openxmlformats-officedocument.presentationml.presentation",
                "application/vnd.openxmlformats-officedocument.wordprocessingml.document", "audio/*", "video/*"))
        }
        BodyText("حوّل ملفات PDF والعروض التقديمية والصور والتسجيلات الصوتية إلى Word، أو ترجمها. والفيديو يُوصف مشهدًا مشهدًا. يمكنك أيضًا مشاركة أي ملف إلى بصير من التطبيقات الأخرى.", muted = true)
        SecondaryButton("صوّر مستندًا ورقيًا", Icons.Filled.Description) { nav.navigate("tool/capture") }
        error?.let { Text(it, color = Danger, modifier = Modifier.semantics { liveRegion = LiveRegionMode.Assertive }) }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun <T> Choice(label: String, options: List<Pair<T, String>>, selected: T, onSelect: (T) -> Unit) {
    var open by remember { mutableStateOf(false) }
    ExposedDropdownMenuBox(expanded = open, onExpandedChange = { open = it }) {
        OutlinedTextField(
            value = options.firstOrNull { it.first == selected }?.second.orEmpty(), onValueChange = {},
            readOnly = true, label = { Text(label) },
            trailingIcon = { ExposedDropdownMenuDefaults.TrailingIcon(expanded = open) },
            modifier = Modifier.fillMaxWidth().menuAnchor(MenuAnchorType.PrimaryNotEditable),
        )
        androidx.compose.material3.DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            options.forEach { (value, text) ->
                DropdownMenuItem(text = { Text(text) }, onClick = { onSelect(value); open = false })
            }
        }
    }
}

// ---------------------------------------------------------------- Job details

@Composable
fun JobScreen(nav: NavHostController, id: String) {
    val context = LocalContext.current
    val view = LocalView.current
    val scope = rememberCoroutineScope()
    val jobs by JobStore.jobs.collectAsState()
    val job = jobs.firstOrNull { it.id == id } ?: run { ScreenColumn { BodyText("المهمة غير موجودة.") }; return }
    val settings = remember { Settings(context) }
    var confirmCancel by remember { mutableStateOf(false) }
    val export = rememberLauncherForActivityResult(
        ActivityResultContracts.CreateDocument("application/vnd.openxmlformats-officedocument.wordprocessingml.document")
    ) { uri -> if (uri != null && job.resultPath != null) Actions.exportTo(context, File(job.resultPath), uri) }

    // TalkBack: announce each stage and every tenth, unless muted.
    var lastAnnounced by remember { mutableStateOf("") }
    LaunchedEffect(job.status, job.percent / 10) {
        val key = "${job.status}-${job.percent / 10}"
        if (settings.progressAnnouncements && key != lastAnnounced && job.status.isActive) {
            lastAnnounced = key
            view.announceForAccessibility(Notifier.statusSentence(job))
        }
    }
    LaunchedEffect(job.status) {
        if (job.status.isFinished) view.announceForAccessibility("${job.sourceName}: ${job.status.arabic}")
    }

    ScreenColumn {
        ScreenTitle(job.sourceName)
        BasirCard {
            Text(job.status.arabic, fontSize = 20.sp,
                color = when (job.status) { JobStatus.FAILED -> Danger; JobStatus.PARTIAL -> Warning; JobStatus.COMPLETED -> Success; else -> Accent })
            if (job.status.isActive) {
                Text(Notifier.statusSentence(job), fontSize = 17.sp,
                    modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite })
                LinearProgressIndicator(progress = { job.percent / 100f }, modifier = Modifier.fillMaxWidth()
                    .semantics { contentDescription = "التقدم ${job.percent} بالمئة" })
                PrimaryButton("أين وصلت المهمة؟", Icons.Filled.VolumeUp) {
                    view.announceForAccessibility(Notifier.statusSentence(job))
                }
                job.detail?.takeIf { job.status == JobStatus.WAITING_NETWORK }?.let { BodyText(it, muted = true) }
                if (job.status == JobStatus.PROCESSING && job.options.operation.makesWord && job.serverJobId != null) {
                    SecondaryButton("اقرأ ما جهز حتى الآن", Icons.Filled.MenuBook) {
                        scope.launch {
                            runCatching { api(context).readingPreview(job.requestId, job.serverJobId) }
                                .onSuccess { pages ->
                                    if (pages.isEmpty()) view.announceForAccessibility("لم تجهز صفحات بعد. حاول بعد قليل.")
                                    else {
                                        val f = File(File(context.filesDir, "made").apply { mkdirs() }, "${job.sourceName.substringBeforeLast('.')} (قراءة أولية).txt")
                                        f.writeText(pages.joinToString("\n\n") { (n, t) -> "الصفحة $n\n$t" })
                                        nav.openReader(f.absolutePath)
                                    }
                                }.onFailure { view.announceForAccessibility(friendly(it)) }
                        }
                    }
                }
                SecondaryButton("إلغاء المهمة", Icons.Filled.Stop) { confirmCancel = true }
            }
            job.error?.let { Text(it, color = Danger) }
            if (job.status == JobStatus.FAILED || job.status == JobStatus.CANCELLED) {
                PrimaryButton("إعادة المحاولة", Icons.Filled.Refresh) { Actions.retry(context, job) }
            }
            if (job.options.operation == Operation.DESCRIBE_VIDEO && job.dataPath != null) {
                PrimaryButton("افتح وصف الفيديو", Icons.Filled.MenuBook) { nav.navigate("video/${job.id}") }
            } else job.resultPath?.let { path ->
                if (job.dataPath != null) PrimaryButton("اعرض الملخص", Icons.Filled.MenuBook) { nav.navigate("summary/view/${job.id}") }
                PrimaryButton("قراءة في بصير", Icons.Filled.MenuBook) { nav.openReader(path) }
                SecondaryButton("اسأل عن المستند") { nav.navigate("assist?path=${Uri.encode(path)}") }
                if (job.options.operation.makesWord) SecondaryButton("لخّص المستند") { nav.navigate("summary/new?path=${Uri.encode(path)}") }
                SecondaryButton("مشاركة", Icons.Filled.Share) { Actions.shareFile(context, File(path)) }
                SecondaryButton("حفظ في الملفات", Icons.Filled.Save) { export.launch(File(path).name) }
                SecondaryButton("فتح بتطبيق آخر", Icons.Filled.Description) { Actions.openWith(context, File(path)) }
            }
        }
        job.quality?.let { quality ->
            SectionTitle("تقرير الجودة")
            BasirCard {
                Text(quality.summarySentence(), fontSize = 17.sp)
                if (quality.reviewPages.isNotEmpty()) {
                    Text("صفحات للمراجعة: ${quality.reviewPages.size}. انقر مرتين على صفحة لفتحها في القارئ.",
                        color = MaterialTheme.colorScheme.onSurfaceVariant)
                    quality.reviewPages.forEach { page ->
                        Text(page.spoken(), fontSize = 16.sp, modifier = Modifier.fillMaxWidth()
                            .clickable(onClickLabel = "فتح الصفحة في القارئ") {
                                job.resultPath?.let { nav.openReader(it, page.page) }
                            }.padding(vertical = 6.dp))
                    }
                }
                if (job.failedPages.isNotEmpty()) {
                    BodyText("تعذّرت قراءة الصفحات: ${job.failedPages.joinToString("، ")}. حُفظت صورها في أماكنها داخل الملف.", muted = true)
                }
            }
        }
        job.serverJobId?.let { BodyText("رقم المهمة على الخادم: $it", muted = true) }
        SecondaryButton("إرسال تقرير تشخيصي كامل", Icons.Filled.SupportAgent) {
            Actions.shareFile(context, Actions.diagnosticReport(context, job), "text/plain")
        }
    }
    if (confirmCancel) {
        AlertDialog(onDismissRequest = { confirmCancel = false },
            title = { Text("إلغاء هذه المهمة؟") },
            text = { Text("سيتوقف الخادم عن معالجتها.") },
            confirmButton = { TextButton(onClick = { confirmCancel = false; scope.launch { Actions.cancel(context, job) } }) { Text("إلغاء المهمة") } },
            dismissButton = { TextButton(onClick = { confirmCancel = false }) { Text("رجوع") } })
    }
}

// ---------------------------------------------------------------- My files

@Composable
fun FilesScreen(nav: NavHostController) {
    val context = LocalContext.current
    val jobs by JobStore.jobs.collectAsState()
    var query by remember { mutableStateOf("") }
    var confirmDelete by remember { mutableStateOf<BasirJob?>(null) }
    val active = jobs.filter { it.status.isActive }
    val ready = jobs.filter { it.resultPath != null && File(it.resultPath).exists() }
        .filter { query.isBlank() || it.sourceName.contains(query, ignoreCase = true) }
    LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item { ScreenTitle("ملفاتي") }
        if (active.isNotEmpty()) {
            item { SectionTitle("قيد العمل: ${active.size}") }
            items(active, key = { "a" + it.id }) { job ->
                BasirCard(Modifier.clickable(onClickLabel = "فتح المهمة") { nav.navigate("job/${job.id}") }
                    .semantics(mergeDescendants = true) {}) {
                    Text(job.sourceName, fontSize = 18.sp)
                    BodyText(Notifier.statusSentence(job), muted = true)
                }
            }
        }
        item {
            OutlinedTextField(value = query, onValueChange = { query = it }, label = { Text("ابحث في ملفاتك") },
                singleLine = true, modifier = Modifier.fillMaxWidth())
        }
        if (ready.isEmpty()) item { BodyText("لا توجد ملفات محفوظة بعد. ابدأ من تبويب «جديد».", muted = true) }
        items(ready, key = { it.id }) { job ->
            val path = job.resultPath!!
            val open: () -> Unit = when {
                job.options.operation == Operation.DESCRIBE_VIDEO -> { { nav.navigate("video/${job.id}") } }
                else -> { { nav.openReader(path) } }
            }
            BasirCard(Modifier
                .semantics(mergeDescendants = true) {
                    // One stop per file; swipe up or down for the other actions.
                    onClick(label = "فتح") { open(); true }
                    customActions = listOf(
                        CustomAccessibilityAction("مشاركة") { Actions.shareFile(context, File(path), if (path.endsWith(".json")) "application/json" else "application/vnd.openxmlformats-officedocument.wordprocessingml.document"); true },
                        CustomAccessibilityAction("اسأل عن المستند") { nav.navigate("assist?path=${Uri.encode(path)}"); true },
                        CustomAccessibilityAction("تفاصيل المهمة وتقرير الجودة") { nav.navigate("job/${job.id}"); true },
                        CustomAccessibilityAction("حذف") { confirmDelete = job; true },
                    )
                }
                .clickable { open() }) {
                Text(if (job.options.operation == Operation.DESCRIBE_VIDEO) "وصف: " + job.sourceName.substringBeforeLast('.') else File(path).nameWithoutExtension, fontSize = 18.sp)
                job.quality?.let { BodyText(it.summarySentence(), muted = true) }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    TextButton(onClick = { Actions.shareFile(context, File(path)) }) { Text("مشاركة") }
                    TextButton(onClick = { nav.navigate("job/${job.id}") }) { Text("التفاصيل") }
                    TextButton(onClick = { confirmDelete = job }) { Text("حذف") }
                }
            }
        }
    }
    confirmDelete?.let { job ->
        AlertDialog(onDismissRequest = { confirmDelete = null }, title = { Text("حذف الملف؟") },
            text = { Text(job.sourceName) },
            confirmButton = { TextButton(onClick = { Actions.delete(context, job, true); confirmDelete = null }) { Text("حذف") } },
            dismissButton = { TextButton(onClick = { confirmDelete = null }) { Text("رجوع") } })
    }
}

// ---------------------------------------------------------------- Tasks

@Composable
fun TasksScreen(nav: NavHostController) {
    val jobs by JobStore.jobs.collectAsState()
    LazyColumn(Modifier.fillMaxSize().padding(horizontal = 16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
        item { ScreenTitle("المهام") }
        if (jobs.isEmpty()) item { BodyText("لا توجد مهام.", muted = true) }
        items(jobs, key = { it.id }) { job ->
            BasirCard(Modifier.clickable(onClickLabel = "فتح المهمة") { nav.navigate("job/${job.id}") }
                .semantics(mergeDescendants = true) {}) {
                Text(job.sourceName, fontSize = 18.sp)
                BodyText(if (job.status.isActive) Notifier.statusSentence(job) else job.status.arabic, muted = true)
            }
        }
    }
}

// ---------------------------------------------------------------- Settings

@Composable
fun SettingsScreen(onContact: () -> Unit = {}, onTour: () -> Unit = {}) {
    val context = LocalContext.current
    val settings = remember { Settings(context) }
    var compact by remember { mutableStateOf(settings.preferCompactResult) }
    var skipBlank by remember { mutableStateOf(settings.skipBlankPages) }
    var announce by remember { mutableStateOf(settings.progressAnnouncements) }
    var notify by remember { mutableStateOf(settings.notificationsEnabled) }
    var wifi by remember { mutableStateOf(settings.wifiOnly) }
    var confirmReset by remember { mutableStateOf(false) }
    var changeKey by remember { mutableStateOf(false) }
    if (changeKey) { KeySetupScreen { changeKey = false }; return }
    ScreenColumn {
        ScreenTitle("الإعدادات")
        SectionTitle("الأساسيات")
        BasirCard {
            SettingSwitch("تنزيل نسخة أصغر من ملف Word", compact, "النص كما هو تمامًا؛ تُحفظ صور الصفحات بحجم أصغر.") { compact = it; settings.preferCompactResult = it }
            SettingSwitch("تخطي الصفحات الفارغة", skipBlank, "عند إيقافه تبقى كل صفحة فارغة بعبارة «صفحة فارغة».") { skipBlank = it; settings.skipBlankPages = it }
            SettingSwitch("إعلانات التقدم بصوت TalkBack", announce) { announce = it; settings.progressAnnouncements = it }
            SettingSwitch("إشعار عند اكتمال المهمة", notify) { notify = it; settings.notificationsEnabled = it }
            SettingSwitch("استخدام Wi-Fi فقط", wifi) { wifi = it; settings.wifiOnly = it }
        }
        SectionTitle("الإشعارات")
        BasirCard {
            val enabled = androidx.core.app.NotificationManagerCompat.from(context).areNotificationsEnabled()
            BodyText(if (enabled) "إشعارات بصير مسموحة على هذا الهاتف. بعد رفع الملف تستمر المعالجة حتى لو أغلقت التطبيق، ويصلك إشعار عند الاكتمال."
                else "إشعارات بصير متوقفة، فلن تعرف بانتهاء المهام. فعّلها من إعدادات الهاتف.")
            SecondaryButton("إعدادات إشعارات بصير") {
                context.startActivity(android.content.Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                    .putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, context.packageName).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
            }
            SecondaryButton("إرسال إشعار تجريبي") {
                com.basir.android.work.Notifier.test(context)
            }
        }
        SectionTitle("القراءة بصوت")
        BasirCard {
            var rate by remember { mutableStateOf(settings.readerSpeechRate) }
            Text("سرعة الصوت: ${"%.1f".format(rate)}", fontSize = 17.sp)
            androidx.compose.material3.Slider(value = rate, onValueChange = { rate = (it * 10).toInt() / 10f },
                onValueChangeFinished = { settings.readerSpeechRate = rate; com.basir.android.media.Speech.setRate(rate)
                    com.basir.android.media.Speech.say(context, "هذه هي السرعة الجديدة") },
                valueRange = 0.5f..2.5f, steps = 19, modifier = Modifier.semantics { contentDescription = "سرعة الصوت" })
        }
        SectionTitle("الخصوصية والتخزين")
        BasirCard {
            var lock by remember { mutableStateOf(settings.appLock) }
            SettingSwitch("قفل بصير ببصمة الإصبع أو الوجه أو رمز الهاتف", lock, "يُطلب عند فتح التطبيق.") { lock = it; settings.appLock = it }
            var keep by remember { mutableStateOf(settings.keepDays) }
            Choice("حذف النتائج القديمة تلقائيًا", listOf(0 to "لا تحذف", 7 to "بعد أسبوع", 30 to "بعد شهر", 90 to "بعد 3 أشهر"), keep) {
                keep = it; settings.keepDays = it
            }
            var used by remember { mutableStateOf(storageUsed(context)) }
            BodyText("يستخدم بصير ${used} على هاتفك.", muted = true)
            SecondaryButton("تنظيف الملفات المؤقتة") {
                context.cacheDir.listFiles()?.forEach { it.deleteRecursively() }
                used = storageUsed(context)
            }
        }
        SectionTitle("الحساب والمساعدة")
        BasirCard {
            SecondaryButton("تغيير مفتاح الوصول") { changeKey = true }
            SecondaryButton("إعادة الإعدادات الموصى بها") { confirmReset = true }
            SecondaryButton("الشروط والأحكام") { openUrl(context, "$LEGAL_BASE/legal/terms") }
            SecondaryButton("سياسة الخصوصية") { openUrl(context, "$LEGAL_BASE/legal/privacy") }
            SecondaryButton("تواصل معنا") { onContact() }
            SecondaryButton("جولة تعريفية بالتطبيق") { onTour() }
            SecondaryButton("الأسئلة الشائعة") { openUrl(context, "$LEGAL_BASE/help/faq") }
            SecondaryButton("سجل العمليات والتكلفة (لمالك الخدمة)") { openUrl(context, "$LEGAL_BASE/operations") }
            BodyText("بصير لأندرويد، الإصدار ${com.basir.android.BuildConfig.VERSION_NAME}", muted = true)
        }
    }
    if (confirmReset) {
        AlertDialog(onDismissRequest = { confirmReset = false }, title = { Text("إعادة الإعدادات الموصى بها؟") },
            confirmButton = { TextButton(onClick = {
                settings.resetToRecommended()
                compact = true; skipBlank = true; announce = true; notify = true; wifi = false
                confirmReset = false
            }) { Text("إعادة الضبط") } },
            dismissButton = { TextButton(onClick = { confirmReset = false }) { Text("رجوع") } })
    }
}

private fun openUrl(context: android.content.Context, url: String) {
    context.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, Uri.parse("$url?lang=ar"))
        .addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
}

private fun storageUsed(context: android.content.Context): String {
    val bytes = listOf(context.filesDir, context.cacheDir).sumOf { dir -> dir.walkTopDown().filter { it.isFile }.sumOf { it.length() } }
    return if (bytes > 1_000_000_000) "%.1f جيجابايت".format(bytes / 1e9) else "%.0f ميجابايت".format(bytes / 1e6)
}

@Composable
fun TranslationSettingsScreen() {
    val context = LocalContext.current
    val settings = remember { Settings(context) }
    var p by remember { mutableStateOf(settings.translation) }
    var glossary by remember { mutableStateOf(p.glossary.joinToString("\n") { "${it.first} = ${it.second}" }) }
    fun save(next: com.basir.android.data.TranslationPrefs) { p = next; settings.translation = next }
    ScreenColumn {
        ScreenTitle("تفضيلات الترجمة")
        BodyText("تُرسل مع كل ترجمة وتغيّر النتيجة نفسها.", muted = true)
        Choice("لغة المستند الأصلية", listOf("" to "اكتشاف تلقائي") + LANGUAGES.toList(), p.sourceLanguage) { save(p.copy(sourceLanguage = it)) }
        Choice("أسلوب الترجمة", listOf("faithful" to "أمينة للأصل", "natural" to "طبيعية سلسة", "plain" to "لغة بسيطة"), p.style) { save(p.copy(style = it)) }
        Choice("الرسمية", listOf("formal" to "رسمية", "neutral" to "محايدة"), p.formality) { save(p.copy(formality = it)) }
        Choice("أسماء الأشخاص والأماكن", listOf("keep" to "كما هي", "target_script" to "بحروف لغة الترجمة"), p.names) { save(p.copy(names = it)) }
        Choice("المصطلحات المتخصصة", listOf("translate" to "تُترجم", "translate_with_original" to "تُترجم مع الأصل بين قوسين", "keep" to "تبقى بلغتها"), p.terms) { save(p.copy(terms = it)) }
        Choice("الاقتباسات والنصوص الدينية", listOf("keep" to "تبقى كما هي", "keep_with_meaning" to "تبقى مع معناها", "translate" to "تُترجم"), p.quotations) { save(p.copy(quotations = it)) }
        Choice("الأرقام", listOf("source" to "كما في الأصل", "western" to "123", "eastern" to "١٢٣"), p.numerals) { save(p.copy(numerals = it)) }
        Choice("النص داخل الصور", listOf("translate" to "يُترجم", "keep" to "يبقى بلغته"), p.imageText) { save(p.copy(imageText = it)) }
        SettingSwitch("ملاحظات المترجم", p.notes, "شرح قصير لما لا يُترجم حرفيًا.") { save(p.copy(notes = it)) }
        SectionTitle("قاموسك")
        BodyText("كل سطر: الكلمة = ترجمتها. مثل: Board = مجلس الإدارة. حتى 60 مصطلحًا.", muted = true)
        OutlinedTextField(value = glossary, onValueChange = { text ->
            glossary = text
            save(p.copy(glossary = text.lines().mapNotNull { line -> line.split("=", limit = 2).takeIf { it.size == 2 }?.let { it[0] to it[1] } }))
        }, minLines = 4, modifier = Modifier.fillMaxWidth())
        SecondaryButton("إعادة التفضيلات الافتراضية") { glossary = ""; save(com.basir.android.data.TranslationPrefs()) }
    }
}
