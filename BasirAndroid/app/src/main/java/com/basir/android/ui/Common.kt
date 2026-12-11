package com.basir.android.ui

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Matrix
import android.net.Uri
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import androidx.exifinterface.media.ExifInterface
import com.basir.android.data.Settings
import com.basir.android.net.BasirApi
import com.basir.android.net.ServerException
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.IOException
import java.util.UUID

@Composable
fun Page(content: @Composable () -> Unit) {
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)) { content() }
}

/** A result or status that TalkBack reads by itself as soon as it changes. */
@Composable
fun Announced(text: String, color: androidx.compose.ui.graphics.Color? = null, size: Int = 18) {
    Text(text, fontSize = size.sp, color = color ?: androidx.compose.material3.MaterialTheme.colorScheme.onSurface,
        modifier = Modifier.semantics { liveRegion = LiveRegionMode.Polite })
}

fun api(context: Context): BasirApi = BasirApi(Settings(context).clientToken ?: error("أدخل مفتاح الوصول من الإعدادات."))

/** Every failure in words a person can act on. */
fun friendly(e: Throwable): String = when (e) {
    is ServerException -> when {
        e.code == 401 || e.code == 403 -> "رُفض مفتاح الوصول. تحقق منه في الإعدادات."
        e.code == 413 -> "المحتوى أطول من المسموح لهذه الأداة."
        e.code == 415 -> "نوع الصورة غير مدعوم."
        e.code == 422 -> "لم يجد بصير ما يكفي من النص أو المعلومات لإتمام الطلب."
        e.code == 429 -> "طلبات كثيرة خلال وقت قصير. انتظر دقائق ثم حاول."
        e.isServerUnavailable -> "خدمة بصير مشغولة أو متوقفة مؤقتًا. حاول بعد قليل."
        else -> "حدث خطأ من الخادم (${e.code})."
    }
    is IOException -> "تعذّر الاتصال بالإنترنت. تحقق من الاتصال وحاول مرة أخرى."
    else -> e.message ?: "حدث خطأ غير متوقع."
}

fun vibrate(context: Context, pulses: Int) {
    val vibrator = if (Build.VERSION.SDK_INT >= 31)
        (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
    else @Suppress("DEPRECATION") (context.getSystemService(Context.VIBRATOR_SERVICE) as Vibrator)
    if (pulses <= 0) return
    val pattern = LongArray(pulses * 2) { i -> if (i % 2 == 0) (if (i == 0) 0L else 160L) else 140L }
    runCatching { vibrator.vibrate(VibrationEffect.createWaveform(pattern, -1)) }
}

/** Opens the phone's camera app (fully usable with TalkBack) and gives back the photo file. */
class Camera(private val context: Context, private val launch: (Uri) -> Unit) {
    var pending: File? = null
    fun take() {
        val dir = File(context.cacheDir, "camera").apply { mkdirs() }
        val file = File(dir, "photo-${UUID.randomUUID()}.jpg")
        pending = file
        launch(FileProvider.getUriForFile(context, "${context.packageName}.files", file))
    }
}

@Composable
fun rememberCamera(onPhoto: (File) -> Unit): Camera {
    val context = LocalContext.current
    val holder = remember { arrayOfNulls<Camera>(1) }
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok ->
        val file = holder[0]?.pending
        if (ok && file != null && file.length() > 0) onPhoto(file)
    }
    return remember { Camera(context) { launcher.launch(it) }.also { holder[0] = it } }
}

object Images {
    /** Decodes a photo upright and no larger than [maxSide]. */
    fun load(context: Context, uri: Uri, maxSide: Int = 2000): Bitmap {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        context.contentResolver.openInputStream(uri)!!.use { BitmapFactory.decodeStream(it, null, bounds) }
        var sample = 1
        while (maxOf(bounds.outWidth, bounds.outHeight) / sample > maxSide * 2) sample *= 2
        val bitmap = context.contentResolver.openInputStream(uri)!!.use {
            BitmapFactory.decodeStream(it, null, BitmapFactory.Options().apply { inSampleSize = sample })
        } ?: error("تعذّر فتح الصورة.")
        val rotation = runCatching {
            context.contentResolver.openInputStream(uri)!!.use { ExifInterface(it).rotationDegrees }
        }.getOrDefault(0)
        val scale = minOf(1f, maxSide.toFloat() / maxOf(bitmap.width, bitmap.height))
        if (rotation == 0 && scale >= 1f) return bitmap
        val matrix = Matrix().apply { postScale(scale, scale); postRotate(rotation.toFloat()) }
        return Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
    }

    fun load(context: Context, file: File, maxSide: Int = 2000) = load(context, Uri.fromFile(file), maxSide)

    fun jpeg(bitmap: Bitmap, quality: Int = 85): ByteArray =
        ByteArrayOutputStream().use { bitmap.compress(Bitmap.CompressFormat.JPEG, quality, it); it.toByteArray() }

    /**
     * Is the photo good enough to read? Too dark, too bright, or shaken,
     * judged on a small grey copy (brightness and the spread of edges).
     */
    fun quality(bitmap: Bitmap): String? {
        val small = Bitmap.createScaledBitmap(bitmap, 320, (320f * bitmap.height / bitmap.width).toInt().coerceAtLeast(1), true)
        val w = small.width; val h = small.height
        val pixels = IntArray(w * h).also { small.getPixels(it, 0, w, 0, 0, w, h) }
        val grey = DoubleArray(w * h) { i -> val p = pixels[i]; 0.299 * (p shr 16 and 255) + 0.587 * (p shr 8 and 255) + 0.114 * (p and 255) }
        val mean = grey.average()
        var sum = 0.0; var sumSq = 0.0; var n = 0
        for (y in 1 until h - 1) for (x in 1 until w - 1) {
            val i = y * w + x
            val lap = grey[i - 1] + grey[i + 1] + grey[i - w] + grey[i + w] - 4 * grey[i]
            sum += lap; sumSq += lap * lap; n++
        }
        val variance = if (n > 0) sumSq / n - (sum / n) * (sum / n) else 0.0
        return when {
            mean < 45 -> "الصورة مظلمة. أشعل الضوء أو اقترب من النافذة ثم أعد التصوير."
            mean > 235 -> "الصورة شديدة الإضاءة. ابتعد قليلًا عن الضوء المباشر."
            variance < 40 -> "الصورة غير واضحة أو مهتزة. ثبّت الهاتف وأبعده نحو 30 سنتيمترًا ثم أعد التصوير."
            else -> null
        }
    }
}
