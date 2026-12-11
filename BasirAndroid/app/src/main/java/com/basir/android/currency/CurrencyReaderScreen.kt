package com.basir.android.currency

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Matrix
import android.os.SystemClock
import android.view.accessibility.AccessibilityManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.camera.core.Camera
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.camera.view.PreviewView
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.invisibleToUser
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import com.basir.android.media.Speech
import com.basir.android.ui.PrimaryButton
import com.basir.android.ui.SecondaryButton
import com.basir.android.ui.vibrate
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean

/**
 * Currency reader: point the camera at a Saudi riyal note and hear its value.
 * Everything runs on the phone, offline. The model names the note five times
 * a second, the printed number is read as text, and the voter speaks only
 * when both agree over consecutive frames.
 */
@Composable
fun CurrencyReaderScreen(onClose: () -> Unit) {
    val context = LocalContext.current
    val view = LocalView.current
    val lifecycle = LocalLifecycleOwner.current
    var allowed by remember { mutableStateOf(ContextCompat.checkSelfPermission(context, Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED) }
    var headline by remember { mutableStateOf("قارئ العملات") }
    var guidance by remember { mutableStateOf("أمسك الورقة النقدية أمام الكاميرا، على بُعد شبر تقريبًا.") }
    var summing by remember { mutableStateOf(false) }
    var total by remember { mutableStateOf(0) }
    var torchOn by remember { mutableStateOf(false) }
    val state = remember { ReaderState() }
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        allowed = granted
        if (!granted) guidance = "للسماح لبصير باستخدام الكاميرا، افتح إعدادات الهاتف ثم التطبيقات ثم بصير، وفعّل إذن الكاميرا."
    }

    fun announce(text: String, interrupt: Boolean = false) {
        if (text.isEmpty()) return
        val am = context.getSystemService(Context.ACCESSIBILITY_SERVICE) as AccessibilityManager
        if (am.isTouchExplorationEnabled) view.announceForAccessibility(text)
        else { if (interrupt) Speech.stop(); Speech.say(context, text, flush = interrupt) }
    }

    LaunchedEffect(Unit) {
        announce(guidance)
        if (!allowed) permission.launch(Manifest.permission.CAMERA)
    }

    // Decisions, on the main thread.
    state.onVerdict = { verdict ->
        when (verdict) {
            is Voter.Verdict.Note -> {
                var spoken = verdict.note.spoken
                if (summing) { total += verdict.note.value; spoken += ". المجموع: ${RiyalAmount.arabic(total)}" }
                headline = verdict.note.spoken
                guidance = "ضع ورقة أخرى أمام الكاميرا، أو اقلب الورقة إلى الوجه الآخر."
                announce(spoken, interrupt = true)
                vibrate(context, verdict.note.taps)
            }
            Voter.Verdict.Uncertain -> if (SystemClock.elapsedRealtime() - state.lastGuidance > 4000) {
                state.lastGuidance = SystemClock.elapsedRealtime()
                guidance = "قرّب الورقة قليلًا وثبّتها أمام الكاميرا."
                announce(guidance)
            }
            else -> {}
        }
    }
    state.onDark = {
        if (!torchOn && state.camera?.cameraInfo?.hasFlashUnit() == true) {
            state.camera?.cameraControl?.enableTorch(true); torchOn = true
            announce("شُغّلت الإضاءة تلقائيًا لأن المكان مظلم.")
        }
    }
    state.onMissingModel = {
        guidance = "نموذج التعرف على العملة غير موجود في هذا الإصدار."
        announce(guidance)
    }

    DisposableEffect(allowed) {
        if (allowed) state.start(context, lifecycle)
        onDispose { state.stop(); Speech.stop() }
    }

    Box(Modifier.fillMaxSize().background(Color.Black)) {
        if (allowed) {
            AndroidView(factory = { ctx -> PreviewView(ctx).also { state.preview = it; it.importantForAccessibility = android.view.View.IMPORTANT_FOR_ACCESSIBILITY_NO } },
                modifier = Modifier.fillMaxSize().semantics { invisibleToUser() })
        }
        Column(Modifier.align(Alignment.BottomCenter).padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            Column(Modifier.fillMaxWidth().background(Color.Black.copy(alpha = 0.72f), RoundedCornerShape(24.dp)).padding(20.dp)
                .semantics(mergeDescendants = true) { liveRegion = LiveRegionMode.Polite },
                horizontalAlignment = Alignment.CenterHorizontally) {
                Text(headline, fontSize = 40.sp, fontWeight = FontWeight.Bold, color = Color.White, textAlign = TextAlign.Center)
                Text(guidance, fontSize = 20.sp, fontWeight = FontWeight.SemiBold, color = Color.White, textAlign = TextAlign.Center)
                if (summing) Text("المجموع: ${RiyalAmount.arabic(total)}", fontSize = 24.sp, fontWeight = FontWeight.Bold, color = Color.White)
            }
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                SecondaryButton(if (summing) "إيقاف الجمع" else "بدء الجمع", modifier = Modifier.weight(1f)) {
                    summing = !summing
                    if (summing) total = 0
                    state.voter.reshowGap = if (summing) 2.0 else 1.0
                    announce(if (summing) "بدأ الجمع. ضع الأوراق أمام الكاميرا، واحدة تلو الأخرى." else "توقّف الجمع. المجموع: ${RiyalAmount.arabic(total)}.")
                }
                if (summing) SecondaryButton("تصفير المجموع", modifier = Modifier.weight(1f)) { total = 0; announce("المجموع الآن صفر.") }
                SecondaryButton(if (torchOn) "إطفاء الإضاءة" else "تشغيل الإضاءة", modifier = Modifier.weight(1f)) {
                    torchOn = !torchOn; state.camera?.cameraControl?.enableTorch(torchOn)
                }
            }
            PrimaryButton("إغلاق") { state.stop(); onClose() }
        }
    }
}

/** Camera, model and text reading, off the main thread. */
private class ReaderState {
    var preview: PreviewView? = null
    var camera: Camera? = null
    val voter = Voter()
    var lastGuidance = 0L
    var onVerdict: (Voter.Verdict) -> Unit = {}
    var onDark: () -> Unit = {}
    var onMissingModel: () -> Unit = {}
    private var provider: ProcessCameraProvider? = null
    private val executor = Executors.newSingleThreadExecutor()
    private var model: RiyalModel? = null
    private val recognizer = TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS)
    private val readingText = AtomicBoolean(false)
    @Volatile private var printed: Pair<Set<RiyalNote>, Long> = emptySet<RiyalNote>() to 0L
    private var lastFrame = 0L
    private var lastText = 0L
    private var textPass = 0
    private var darkSince = 0L

    fun start(context: Context, lifecycle: androidx.lifecycle.LifecycleOwner) {
        val main = ContextCompat.getMainExecutor(context)
        executor.execute {
            model = RiyalModel.load(context)
            if (model == null) main.execute { onMissingModel() }
        }
        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            val provider = future.get().also { this.provider = it }
            val selector = ResolutionSelector.Builder().setResolutionStrategy(
                ResolutionStrategy(android.util.Size(1280, 720), ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER)).build()
            val previewUse = Preview.Builder().setResolutionSelector(selector).build().also { use ->
                preview?.let { use.surfaceProvider = it.surfaceProvider }
            }
            val analysis = ImageAnalysis.Builder().setResolutionSelector(selector)
                .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                .setOutputImageFormat(ImageAnalysis.OUTPUT_IMAGE_FORMAT_RGBA_8888).build()
            analysis.setAnalyzer(executor) { proxy ->
                try {
                    val now = SystemClock.elapsedRealtime()
                    if (now - lastFrame >= 200) {
                        lastFrame = now
                        val upright = proxy.toBitmap().rotated(proxy.imageInfo.rotationDegrees)
                        frame(upright, now, main)
                    }
                } catch (_: Exception) {
                } finally { proxy.close() }
            }
            runCatching {
                provider.unbindAll()
                camera = provider.bindToLifecycle(lifecycle, CameraSelector.DEFAULT_BACK_CAMERA, previewUse, analysis)
            }
        }, main)
    }

    private fun frame(upright: Bitmap, now: Long, main: java.util.concurrent.Executor) {
        val brightness = brightness(upright)
        // The centre square, as the model was trained (and as the iPhone sends it).
        val side = minOf(upright.width, upright.height)
        val square = Bitmap.createBitmap(upright, (upright.width - side) / 2, (upright.height - side) / 2, side, side)
        var note: RiyalNote? = null; var confidence = 0.0; var scores = emptyMap<RiyalNote, Double>()
        model?.let { m -> val (best, all) = m.classify(square); note = best.first; confidence = best.second; scores = all }
        // The printed number: read less often, kept for a second and a half; alternate passes read it upside down.
        if (now - lastText >= 400 && readingText.compareAndSet(false, true)) {
            lastText = now
            textPass++
            val image = if (textPass % 2 == 0) upright.rotated(180) else upright
            val w = image.width; val h = image.height
            recognizer.process(InputImage.fromBitmap(image, 0))
                .addOnSuccessListener { text ->
                    // Text cut by the frame's edge may be part of a bigger number ("50" of "500").
                    val lines = text.textBlocks.flatMap { it.lines }.filter { line ->
                        val b = line.boundingBox ?: return@filter false
                        b.left > w * 0.015 && b.top > h * 0.015 && b.right < w * 0.985 && b.bottom < h * 0.985
                    }.map { it.text }
                    printed = PrintedValue.notes(lines) to SystemClock.elapsedRealtime()
                }
                .addOnCompleteListener { readingText.set(false) }
        }
        val printedNow = if (now - printed.second < 1500) printed.first else emptySet()
        val observation = Observation(note, confidence, scores, printedNow, now / 1000.0)
        main.execute {
            if (brightness < 0.18) {
                if (darkSince == 0L) darkSince = now
                if (now - darkSince > 1500) onDark()
            } else darkSince = 0L
            voter.add(observation)?.let(onVerdict)
        }
    }

    fun stop() {
        runCatching { camera?.cameraControl?.enableTorch(false) }
        runCatching { provider?.unbindAll() }
        executor.execute { model?.close(); model = null }
    }

    private fun Bitmap.rotated(degrees: Int): Bitmap =
        if (degrees == 0) this else Bitmap.createBitmap(this, 0, 0, width, height, Matrix().apply { postRotate(degrees.toFloat()) }, true)

    private fun brightness(b: Bitmap): Double {
        var sum = 0L; var n = 0
        var y = 0
        while (y < b.height) { var x = 0
            while (x < b.width) { val p = b.getPixel(x, y); sum += (299 * (p shr 16 and 255) + 587 * (p shr 8 and 255) + 114 * (p and 255)) / 1000; n++; x += 24 }
            y += 24 }
        return if (n == 0) 1.0 else sum.toDouble() / n / 255
    }
}
