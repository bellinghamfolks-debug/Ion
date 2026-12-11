package com.basir.android.ui

import android.content.Intent
import android.net.Uri
import android.view.ViewGroup
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Link
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Send
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.VideoLibrary
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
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
import androidx.compose.ui.viewinterop.AndroidView
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import androidx.media3.ui.PlayerView
import androidx.navigation.NavHostController
import com.basir.android.data.JobStore
import com.basir.android.data.Operation
import com.basir.android.data.TaskOptions
import com.basir.android.data.VideoDescription
import com.basir.android.data.VideoScope
import com.basir.android.data.clockTime
import com.basir.android.media.Speech
import com.basir.android.net.Assist
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.io.File

private val youtubePattern = Regex("""^(https?://)?(www\.|m\.)?(youtube\.com/(watch\?v=|shorts/|live/)|youtu\.be/)[\w-]{6,}""")

@Composable
fun VideoNewScreen(nav: NavHostController, incoming: Uri? = null) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var scope2 by remember { mutableStateOf(VideoScope.DESCRIBE) }
    var link by remember { mutableStateOf("") }
    var status by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }

    fun startUri(uri: Uri) {
        busy = true; status = "جارٍ تجهيز الفيديو…"
        scope.launch {
            val name = Actions.displayName(context.contentResolver, uri)
            val result = Actions.start(context, uri, TaskOptions(operation = Operation.DESCRIBE_VIDEO, rawMode = scope2.wire,
                outputName = name.substringBeforeLast('.').take(110)))
            busy = false
            result.onSuccess { nav.navigate("job/$it") }.onFailure { status = friendly(it) }
        }
    }
    LaunchedEffect(incoming) { incoming?.let { startUri(it) } }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.GetContent()) { uri: Uri? -> uri?.let { startUri(it) } }

    Page {
        ScreenTitle("وصف فيديو")
        BodyText("يشاهد بصير الفيديو ويصف ما يحدث فيه مشهدًا مشهدًا كأنك تراه: الأشخاص والمكان والحركة والنص الظاهر، " +
            "ويترجم الكلام إن شئت. حتى ساعة واحدة. ثم يمكنك مشاهدته مع وصف صوتي يُقال في وقته، أو سؤال بصير عن أي لحظة.", muted = true)
        SectionTitle("ماذا تريد؟")
        VideoScope.entries.forEach { s ->
            Text((if (scope2 == s) "◉ " else "○ ") + s.arabic, fontSize = 17.sp, modifier = Modifier.fillMaxWidth()
                .clickable { scope2 = s }.semantics { role = Role.RadioButton; stateDescription = if (scope2 == s) "محدد" else "غير محدد" })
        }
        PrimaryButton(if (busy) "جارٍ…" else "اختر فيديو من الهاتف", Icons.Filled.VideoLibrary) { if (!busy) picker.launch("video/*") }
        SectionTitle("أو رابط يوتيوب")
        OutlinedTextField(link, { link = it.trim() }, label = { Text("الصق رابط الفيديو") }, singleLine = true, modifier = Modifier.fillMaxWidth())
        SecondaryButton("صِف فيديو يوتيوب", Icons.Filled.Link) {
            if (!youtubePattern.containsMatchIn(link)) { status = "هذا ليس رابط يوتيوب صحيحًا."; return@SecondaryButton }
            busy = true
            scope.launch {
                val file = File(context.cacheDir, "video.json").apply {
                    writeText(kotlinx.serialization.json.buildJsonObject { put("youtube_url", kotlinx.serialization.json.JsonPrimitive(link)) }.toString())
                }
                val result = Actions.startFile(context, file, "فيديو يوتيوب.json", TaskOptions(operation = Operation.DESCRIBE_VIDEO,
                    rawMode = scope2.wire, youtubeUrl = link))
                busy = false
                result.onSuccess { nav.navigate("job/$it") }.onFailure { status = friendly(it) }
            }
        }
        if (status.isNotBlank()) Announced(status)
    }
}

@Composable
fun VideoScreen(nav: NavHostController, id: String) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val jobs by JobStore.jobs.collectAsState()
    val job = jobs.firstOrNull { it.id == id }
    val video = remember(job?.dataPath) { job?.dataPath?.let { runCatching { VideoDescription.parse(File(it).readText()) }.getOrNull() } }
    var question by remember { mutableStateOf("") }
    var answer by remember { mutableStateOf("") }
    var status by remember { mutableStateOf("") }
    Page {
        ScreenTitle(video?.title?.ifBlank { null } ?: job?.sourceName?.substringBeforeLast('.') ?: "الفيديو")
        if (job == null || video == null) { BodyText("الوصف غير متاح."); return@Page }
        val media = File(job.sourcePath).takeIf { it.exists() && it.extension != "json" }
        if (media != null) PrimaryButton("شاهد مع الوصف الصوتي", Icons.Filled.PlayArrow) { nav.navigate("video/watch/$id") }
        job.options.youtubeUrl?.let { url ->
            SecondaryButton("افتح الفيديو في يوتيوب", Icons.Filled.PlayArrow) {
                runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)) }
            }
        }
        SecondaryButton("مشاركة الوصف نصًا", Icons.Filled.Share) {
            val f = File(File(context.cacheDir, "shared").apply { mkdirs() }, "وصف ${job.sourceName.substringBeforeLast('.')}.txt")
            f.writeText(video.asText()); Actions.shareFile(context, f, "text/plain")
        }
        if (video.isPartial) BodyText("وُصف ${video.segmentsDescribed} من ${video.segmentsTotal} أجزاء من الفيديو.", muted = true)
        SectionTitle("اسأل عن الفيديو")
        OutlinedTextField(question, { question = it }, label = { Text("مثل: ماذا كان يلبس المتحدث؟") }, modifier = Modifier.fillMaxWidth())
        PrimaryButton("اسأل", Icons.Filled.Send) {
            if (question.isBlank()) return@PrimaryButton
            status = "جارٍ البحث في الفيديو… قد يشاهد بصير جزءًا منه مرة أخرى."
            scope.launch {
                runCatching { Assist(api(context)).askVideo(question, video.raw, job.serverJobId, job.options.youtubeUrl) }
                    .onSuccess { (a, times) ->
                        answer = a + if (times.isNotEmpty()) "\nعند: " + times.joinToString("، ") { clockTime(it) } else ""
                        status = ""; Speech.say(context, a)
                    }.onFailure { status = friendly(it) }
            }
        }
        if (status.isNotBlank()) Announced(status)
        if (answer.isNotBlank()) BasirCard { Announced(answer) }
        if (video.oneLine.isNotBlank()) { SectionTitle("باختصار"); BodyText(video.oneLine) }
        if (video.summary.isNotBlank()) BodyText(video.summary)
        if (video.people.isNotEmpty()) BodyText("الأشخاص: " + video.people.joinToString("، "))
        if (video.setting.isNotBlank()) BodyText("المكان: " + video.setting)
        if (video.chapters.isNotEmpty()) {
            video.chapters.forEach { chapter ->
                SectionTitle("${clockTime(chapter.start)} ${chapter.title}")
                if (chapter.description.isNotBlank()) BodyText(chapter.description, muted = true)
                video.scenesIn(chapter).forEach { Text("${clockTime(it.start)}: ${it.description}", fontSize = 17.sp) }
            }
        } else if (video.scenes.isNotEmpty()) {
            SectionTitle("المشاهد")
            video.scenes.forEach { Text("${clockTime(it.start)}: ${it.description}", fontSize = 17.sp) }
        }
        if (video.screenText.isNotEmpty()) { SectionTitle("النص على الشاشة"); video.screenText.forEach { Text("${clockTime(it.time)}: ${it.text}", fontSize = 16.sp) } }
        if (video.dialogue.isNotEmpty()) {
            SectionTitle("ترجمة الكلام")
            video.dialogue.forEach { Text("${clockTime(it.start)} ${if (it.speaker.isNotBlank()) it.speaker + ": " else ""}${it.translation}", fontSize = 16.sp) }
        }
    }
}

/**
 * The video plays; at each scene Basir says its description. The video is
 * turned down while Basir speaks, or pauses for each description if chosen.
 */
@Composable
fun WatchScreen(id: String) {
    val context = LocalContext.current
    val job = remember { JobStore.get(id) }
    val video = remember { job?.dataPath?.let { runCatching { VideoDescription.parse(File(it).readText()) }.getOrNull() } }
    var pauseForDescription by remember { mutableStateOf(false) }
    var withDialogue by remember { mutableStateOf(video?.dialogue?.isNotEmpty() == true) }
    var current by remember { mutableStateOf("") }
    if (job == null || video == null) { Page { BodyText("الفيديو غير متاح.") }; return }
    val player = remember {
        ExoPlayer.Builder(context).build().apply {
            setMediaItem(MediaItem.fromUri(Uri.fromFile(File(job.sourcePath))))
            prepare()
        }
    }
    DisposableEffect(Unit) { onDispose { Speech.stop(); player.release() } }
    LaunchedEffect(withDialogue, pauseForDescription) {
        val cues = video.cues(withDialogue)
        var next = cues.indexOfFirst { it.first * 1000L >= player.currentPosition }.let { if (it < 0) cues.size else it }
        var lastPosition = player.currentPosition
        while (true) {
            delay(250)
            val position = player.currentPosition
            if (position < lastPosition - 1500 || position > lastPosition + 3000) {
                // The person moved in the video: continue from there.
                next = cues.indexOfFirst { it.first * 1000L >= position }.let { if (it < 0) cues.size else it }
            }
            lastPosition = position
            if (next < cues.size && player.isPlaying && position >= cues[next].first * 1000L) {
                val text = cues[next].second
                next++
                current = text
                if (pauseForDescription) player.pause() else player.volume = 0.25f
                Speech.say(context, text) {
                    android.os.Handler(android.os.Looper.getMainLooper()).post {
                        player.volume = 1f
                        if (pauseForDescription && player.playbackState != Player.STATE_ENDED) player.play()
                    }
                }
            }
        }
    }
    Page {
        ScreenTitle("مشاهدة مع الوصف")
        AndroidView(factory = { ctx ->
            PlayerView(ctx).apply {
                this.player = player
                layoutParams = ViewGroup.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT)
                contentDescription = "الفيديو. انقر مرتين للتشغيل أو الإيقاف."
            }
        }, modifier = Modifier.fillMaxWidth().aspectRatio(16f / 9f))
        PrimaryButton("تشغيل أو إيقاف", Icons.Filled.PlayArrow) { if (player.isPlaying) player.pause() else player.play() }
        SecondaryButton("رجوع 10 ثوانٍ") { player.seekTo((player.currentPosition - 10_000).coerceAtLeast(0)) }
        SecondaryButton("تقديم 10 ثوانٍ") { player.seekTo(player.currentPosition + 10_000) }
        SettingSwitch("إيقاف الفيديو أثناء كل وصف", pauseForDescription, "عند إيقافه يُخفض صوت الفيديو أثناء الوصف.") { pauseForDescription = it }
        if (video.dialogue.isNotEmpty()) SettingSwitch("قول ترجمة الكلام", withDialogue) { withDialogue = it }
        if (current.isNotBlank()) { SectionTitle("آخر وصف"); BodyText(current) }
    }
}
