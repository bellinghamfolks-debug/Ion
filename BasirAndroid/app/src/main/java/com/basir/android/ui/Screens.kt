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
import androidx.compose.material.icons.filled.*
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.height
import androidx.compose.ui.semantics.heading
import androidx.compose.material3.Icon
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
                StepTracker(job)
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

/** The iPhone's My files (ResultLibraryView): tasks in progress, then results grouped by day. */
@Composable
fun FilesScreen(nav: NavHostController) {
    val context = LocalContext.current
    val p = LocalPalette.current
    val jobs by JobStore.jobs.collectAsState()
    var query by remember { mutableStateOf("") }
    var confirmDelete by remember { mutableStateOf<BasirJob?>(null) }
    var renaming by remember { mutableStateOf<BasirJob?>(null) }
    var exporting by remember { mutableStateOf<File?>(null) }
    val export = rememberLauncherForActivityResult(
        ActivityResultContracts.CreateDocument("application/vnd.openxmlformats-officedocument.wordprocessingml.document")
    ) { uri -> val f = exporting; if (uri != null && f != null) Actions.exportTo(context, f, uri) }
    val active = jobs.filter { it.status.isActive }
    val ready = jobs.filter { it.resultPath != null && File(it.resultPath).exists() }
    val filtered = ready.filter { query.isBlank() || it.sourceName.contains(query, true) || File(it.resultPath!!).name.contains(query, true) }
    LazyColumn(Modifier.fillMaxSize().padding(horizontal = Spacing.l), verticalArrangement = Arrangement.spacedBy(Spacing.m)) {
        item { Text("ملفاتي", style = TextStyles.largeTitle, color = p.primaryText, modifier = Modifier.padding(top = Spacing.xs).semantics { heading() }) }
        if (active.isNotEmpty()) {
            item { SectionTitle("قيد العمل: ${active.size}") }
            items(active, key = { "a" + it.id }) { job ->
                BasirCard(Modifier.clickable(onClickLabel = "فتح المهمة") { nav.navigate("job/${job.id}") }.semantics(mergeDescendants = true) {}) {
                    Text(job.sourceName, style = TextStyles.headline, color = p.primaryText)
                    Text(Notifier.statusSentence(job), style = TextStyles.footnote, color = p.secondaryText)
                    LinearProgressIndicator(progress = { job.percent / 100f }, modifier = Modifier.fillMaxWidth(), color = p.cyan, trackColor = p.subtleFill)
                }
            }
        }
        if (ready.isEmpty()) {
            item { InfoCard("لا توجد ملفات محفوظة", "ابدأ بتحويل ملف أو ترجمته من تبويب «جديد». ستجد النتيجة هنا بعد اكتمالها.", Icons.Filled.Inbox) }
        } else {
            item {
                OutlinedTextField(value = query, onValueChange = { query = it }, placeholder = { Text("ابحث في ملفاتك") },
                    leadingIcon = { Icon(Icons.Filled.Search, null) }, singleLine = true, modifier = Modifier.fillMaxWidth())
            }
            if (ready.size > 1) item {
                CardActionButton("تلخيص عدة ملفات", Icons.Filled.Layers, modifier = Modifier.fillMaxWidth()) { nav.navigate("summary/new?path=") }
            }
            if (filtered.isEmpty()) item { InfoCard("لا توجد نتائج مطابقة", "جرّب جزءًا من اسم الملف.", Icons.Filled.Search) }
            filtered.groupBy { dayTitle(it.updatedAt) }.forEach { (day, list) ->
                item { SectionTitle(day) }
                items(list, key = { it.id }) { job -> ResultCard(nav, job, onDelete = { confirmDelete = job }, onRename = { renaming = job },
                    onExport = { exporting = File(job.resultPath!!); export.launch(File(job.resultPath).name) }) }
            }
        }
        item { Spacer(Modifier.height(28.dp)) }
    }
    confirmDelete?.let { job ->
        AlertDialog(onDismissRequest = { confirmDelete = null }, title = { Text("حذف الملف؟") }, text = { Text(job.sourceName) },
            confirmButton = { TextButton(onClick = { Actions.delete(context, job, true); confirmDelete = null }) { Text("حذف", color = p.danger) } },
            dismissButton = { TextButton(onClick = { confirmDelete = null }) { Text("إلغاء") } })
    }
    renaming?.let { job ->
        var name by remember { mutableStateOf(File(job.resultPath!!).nameWithoutExtension) }
        AlertDialog(onDismissRequest = { renaming = null }, title = { Text("إعادة تسمية") },
            text = { OutlinedTextField(name, { name = it }, singleLine = true) },
            confirmButton = { TextButton(onClick = {
                val old = File(job.resultPath!!)
                val clean = name.replace(Regex("[\\\\/:*?\"<>|]"), " ").trim()
                if (clean.isNotEmpty()) {
                    val target = File(old.parentFile, "$clean.${old.extension}")
                    if (!target.exists() && old.renameTo(target)) JobStore.update(job.id) { it.copy(resultPath = target.absolutePath) }
                }
                renaming = null
            }) { Text("حفظ") } },
            dismissButton = { TextButton(onClick = { renaming = null }) { Text("إلغاء") } })
    }
}

private fun dayTitle(millis: Long): String = when {
    android.text.format.DateUtils.isToday(millis) -> "اليوم"
    android.text.format.DateUtils.isToday(millis + 86_400_000) -> "أمس"
    else -> java.text.DateFormat.getDateInstance(java.text.DateFormat.LONG, java.util.Locale("ar")).format(java.util.Date(millis))
}

/** One result, with the iPhone's actions: read, preview, summary, share, and More. */
@Composable
private fun ResultCard(nav: NavHostController, job: BasirJob, onDelete: () -> Unit, onRename: () -> Unit, onExport: () -> Unit) {
    val context = LocalContext.current
    val p = LocalPalette.current
    val path = job.resultPath!!
    val video = job.options.operation == Operation.DESCRIBE_VIDEO
    var menu by remember { mutableStateOf(false) }
    BasirCard(Modifier.semantics {
        customActions = listOf(
            CustomAccessibilityAction("مشاركة") { Actions.shareFile(context, File(path)); true },
            CustomAccessibilityAction("اسأل عن المستند") { nav.navigate("assist?path=${Uri.encode(path)}"); true },
            CustomAccessibilityAction("إعادة تسمية") { onRename(); true },
            CustomAccessibilityAction("حذف") { onDelete(); true },
        )
    }) {
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(if (video) Icons.Filled.Movie else Icons.Filled.Description, null, tint = p.cyan)
            Text(if (video) job.sourceName.substringBeforeLast('.') else File(path).nameWithoutExtension, style = TextStyles.headline, color = p.primaryText)
        }
        Text(listOfNotNull(job.options.operation.arabic, android.text.format.Formatter.formatShortFileSize(context, File(path).length()),
            android.text.format.DateUtils.getRelativeTimeSpanString(job.updatedAt).toString()).joinToString(" · "),
            style = TextStyles.footnote, color = p.secondaryText)
        job.quality?.let { q ->
            Text(q.summarySentence(), style = TextStyles.footnote, color = if (q.reviewPages.isEmpty()) p.success else p.warning,
                modifier = Modifier.clickable(onClickLabel = "تقرير الجودة") { nav.navigate("job/${job.id}") })
        }
        if (video) {
            CardActionButton("افتح وصف الفيديو", Icons.Filled.PlayCircle, prominent = true, modifier = Modifier.fillMaxWidth()) { nav.navigate("video/${job.id}") }
        } else {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                CardActionButton("قراءة في بصير", Icons.Filled.MenuBook, prominent = true, modifier = Modifier.weight(1f)) { nav.openReader(path) }
                CardActionButton("معاينة", Icons.Filled.Visibility, modifier = Modifier.weight(1f)) { Actions.openWith(context, File(path)) }
            }
            CardActionButton(if (job.dataPath != null) "الملخص" else "لخّص", Icons.Filled.Summarize, modifier = Modifier.fillMaxWidth()) {
                if (job.dataPath != null) nav.navigate("summary/view/${job.id}") else nav.navigate("summary/new?path=${Uri.encode(path)}")
            }
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            CardActionButton("مشاركة", Icons.Filled.IosShare, modifier = Modifier.weight(1f)) {
                Actions.shareFile(context, File(path), if (path.endsWith(".json")) "application/json" else "application/vnd.openxmlformats-officedocument.wordprocessingml.document")
            }
            Column(Modifier.weight(1f)) {
                CardActionButton("المزيد", Icons.Filled.MoreHoriz, modifier = Modifier.fillMaxWidth()) { menu = true }
                androidx.compose.material3.DropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                    androidx.compose.material3.DropdownMenuItem(text = { Text("حفظ في الملفات") }, leadingIcon = { Icon(Icons.Filled.CreateNewFolder, null) }, onClick = { menu = false; onExport() })
                    if (!video) androidx.compose.material3.DropdownMenuItem(text = { Text("فتح باستخدام") }, leadingIcon = { Icon(Icons.Filled.OpenInNew, null) }, onClick = { menu = false; Actions.openWith(context, File(path)) })
                    if (!video) androidx.compose.material3.DropdownMenuItem(text = { Text("اسأل عن المستند") }, leadingIcon = { Icon(Icons.Filled.QuestionAnswer, null) }, onClick = { menu = false; nav.navigate("assist?path=${Uri.encode(path)}") })
                    androidx.compose.material3.DropdownMenuItem(text = { Text("إعادة تسمية") }, leadingIcon = { Icon(Icons.Filled.Edit, null) }, onClick = { menu = false; onRename() })
                    androidx.compose.material3.DropdownMenuItem(text = { Text("حذف", color = p.danger) }, leadingIcon = { Icon(Icons.Filled.Delete, null, tint = p.danger) }, onClick = { menu = false; onDelete() })
                }
            }
        }
    }
}

// ---------------------------------------------------------------- Tasks

/** The iPhone's Tasks: tasks in progress and those that need you; finished ones leave by themselves. */
@Composable
fun TasksScreen(nav: NavHostController) {
    val p = LocalPalette.current
    val jobs by JobStore.jobs.collectAsState()
    val listed = jobs.filter { it.status.isActive || it.status == JobStatus.FAILED }
    LazyColumn(Modifier.fillMaxSize().padding(horizontal = Spacing.l), verticalArrangement = Arrangement.spacedBy(Spacing.s)) {
        item { Text("المهام", style = TextStyles.largeTitle, color = p.primaryText, modifier = Modifier.padding(top = Spacing.xs).semantics { heading() }) }
        if (listed.isEmpty()) item {
            InfoCard("لا توجد مهام جارية", "أضف ملفًا من تبويب «جديد» لتحويله أو ترجمته. تظهر هنا المهام الجارية. المهمة المكتملة أو الملغاة تختفي من هنا تلقائيًا، وتجد ملف المكتملة في «ملفاتي».", Icons.Filled.Checklist)
        }
        items(listed, key = { it.id }) { job ->
            val color = when (job.status) { JobStatus.FAILED -> p.danger; JobStatus.WAITING_NETWORK -> p.warning; else -> p.cyan }
            BasirCard(Modifier.clickable(onClickLabel = "فتح المهمة") { nav.navigate("job/${job.id}") }.semantics(mergeDescendants = true) {}) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Icon(when (job.status) { JobStatus.FAILED -> Icons.Filled.Error; JobStatus.WAITING_NETWORK -> Icons.Filled.WifiOff
                        JobStatus.QUEUED -> Icons.Filled.Schedule; else -> Icons.Filled.Autorenew }, null, tint = color)
                    Text(job.sourceName, style = TextStyles.headline, color = p.primaryText)
                }
                Text(if (job.status.isActive) Notifier.statusSentence(job) else (job.error ?: job.status.arabic), style = TextStyles.subheadline, color = p.secondaryText)
                if (job.status.isActive) LinearProgressIndicator(progress = { job.percent / 100f }, modifier = Modifier.fillMaxWidth(), color = p.cyan, trackColor = p.subtleFill)
            }
        }
        item { Spacer(Modifier.height(28.dp)) }
    }
}

internal fun openUrl(context: android.content.Context, url: String) {
    context.startActivity(android.content.Intent(android.content.Intent.ACTION_VIEW, Uri.parse("$url?lang=ar"))
        .addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
}

internal fun storageUsed(context: android.content.Context): String {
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

/** The iPhone's five steps: upload, read, verify, create Word, download. */
@Composable
private fun StepTracker(job: BasirJob) {
    val p = LocalPalette.current
    val steps = listOf("رفع" to Icons.Filled.Upload, "قراءة" to Icons.Filled.DocumentScanner, "تحقق" to Icons.Filled.VerifiedUser,
        "إنشاء Word" to Icons.Filled.Description, "تنزيل" to Icons.Filled.Download)
    val current = when (job.status) {
        JobStatus.QUEUED, JobStatus.UPLOADING, JobStatus.WAITING_NETWORK -> if (job.serverJobId == null) 0 else 1
        JobStatus.PROCESSING -> if (job.percent >= 97) 3 else if (job.percent >= 88) 2 else 1
        JobStatus.DOWNLOADING -> 4
        else -> 5
    }
    val titles = listOf("جارٍ رفع الملف", "جارٍ قراءة المحتوى", "جارٍ فحص الجودة", "جارٍ إنشاء ملف Word", "جارٍ تنزيل النتيجة")
    Text(titles.getOrElse(current) { "اكتملت" }, style = TextStyles.title3, color = p.primaryText, modifier = Modifier.semantics { heading() })
    Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) {
        contentDescription = "الخطوة ${minOf(current + 1, 5)} من 5: ${steps.getOrNull(current)?.first ?: "اكتملت"}"
    }, horizontalArrangement = Arrangement.SpaceBetween) {
        steps.forEachIndexed { i, (label, icon) ->
            val color = when { i < current -> p.success; i == current -> p.cyan; else -> p.tertiaryText }
            Column(horizontalAlignment = androidx.compose.ui.Alignment.CenterHorizontally, modifier = Modifier.weight(1f)) {
                Icon(if (i < current) Icons.Filled.CheckCircle else icon, null, tint = color)
                Text(label, style = TextStyles.caption, color = color)
            }
        }
    }
}
