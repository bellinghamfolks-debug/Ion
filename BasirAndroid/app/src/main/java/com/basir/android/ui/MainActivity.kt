package com.basir.android.ui

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.AddCircle
import androidx.compose.material.icons.filled.Folder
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

class MainActivity : ComponentActivity() {
    private val incoming = mutableStateOf<List<Uri>>(emptyList())
    private val openJob = mutableStateOf<String?>(null)

    private val notificationPermission =
        registerForActivityResult(ActivityResultContracts.RequestPermission()) { }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= 33) notificationPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
        handle(intent)
        Actions.resumeQueued(this)
        setContent { BasirTheme { BasirRoot(incoming, openJob) } }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handle(intent)
    }

    private fun handle(intent: Intent?) {
        intent ?: return
        intent.getStringExtra(EXTRA_JOB)?.let { openJob.value = it }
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

    companion object { const val EXTRA_JOB = "basir_job" }
}

private data class Tab(val route: String, val label: String, val icon: androidx.compose.ui.graphics.vector.ImageVector)

private val tabs = listOf(
    Tab("new", "جديد", Icons.Filled.AddCircle),
    Tab("files", "ملفاتي", Icons.Filled.Folder),
    Tab("tasks", "المهام", Icons.AutoMirrored.Filled.List),
    Tab("settings", "الإعدادات", Icons.Filled.Settings),
)

@Composable
fun BasirRoot(incoming: androidx.compose.runtime.MutableState<List<Uri>>, openJob: androidx.compose.runtime.MutableState<String?>) {
    val context = androidx.compose.ui.platform.LocalContext.current
    var configured by remember { mutableStateOf(Settings(context).isConfigured) }
    if (!configured) {
        KeySetupScreen { configured = true }
        return
    }
    val nav = rememberNavController()
    LaunchedEffect(openJob.value) { openJob.value?.let { nav.navigate("job/$it"); openJob.value = null } }
    Scaffold(
        containerColor = MaterialTheme.colorScheme.background,
        bottomBar = { BottomBar(nav) },
    ) { padding ->
        NavHost(nav, startDestination = "new", modifier = Modifier.padding(padding)) {
            composable("new") { NewTaskScreen(nav, incoming) }
            composable("files") { FilesScreen(nav) }
            composable("tasks") { TasksScreen(nav) }
            composable("settings") { SettingsScreen() }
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
