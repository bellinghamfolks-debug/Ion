package com.basir.android.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.*
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.navigation.NavHostController
import com.basir.android.data.ModelChoice
import com.basir.android.data.OutputMode
import com.basir.android.data.Settings
import com.basir.android.media.Speech

private const val SITE = "https://basir-convert-api-1045442243599.europe-west4.run.app"

/** The iPhone's Settings, card for card. */
@Composable
fun SettingsScreen(nav: NavHostController, onTour: () -> Unit) {
    val context = LocalContext.current
    val s = remember { Settings(context) }
    val p = LocalPalette.current
    var refresh by remember { mutableStateOf(0) }
    var confirmReset by remember { mutableStateOf(false) }
    var more by remember { mutableStateOf(false) }
    var changeKey by remember { mutableStateOf(false) }
    if (changeKey) { KeySetupScreen { changeKey = false }; return }
    fun <T> bind(get: () -> T, set: (T) -> Unit): Pair<T, (T) -> Unit> = get() to { v: T -> set(v); refresh++ }
    refresh.let { }
    Page {
        BasirCard {
            CardTitle("الأساسيات", Icons.Filled.StarOutline)
            SettingSwitch("تنزيل نسخة أصغر من ملف Word (النص كما هو)", s.preferCompactResult,
                "النص والعناوين والجداول والأوصاف كما هي تمامًا؛ تُحفظ صور الصفحات بحجم أصغر فيصبح التنزيل أسرع. قد ينتظر بصير بضع دقائق حتى تجهز النسخة الأصغر.") { s.preferCompactResult = it; refresh++ }
            SettingSwitch("تخطي الصفحات الفارغة", s.skipBlankPages) { s.skipBlankPages = it; refresh++ }
            SettingSwitch("إعلانات التقدم بصوت TalkBack", s.progressAnnouncements) { s.progressAnnouncements = it; refresh++ }
            SettingSwitch("بدء التحويل مباشرة للملفات المرسلة إلى بصير من «مشاركة»", s.autoStartShared) { s.autoStartShared = it; refresh++ }
            Choice("حذف سجل المهام المنتهية", listOf(0 to "أبدًا", 7 to "بعد 7 أيام", 30 to "بعد 30 يومًا", 90 to "بعد 90 يومًا"), s.keepDays) { s.keepDays = it; refresh++ }
            Text("يُحذف سجل المهمة ونتيجتها من الهاتف.", style = TextStyles.footnote, color = p.secondaryText)
            CardActionButton("خيارات متقدمة", Icons.Filled.Tune, modifier = Modifier.fillMaxWidth()) { nav.navigate("settings/advanced") }
            CardActionButton("خيارات الترجمة", Icons.Filled.Translate, modifier = Modifier.fillMaxWidth()) { nav.navigate("translation-settings") }
        }
        BasirCard {
            CardTitle("المساعدة والتشخيص", Icons.Filled.HelpOutline)
            SecondaryButton("جولة صوتية سريعة في بصير", Icons.Filled.RecordVoiceOver) { onTour() }
            SecondaryButton("تواصل معنا", Icons.Filled.Mail) { nav.navigate("contact") }
            SecondaryButton("الأسئلة الشائعة", Icons.Filled.QuestionAnswer) { openUrl(context, "$SITE/help/faq") }
            TextButton(onClick = { confirmReset = true }) {
                Icon(Icons.Filled.Restore, null, tint = p.cyan); Text(" إعادة الإعدادات الموصى بها", color = p.cyan)
            }
            Text("تعود خيارات التحويل والشبكة والأصوات والإشعارات إلى قيمها الموصى بها. تبقى المظهر وقفل التطبيق والخصوصية والترجمة كما هي.",
                style = TextStyles.footnote, color = p.secondaryText)
        }
        Row(Modifier.fillMaxWidth().clickable { more = !more }.semantics(mergeDescendants = true) { heading() }.padding(vertical = 12.dp),
            verticalAlignment = Alignment.CenterVertically) {
            Text("إعدادات إضافية: المظهر والنطق والشبكة والخصوصية", style = TextStyles.headline, color = p.primaryText, modifier = Modifier.weight(1f))
            Icon(if (more) Icons.Filled.ExpandLess else Icons.Filled.ExpandMore, if (more) "موسّعة" else "مطويّة", tint = p.cyan)
        }
        if (more) {
            BasirCard {
                CardTitle("المظهر", Icons.Filled.Contrast)
                listOf("system" to "حسب النظام", "light" to "فاتح", "dark" to "داكن").forEach { (k, v) ->
                    SelectionRow(v, s.appearance == k) { s.appearance = k; Appearance.mode.value = k; refresh++ }
                }
                SettingSwitch("تباين عالٍ", s.highContrast, "يزيد وضوح النص وحدود العناصر على الخلفية.") {
                    s.highContrast = it; Appearance.highContrast.value = it; refresh++
                }
            }
            BasirCard {
                CardTitle("القراءة بصوت", Icons.Filled.RecordVoiceOver)
                var rate by remember { mutableStateOf(s.readerSpeechRate) }
                Text("سرعة الصوت: ${"%.1f".format(rate)}", style = TextStyles.body, color = p.primaryText)
                Slider(value = rate, onValueChange = { rate = (it * 10).toInt() / 10f },
                    onValueChangeFinished = { s.readerSpeechRate = rate; Speech.setRate(rate); Speech.say(context, "هذه هي السرعة الجديدة") },
                    valueRange = 0.5f..2.5f, steps = 19, modifier = Modifier.semantics { contentDescription = "سرعة الصوت" })
                SectionTitle("قاموس النطق")
                Text("اكتب الاسم أو الاختصار ثم = ثم طريقة نطقه، كل قاعدة في سطر. يتغير الصوت فقط، ويبقى نص المستند كما هو.",
                    style = TextStyles.footnote, color = p.secondaryText)
                var rules by remember { mutableStateOf(s.pronunciation) }
                OutlinedTextField(rules, { rules = it; s.pronunciation = it; Speech.loadRules(it) }, minLines = 3, modifier = Modifier.fillMaxWidth())
            }
            BasirCard {
                CardTitle("الإنترنت واستئناف المهام", Icons.Filled.Wifi)
                SettingSwitch("رفع الملفات عبر Wi‑Fi فقط", s.wifiOnly) { s.wifiOnly = it; refresh++ }
                SettingSwitch("استئناف المهام تلقائيًا", s.automaticResume) { s.automaticResume = it; refresh++ }
            }
            BasirCard {
                CardTitle("الخصوصية", Icons.Filled.Shield)
                SettingSwitch("قفل بصير ببصمة الإصبع أو الوجه أو رمز الدخول", s.appLock) { s.appLock = it; refresh++ }
                SettingSwitch("حذف الملفات من الخادم بعد التنزيل", s.deleteServerCopy) { s.deleteServerCopy = it; refresh++ }
                Text("عند تفعيل القفل، يلزم التحقق من هويتك كلما عدت إلى بصير. الحذف بعد التنزيل يزيل النسخة النشطة من المهمة على الخادم.",
                    style = TextStyles.footnote, color = p.secondaryText)
                var used by remember { mutableStateOf(storageUsed(context)) }
                Text("يستخدم بصير $used على هاتفك.", style = TextStyles.footnote, color = p.secondaryText)
                CardActionButton("تنظيف الملفات المؤقتة", Icons.Filled.CleaningServices, modifier = Modifier.fillMaxWidth()) {
                    context.cacheDir.listFiles()?.forEach { it.deleteRecursively() }; used = storageUsed(context)
                }
            }
            BasirCard {
                CardTitle("الأصوات والإشعارات", Icons.Filled.VolumeUp)
                Choice("الصوت والاهتزاز أثناء المهام", listOf("off" to "بلا صوت أو اهتزاز", "gentle" to "هادئ", "clear" to "واضح", "tactile" to "اهتزاز فقط"),
                    s.soundTheme) { s.soundTheme = it; refresh++ }
                SettingSwitch("إشعار عند اكتمال المهمة", s.notificationsEnabled) { s.notificationsEnabled = it; refresh++ }
                val enabled = androidx.core.app.NotificationManagerCompat.from(context).areNotificationsEnabled()
                Text(if (enabled) "إشعارات بصير مسموحة على هذا الهاتف. بعد رفع الملف تستمر المعالجة حتى لو انتقلت إلى تطبيق آخر، ويصلك إشعار عند الاكتمال."
                    else "إشعارات بصير متوقفة، فلن تعرف بانتهاء المهام. فعّلها من إعدادات الهاتف.", style = TextStyles.footnote, color = p.secondaryText)
                CardActionButton("إعدادات إشعارات بصير", Icons.Filled.NotificationsActive, modifier = Modifier.fillMaxWidth()) {
                    context.startActivity(android.content.Intent(android.provider.Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(android.provider.Settings.EXTRA_APP_PACKAGE, context.packageName).addFlags(android.content.Intent.FLAG_ACTIVITY_NEW_TASK))
                }
                CardActionButton("إرسال إشعار تجريبي", Icons.Filled.Notifications, modifier = Modifier.fillMaxWidth()) { com.basir.android.work.Notifier.test(context) }
            }
        }
        SectionTitle("المزيد")
        BasirCard {
            SecondaryButton("عن بصير", Icons.Filled.Info) { nav.navigate("about") }
            SecondaryButton("الشروط والأحكام", Icons.Filled.Description) { openUrl(context, "$SITE/legal/terms") }
            SecondaryButton("سياسة الخصوصية", Icons.Filled.PrivacyTip) { openUrl(context, "$SITE/legal/privacy") }
            SecondaryButton("العمليات والتكلفة", Icons.Filled.BarChart) { openUrl(context, "$SITE/operations") }
            SecondaryButton("إدخال مفتاح وصول يدويًا", Icons.Filled.Key) { changeKey = true }
            Text("بصير لأندرويد، الإصدار ${com.basir.android.BuildConfig.VERSION_NAME}", style = TextStyles.footnote, color = p.secondaryText)
        }
    }
    if (confirmReset) {
        AlertDialog(onDismissRequest = { confirmReset = false }, title = { Text("إعادة الإعدادات الموصى بها؟") },
            confirmButton = { TextButton(onClick = { s.resetToRecommended(); confirmReset = false; refresh++ }) { Text("إعادة الضبط") } },
            dismissButton = { TextButton(onClick = { confirmReset = false }) { Text("إلغاء") } })
    }
}

/** Settings › Advanced options (the iPhone's: Processing, Word file content, PDF and presentation options). */
@Composable
fun AdvancedSettingsScreen() {
    val context = LocalContext.current
    val s = remember { Settings(context) }
    var refresh by remember { mutableStateOf(0) }
    refresh.let { }
    Page {
        BasirCard {
            CardTitle("طريقة المعالجة", Icons.Filled.Psychology)
            ModelChoice.entries.forEach { m -> SelectionRow(m.arabic, s.model == m) { s.model = m; refresh++ } }
        }
        BasirCard {
            CardTitle("محتوى ملف Word", Icons.Filled.Description)
            OutputMode.entries.forEach { m -> SelectionRow(m.arabic, s.outputMode == m) { s.outputMode = m; refresh++ } }
            SettingSwitch("إدراج الصور ووصفها", s.embedVisuals) { s.embedVisuals = it; refresh++ }
            SettingSwitch("شرح المعادلات", s.includeMath, "تُكتب المعادلات بصيغة يقرؤها قارئ الشاشة.") { s.includeMath = it; refresh++ }
            SettingSwitch("الإبقاء على الروابط", s.preserveLinks) { s.preserveLinks = it; refresh++ }
        }
        BasirCard {
            CardTitle("خيارات PDF والعروض", Icons.Filled.FileCopy)
            listOf("fast" to "سريعة", "balanced" to "متوازنة (موصى بها)", "accurate" to "أعلى دقة").forEach { (k, v) ->
                SelectionRow("جودة قراءة الصفحات المصوّرة: $v", s.pdfQuality == k) { s.pdfQuality = k; refresh++ }
            }
            SettingSwitch("استخدام نص PDF الأصلي حين يكون سليمًا", s.preferPdfText) { s.preferPdfText = it; refresh++ }
            SettingSwitch("ملاحظات المتحدث في العروض", s.speakerNotes) { s.speakerNotes = it; refresh++ }
            SettingSwitch("الشرائح المخفية", s.hiddenSlides) { s.hiddenSlides = it; refresh++ }
        }
    }
}

/** About Basir (the iPhone's: What is Basir, what you can do, terms, help). */
@Composable
fun AboutScreen() {
    val context = LocalContext.current
    Page {
        ScreenTitle("عن بصير", "بصير يجعل المستندات والصور والفيديو مقروءة لمن لا يرى أو يرى قليلًا.", Icons.Filled.RemoveRedEye)
        BasirCard {
            CardTitle("ما هو بصير؟", Icons.Filled.RemoveRedEye)
            BodyText("يحوّل بصير ملفات PDF والصور والعروض والتسجيلات إلى ملفات Word منظمة بعناوين وجداول ووصف للصور، يقرؤها قارئ الشاشة بسهولة.", muted = true)
        }
        BasirCard {
            CardTitle("مزايا بصير", Icons.Filled.Checklist)
            listOf("تحويل وترجمة المستندات", "تلخيص موثّق بالصفحات", "وصف الفيديو وترجمة الحوار", "قارئ العملات دون إنترنت",
                "وصف الصور والعثور على الأغراض", "حجب المعلومات الخاصة على الهاتف").forEach { BodyText("• $it") }
        }
        BasirCard {
            CardTitle("الشروط والخصوصية", Icons.Filled.Description)
            SecondaryButton("الشروط والأحكام") { openUrl(context, "$SITE/legal/terms") }
            SecondaryButton("سياسة الخصوصية") { openUrl(context, "$SITE/legal/privacy") }
        }
        BasirCard {
            CardTitle("شكر وإسناد", Icons.Filled.Favorite)
            BodyText("قارئ العملات مدرَّب على «مجموعة بيانات العملة السعودية» (معروف، باصهيل، عادل؛ جامعة الملك عبدالعزيز؛ رخصة CC BY 4.0)، وعلى صور أوراق نقدية من Numista.", muted = true)
        }
    }
}
