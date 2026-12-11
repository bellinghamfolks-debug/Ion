package com.basir.android.ui

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.fragment.app.FragmentActivity
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricPrompt
import androidx.core.content.ContextCompat
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AddCircle
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Apps
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material.icons.automirrored.filled.ListAlt
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Autorenew
import androidx.compose.foundation.layout.asPaddingValues
import androidx.compose.foundation.layout.systemBars
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.filled.*
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.dp
import androidx.compose.runtime.collectAsState
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import androidx.navigation.compose.currentBackStackEntryAsState
import androidx.navigation.compose.rememberNavController
import com.basir.android.data.Settings

class MainActivity : FragmentActivity() {
    private val incoming = mutableStateOf<List<Uri>>(emptyList())
    private val openJob = mutableStateOf<String?>(null)
    private val openRoute = mutableStateOf<String?>(null)
    private val locked = mutableStateOf(false)
    private var lastUnlock = 0L

    private val notificationPermission =
        registerForActivityResult(ActivityResultContracts.RequestPermission()) { }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 33) notificationPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
        handle(intent)
        Actions.resumeQueued(this)
        Actions.purgeOld(this)
        com.basir.android.media.Speech.init(this)
        Appearance.mode.value = Settings(this).appearance
        Appearance.highContrast.value = Settings(this).highContrast
        setContent {
            BasirTheme {
                if (locked.value) LockScreen { unlock() } else BasirRoot(incoming, openJob, openRoute)
            }
        }
    }

    override fun onStart() {
        super.onStart()
        // Locks again after a minute away.
        if (Settings(this).appLock && System.currentTimeMillis() - lastUnlock > 60_000) {
            locked.value = true
            unlock()
        }
    }

    private fun unlock() {
        val authenticators = BiometricManager.Authenticators.BIOMETRIC_WEAK or BiometricManager.Authenticators.DEVICE_CREDENTIAL
        if (BiometricManager.from(this).canAuthenticate(authenticators) != BiometricManager.BIOMETRIC_SUCCESS) {
            locked.value = false; return
        }
        val prompt = BiometricPrompt(this, ContextCompat.getMainExecutor(this), object : BiometricPrompt.AuthenticationCallback() {
            override fun onAuthenticationSucceeded(result: BiometricPrompt.AuthenticationResult) {
                lastUnlock = System.currentTimeMillis(); locked.value = false
            }
        })
        prompt.authenticate(BiometricPrompt.PromptInfo.Builder().setTitle("افتح بصير")
            .setAllowedAuthenticators(authenticators).build())
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handle(intent)
    }

    private fun handle(intent: Intent?) {
        intent ?: return
        intent.getStringExtra(EXTRA_JOB)?.let { openJob.value = it }
        intent.getStringExtra(EXTRA_ROUTE)?.let { openRoute.value = it }
        val uris = when (intent.action) {
            Intent.ACTION_SEND -> listOfNotNull(intent.parcelableUri(Intent.EXTRA_STREAM))
            Intent.ACTION_SEND_MULTIPLE -> intent.parcelableUris(Intent.EXTRA_STREAM)
            Intent.ACTION_VIEW -> listOfNotNull(intent.data)
            else -> emptyList()
        }
        if (uris.isNotEmpty()) incoming.value = uris
    }

    @Suppress("DEPRECATION")
    private fun Intent.parcelableUri(key: String): Uri? =
        if (Build.VERSION.SDK_INT >= 33) getParcelableExtra(key, Uri::class.java) else getParcelableExtra(key)

    @Suppress("DEPRECATION")
    private fun Intent.parcelableUris(key: String): List<Uri> =
        (if (Build.VERSION.SDK_INT >= 33) getParcelableArrayListExtra(key, Uri::class.java)
        else getParcelableArrayListExtra(key)) ?: emptyList()

    companion object {
        const val EXTRA_JOB = "basir_job"
        const val EXTRA_ROUTE = "basir_route"
    }
}

private data class Tab(val route: String, val label: String, val icon: androidx.compose.ui.graphics.vector.ImageVector)

// The iPhone's three tabs; Settings opens from the gear at the top.
private val tabs = listOf(
    Tab("new", "جديد", Icons.Filled.AddCircle),
    Tab("files", "ملفاتي", Icons.Filled.Folder),
    Tab("tasks", "المهام", Icons.AutoMirrored.Filled.ListAlt),
)

private fun titleFor(route: String?): String = when {
    route == null -> "بصير"
    route == "new" -> "جديد"
    route == "files" -> "ملفاتي"
    route == "tasks" -> "المهام"
    route == "settings" -> "الإعدادات"
    route == "settings/advanced" -> "خيارات متقدمة"
    route == "about" -> "عن بصير"
    route.startsWith("job/") -> "المهمة"
    route.startsWith("reader") -> "القارئ"
    route.startsWith("assist") -> "اسأل عن المستند"
    route.startsWith("summary/view") -> "الملخص"
    route.startsWith("summary/new") -> "التلخيص"
    route.startsWith("video/watch") -> "المشاهدة مع الوصف"
    route.startsWith("video") -> "وصف الفيديو وترجمة الحوار"
    route == "tool/image" -> "الاستفسار عن صورة"
    route == "tool/scene" -> "مساعد الكاميرا"
    route == "tool/find" -> "العثور على غرض"
    route == "tool/currency-other" -> "عملات أخرى"
    route == "tool/capture" -> "تصوير موجَّه"
    route == "tool/images-pdf" -> "إنشاء PDF من الصور"
    route == "tool/instant" -> "القراءة السريعة"
    route == "tool/compare" -> "مقارنة المستندات"
    route == "tool/redact" -> "حماية بيانات المستند"
    route == "contact" -> "تواصل معنا"
    route == "translation-settings" -> "خيارات الترجمة"
    else -> "بصير"
}

@OptIn(androidx.compose.material3.ExperimentalMaterial3Api::class)
@Composable
fun BasirRoot(incoming: androidx.compose.runtime.MutableState<List<Uri>>, openJob: androidx.compose.runtime.MutableState<String?>,
              openRoute: androidx.compose.runtime.MutableState<String?>) {
    val context = androidx.compose.ui.platform.LocalContext.current
    var configured by remember { mutableStateOf(Settings(context).isConfigured) }
    var manualKey by remember { mutableStateOf(false) }
    if (!configured) {
        if (manualKey) KeySetupScreen { configured = true }
        else DeviceSetupScreen(onDone = { configured = true }, onManual = { manualKey = true })
        return
    }
    var tour by remember { mutableStateOf(!Settings(context).tourSeen) }
    if (tour) { TourScreen { Settings(context).tourSeen = true; tour = false }; return }
    val nav = rememberNavController()
    val current by nav.currentBackStackEntryAsState()
    val route = current?.destination?.route
    val onTab = route in tabs.map { it.route }
    val p = LocalPalette.current
    LaunchedEffect(openJob.value) { openJob.value?.let { nav.navigate("job/$it"); openJob.value = null } }
    LaunchedEffect(openRoute.value) { openRoute.value?.let { nav.navigate(it); openRoute.value = null } }
    if (route == "tool/currency") {
        // Full screen, like the iPhone's camera covers.
        androidx.compose.foundation.layout.Box(Modifier.padding(androidx.compose.foundation.layout.WindowInsets.systemBars.asPaddingValues())) {
            NavHost(nav, startDestination = "new") { routes(nav, incoming) { tour = true } }
        }
        return
    }
    Scaffold(
        containerColor = p.background,
        topBar = {
            androidx.compose.material3.CenterAlignedTopAppBar(
                title = { Text(titleFor(route), style = TextStyles.headline, color = p.primaryText) },
                navigationIcon = {
                    if (onTab) {
                        androidx.compose.foundation.layout.Box(Modifier.padding(horizontal = 12.dp)) { NetworkStatus() }
                    } else {
                        androidx.compose.material3.IconButton(onClick = { nav.popBackStack() }) {
                            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "رجوع", tint = p.cyan)
                        }
                    }
                },
                actions = {
                    if (onTab) androidx.compose.material3.IconButton(onClick = { nav.navigate("settings") }) {
                        Icon(Icons.Filled.Settings, contentDescription = "الإعدادات", tint = p.cyan)
                    }
                },
                colors = androidx.compose.material3.TopAppBarDefaults.centerAlignedTopAppBarColors(containerColor = p.background),
            )
        },
        bottomBar = {
            androidx.compose.foundation.layout.Column {
                if (route?.startsWith("job/") != true) MiniJobBar(nav)
                if (onTab) BottomBar(nav, route)
            }
        },
    ) { padding ->
        NavHost(nav, startDestination = "new", modifier = Modifier.padding(padding)) { routes(nav, incoming) { tour = true } }
    }
}

private fun androidx.navigation.NavGraphBuilder.routes(nav: NavHostController, incoming: androidx.compose.runtime.MutableState<List<Uri>>,
                                                      showTour: () -> Unit) {
            composable("new") { NewTaskScreen(nav, incoming) }
            composable("files") { FilesScreen(nav) }
            composable("tasks") { TasksScreen(nav) }
            composable("settings") { SettingsScreen(nav, onTour = showTour) }
            composable("settings/advanced") { AdvancedSettingsScreen() }
            composable("about") { AboutScreen() }
            composable("tool/image") { ImageQuestionScreen() }
            composable("tool/find") { FindObjectScreen() }
            composable("tool/currency") { CurrencyScreen { nav.popBackStack() } }
            composable("tool/currency-other") { ForeignCurrencyScreen() }
            composable("tool/capture") { CaptureScreen(nav, guided = true) }
            composable("tool/images-pdf") { CaptureScreen(nav, guided = false) }
            composable("tool/instant") { InstantReadScreen(nav) }
            composable("tool/compare") { CompareScreen() }
            composable("tool/redact") { RedactScreen() }
            composable("contact") { ContactScreen() }
            composable("translation-settings") { TranslationSettingsScreen() }
            composable("summary/new?path={path}") { entry ->
                SummaryNewScreen(nav, entry.arguments?.getString("path")?.takeIf { it.isNotEmpty() }?.let(Uri::decode))
            }
            composable("summary/view/{id}") { entry -> SummaryViewScreen(nav, entry.arguments?.getString("id").orEmpty()) }
            composable("assist?path={path}") { entry -> DocumentAssistScreen(nav, Uri.decode(entry.arguments?.getString("path").orEmpty())) }
            composable("video/new") { VideoNewScreen(nav) }
            composable("video/watch/{id}") { entry -> WatchScreen(entry.arguments?.getString("id").orEmpty()) }
            composable("video/{id}") { entry -> VideoScreen(nav, entry.arguments?.getString("id").orEmpty()) }
            composable("job/{id}") { entry -> JobScreen(nav, entry.arguments?.getString("id").orEmpty()) }
            composable("reader?path={path}&page={page}") { entry ->
                ReaderScreen(nav, Uri.decode(entry.arguments?.getString("path").orEmpty()),
                    entry.arguments?.getString("page")?.toIntOrNull())
            }
            composable("tool/scene") { ImageQuestionScreen(conversation = true) }
}

/** The network as the iPhone's top bar shows it. */
@Composable
private fun NetworkStatus() {
    val context = androidx.compose.ui.platform.LocalContext.current
    var state by remember { mutableStateOf(networkNow(context)) }
    androidx.compose.runtime.DisposableEffect(Unit) {
        val manager = context.getSystemService(android.net.ConnectivityManager::class.java)
        val callback = object : android.net.ConnectivityManager.NetworkCallback() {
            override fun onCapabilitiesChanged(n: android.net.Network, c: android.net.NetworkCapabilities) { state = networkNow(context) }
            override fun onLost(n: android.net.Network) { state = networkNow(context) }
            override fun onAvailable(n: android.net.Network) { state = networkNow(context) }
        }
        runCatching { manager.registerDefaultNetworkCallback(callback) }
        onDispose { runCatching { manager.unregisterNetworkCallback(callback) } }
    }
    val wifiOnly = Settings(context).wifiOnly
    NetworkPill(connected = state.first, wifi = state.second, waitingForWifi = wifiOnly && state.first && !state.second)
}

private fun networkNow(context: android.content.Context): Pair<Boolean, Boolean> {
    val manager = context.getSystemService(android.net.ConnectivityManager::class.java)
    val caps = manager.getNetworkCapabilities(manager.activeNetwork) ?: return false to false
    return caps.hasCapability(android.net.NetworkCapabilities.NET_CAPABILITY_INTERNET) to
        caps.hasTransport(android.net.NetworkCapabilities.TRANSPORT_WIFI)
}

/** The task in progress, above the tabs, on every screen (the iPhone's MiniJobBar). */
@Composable
private fun MiniJobBar(nav: NavHostController) {
    val jobs by com.basir.android.data.JobStore.jobs.collectAsState()
    val job = jobs.firstOrNull { it.status.isActive } ?: return
    val p = LocalPalette.current
    val shape = androidx.compose.foundation.shape.RoundedCornerShape(18.dp)
    androidx.compose.foundation.layout.Column(
        Modifier.padding(horizontal = 12.dp, vertical = 8.dp).fillMaxWidth()
            .androidx_shadow(shape)
            .clip(shape).background(p.surface).border(1.dp, p.stroke, shape)
            .clickable(onClickLabel = "فتح تفاصيل المهمة") { nav.navigate("job/${job.id}") }
            .semantics(mergeDescendants = true) { contentDescription = "المهمة الحالية: ${job.sourceName}. ${com.basir.android.work.Notifier.statusSentence(job)}" }
            .padding(12.dp),
        verticalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(6.dp),
    ) {
        androidx.compose.foundation.layout.Row(verticalAlignment = androidx.compose.ui.Alignment.CenterVertically,
            horizontalArrangement = androidx.compose.foundation.layout.Arrangement.spacedBy(8.dp)) {
            Icon(Icons.Filled.Autorenew, contentDescription = null, tint = p.cyan)
            Text(job.sourceName, style = TextStyles.subheadline.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold),
                color = p.primaryText, maxLines = 1, modifier = Modifier.weight(1f))
            Text("${job.percent}%", style = TextStyles.subheadline.copy(fontWeight = androidx.compose.ui.text.font.FontWeight.SemiBold), color = p.primaryText)
        }
        Text(com.basir.android.work.Notifier.statusSentence(job), style = TextStyles.caption, color = p.secondaryText, maxLines = 2)
        androidx.compose.material3.LinearProgressIndicator(progress = { job.percent / 100f }, modifier = Modifier.fillMaxWidth(),
            color = p.cyan, trackColor = p.subtleFill)
    }
}

private fun Modifier.androidx_shadow(shape: androidx.compose.ui.graphics.Shape) =
    this.shadow(10.dp, shape, ambientColor = androidx.compose.ui.graphics.Color.Black.copy(0.12f), spotColor = androidx.compose.ui.graphics.Color.Black.copy(0.12f))

fun NavHostController.openReader(path: String, page: Int? = null) =
    navigate("reader?path=${Uri.encode(path)}&page=${page ?: ""}")

@Composable
private fun BottomBar(nav: NavHostController, route: String?) {
    val p = LocalPalette.current
    val jobs by com.basir.android.data.JobStore.jobs.collectAsState()
    val pending = jobs.count { it.status.isActive }
    NavigationBar(containerColor = p.surface) {
        tabs.forEach { tab ->
            NavigationBarItem(
                selected = route == tab.route,
                onClick = {
                    nav.navigate(tab.route) {
                        popUpTo("new") { saveState = true }
                        launchSingleTop = true
                        restoreState = true
                    }
                },
                icon = {
                    if (tab.route == "tasks" && pending > 0) {
                        androidx.compose.material3.BadgedBox(badge = { androidx.compose.material3.Badge { Text("$pending") } }) {
                            Icon(tab.icon, contentDescription = null)
                        }
                    } else Icon(tab.icon, contentDescription = null)
                },
                label = { Text(tab.label, style = TextStyles.caption) },
                colors = androidx.compose.material3.NavigationBarItemDefaults.colors(
                    selectedIconColor = p.cyan, selectedTextColor = p.cyan, indicatorColor = androidx.compose.ui.graphics.Color.Transparent,
                    unselectedIconColor = p.tertiaryText, unselectedTextColor = p.tertiaryText),
            )
        }
    }
}

@Composable
private fun LockScreen(onUnlock: () -> Unit) {
    androidx.compose.foundation.layout.Box(Modifier.fillMaxSize().background(LocalPalette.current.background)) {
        Page {
            ScreenTitle("بصير مقفل", "افتحه ببصمة الإصبع أو الوجه أو رمز الهاتف.", Icons.Filled.Lock)
            PrimaryButton("فتح بصير", Icons.Filled.Fingerprint) { onUnlock() }
        }
    }
}

/** The iPhone's welcome: what Basir does, page by page, then "ابدأ". */
@Composable
fun TourScreen(onDone: () -> Unit) {
    val p = LocalPalette.current
    val pages = listOf(
        Triple("أهلًا بك في بصير", "حوّل ملفات PDF والصور والعروض والتسجيلات إلى ملفات Word منظمة بعناوين وجداول ووصف للصور، أو ترجمها.", Icons.Filled.RemoveRedEye),
        Triple("يعمل في الخلفية", "يمكنك إغلاق التطبيق. يظهر إشعار بالتقدم والوقت المتوقع، ويكمل بصير من حيث توقف إذا انقطع الاتصال.", Icons.Filled.CloudSync),
        Triple("اقرأ واسأل", "اقرأ النتيجة داخل بصير، وتنقّل بين العناوين والصفحات، واستمع بصوت، واسأل عن المستند فيجيبك من نصه مع الاقتباس.", Icons.Filled.MenuBook),
        Triple("أدوات للحياة اليومية", "صِف ما أمامك بالكاميرا، واعثر على غرض، واقرأ العملة دون إنترنت، وصِف الفيديو، واحجب معلوماتك الخاصة.", Icons.Filled.CameraAlt),
    )
    var index by remember { mutableStateOf(0) }
    val (title, text, icon) = pages[index]
    androidx.compose.foundation.layout.Box(Modifier.fillMaxSize().background(p.background).padding(androidx.compose.foundation.layout.WindowInsets.systemBars.asPaddingValues())) {
        Page {
            androidx.compose.foundation.layout.Spacer(Modifier.padding(top = 40.dp))
            ScreenTitle(title, null, icon)
            BodyText(text)
            Text("${index + 1} من ${pages.size}", style = TextStyles.footnote, color = p.secondaryText)
            if (index < pages.lastIndex) {
                PrimaryButton("التالي", Icons.Filled.ChevronLeft) { index++ }
                SecondaryButton("تخطّي") { onDone() }
            } else PrimaryButton("ابدأ", Icons.Filled.Check) { onDone() }
        }
    }
}

/** First launch: Basir gets this phone's own key from the server, with nothing to type. */
@Composable
private fun DeviceSetupScreen(onDone: () -> Unit, onManual: () -> Unit) {
    val context = androidx.compose.ui.platform.LocalContext.current
    val p = LocalPalette.current
    var status by remember { mutableStateOf("جارٍ تجهيز بصير على هذا الهاتف…") }
    var failed by remember { mutableStateOf(false) }
    var attempt by remember { mutableStateOf(0) }
    LaunchedEffect(attempt) {
        failed = false; status = "جارٍ تجهيز بصير على هذا الهاتف…"
        val result = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
            runCatching { com.basir.android.net.BasirApi.registerDevice() }
        }
        result.onSuccess { Settings(context).clientToken = it; onDone() }.onFailure { e ->
            failed = true
            status = when ((e as? com.basir.android.net.ServerException)?.code) {
                503 -> "لم يُفعَّل التسجيل التلقائي على الخادم بعد. يمكنك إدخال مفتاح الوصول يدويًا."
                429 -> "طلبات كثيرة من هذه الشبكة. حاول بعد قليل."
                null -> "تعذّر الاتصال بالإنترنت. تحقق من الاتصال ثم أعد المحاولة."
                else -> "تعذّر التجهيز (${(e as com.basir.android.net.ServerException).code}). أعد المحاولة."
            }
        }
    }
    androidx.compose.foundation.layout.Box(Modifier.fillMaxSize().background(p.background)
        .padding(androidx.compose.foundation.layout.WindowInsets.systemBars.asPaddingValues())) {
        Page {
            androidx.compose.foundation.layout.Spacer(Modifier.padding(top = 40.dp))
            ScreenTitle("مرحبًا بك في بصير", null, Icons.Filled.RemoveRedEye)
            Announced(status, if (failed) p.warning else null)
            if (!failed) androidx.compose.material3.LinearProgressIndicator(Modifier.fillMaxWidth(), color = p.cyan, trackColor = p.subtleFill)
            if (failed) {
                PrimaryButton("أعد المحاولة", Icons.Filled.Refresh) { attempt++ }
                SecondaryButton("إدخال مفتاح الوصول يدويًا", Icons.Filled.Key) { onManual() }
            }
        }
    }
}
