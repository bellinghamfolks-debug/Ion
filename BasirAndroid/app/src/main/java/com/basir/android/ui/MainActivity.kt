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
import androidx.compose.material.icons.automirrored.filled.List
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

private val tabs = listOf(
    Tab("new", "جديد", Icons.Filled.AddCircle),
    Tab("tools", "الأدوات", Icons.Filled.Apps),
    Tab("files", "ملفاتي", Icons.Filled.Folder),
    Tab("tasks", "المهام", Icons.AutoMirrored.Filled.List),
    Tab("settings", "الإعدادات", Icons.Filled.Settings),
)

@Composable
fun BasirRoot(incoming: androidx.compose.runtime.MutableState<List<Uri>>, openJob: androidx.compose.runtime.MutableState<String?>,
              openRoute: androidx.compose.runtime.MutableState<String?>) {
    val context = androidx.compose.ui.platform.LocalContext.current
    var configured by remember { mutableStateOf(Settings(context).isConfigured) }
    if (!configured) {
        KeySetupScreen { configured = true }
        return
    }
    var tour by remember { mutableStateOf(!Settings(context).tourSeen) }
    if (tour) { TourScreen { Settings(context).tourSeen = true; tour = false }; return }
    val nav = rememberNavController()
    LaunchedEffect(openJob.value) { openJob.value?.let { nav.navigate("job/$it"); openJob.value = null } }
    LaunchedEffect(openRoute.value) { openRoute.value?.let { nav.navigate(it); openRoute.value = null } }
    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        bottomBar = { BottomBar(nav) },
    ) { padding ->
        NavHost(nav, startDestination = "new", modifier = Modifier.padding(padding)) {
            composable("new") { NewTaskScreen(nav, incoming) }
            composable("files") { FilesScreen(nav) }
            composable("tasks") { TasksScreen(nav) }
            composable("settings") { SettingsScreen(onContact = { nav.navigate("contact") }, onTour = { tour = true }) }
            composable("tools") { ToolsScreen(nav) }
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
        }
    }
}

fun NavHostController.openReader(path: String, page: Int? = null) =
    navigate("reader?path=${Uri.encode(path)}&page=${page ?: ""}")

@Composable
private fun BottomBar(nav: NavHostController) {
    val current by nav.currentBackStackEntryAsState()
    NavigationBar(containerColor = MaterialTheme.colorScheme.surface) {
        tabs.forEach { tab ->
            NavigationBarItem(
                selected = current?.destination?.route == tab.route,
                onClick = {
                    nav.navigate(tab.route) {
                        popUpTo("new") { saveState = true }
                        launchSingleTop = true
                        restoreState = true
                    }
                },
                icon = { Icon(tab.icon, contentDescription = null) },
                label = { Text(tab.label) },
            )
        }
    }
}

@Composable
private fun LockScreen(onUnlock: () -> Unit) {
    Page {
        ScreenTitle("بصير مقفل")
        BodyText("افتحه ببصمة الإصبع أو الوجه أو رمز الهاتف.")
        PrimaryButton("فتح") { onUnlock() }
    }
}

@Composable
fun TourScreen(onDone: () -> Unit) {
    Page {
        ScreenTitle("أهلًا بك في بصير")
        listOf(
            "جديد" to "اختر ملف PDF أو صورة أو عرضًا تقديميًا أو تسجيلًا صوتيًا، فيحوّله بصير إلى ملف Word منظم بعناوين وجداول ووصف للصور، أو يترجمه. والفيديو يُوصف مشهدًا مشهدًا.",
            "العمل في الخلفية" to "يمكنك إغلاق التطبيق. يظهر إشعار بالتقدم والوقت المتوقع، ويكمل بصير من حيث توقف إذا انقطع الاتصال.",
            "القارئ" to "اقرأ النتيجة داخل بصير: تنقّل بين العناوين، وانتقل إلى أي صفحة، واستمع بصوت. اسحب للأعلى أو للأسفل على أي فقرة لأوامر إضافية: ترجمة الفقرة، أو شرح الجدول.",
            "الأدوات" to "صِف ما أمامك بالكاميرا، وابحث عن شيء، واقرأ العملة، وصوّر مستندًا ورقيًا، ولخّص، وقارن نسختين، واحجب معلوماتك الخاصة.",
            "اسأل عن المستند" to "اسأل أي سؤال عن ملفك، أو اسأل: ماذا يطلب مني؟ فيجيبك بصير من نص الملف نفسه مع الاقتباس.",
        ).forEach { (title, text) -> SectionTitle(title); BodyText(text) }
        PrimaryButton("ابدأ") { onDone() }
    }
}