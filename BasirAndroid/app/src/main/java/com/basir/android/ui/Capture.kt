package com.basir.android.ui

import android.graphics.Bitmap
import android.graphics.pdf.PdfDocument
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Row
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CameraAlt
import androidx.compose.material.icons.filled.Description
import androidx.compose.material.icons.filled.Image
import androidx.compose.material.icons.filled.PictureAsPdf
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.navigation.NavHostController
import com.basir.android.data.Settings
import com.basir.android.data.TaskOptions
import com.basir.android.media.Speech
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Pages from the camera or the gallery, checked one by one (dark, bright or
 * shaken photos are announced at once), then one PDF: converted to Word, or
 * kept and shared. [guided] is the document-capture tool.
 */
@Composable
fun CaptureScreen(nav: NavHostController, guided: Boolean) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val pages = remember { mutableStateListOf<File>() }
    var status by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    val dir = remember { File(context.cacheDir, "camera").apply { mkdirs() } }

    fun add(load: () -> Bitmap) {
        scope.launch {
            val result = withContext(Dispatchers.Default) {
                runCatching {
                    val bitmap = load()
                    val warning = Images.quality(bitmap)
                    val file = File(dir, "page-${System.nanoTime()}.jpg")
                    file.writeBytes(Images.jpeg(bitmap, 88))
                    file to warning
                }
            }
            result.onSuccess { (file, warning) ->
                pages += file
                status = if (warning != null) "أُضيفت الصفحة ${pages.size}، لكن: $warning يمكنك حذفها وإعادة التصوير."
                else "أُضيفت الصفحة ${pages.size}. الصورة واضحة."
                Speech.say(context, status)
            }.onFailure { status = friendly(it) }
        }
    }
    val camera = rememberCamera { file -> add { Images.load(context, file, 2400).also { file.delete() } } }
    val gallery = rememberLauncherForActivityResult(ActivityResultContracts.GetMultipleContents()) { uris: List<Uri> ->
        uris.forEach { uri -> add { Images.load(context, uri, 2400) } }
    }

    suspend fun buildPdf(): File = withContext(Dispatchers.IO) {
        val out = File(File(context.filesDir, "made").apply { mkdirs() },
            "مستند مصوّر ${SimpleDateFormat("yyyy-MM-dd HH.mm", Locale.US).format(Date())}.pdf")
        val document = PdfDocument()
        try {
            pages.forEachIndexed { index, file ->
                val bitmap = Images.load(context, file, 2400)
                // A4 at 72 dpi, the photo fitted inside.
                val pageWidth = 595; val pageHeight = 842
                val page = document.startPage(PdfDocument.PageInfo.Builder(pageWidth, pageHeight, index + 1).create())
                val scale = minOf(pageWidth.toFloat() / bitmap.width, pageHeight.toFloat() / bitmap.height)
                val w = bitmap.width * scale; val h = bitmap.height * scale
                val rect = android.graphics.RectF((pageWidth - w) / 2, (pageHeight - h) / 2, (pageWidth + w) / 2, (pageHeight + h) / 2)
                page.canvas.drawColor(android.graphics.Color.WHITE)
                page.canvas.drawBitmap(bitmap, null, rect, android.graphics.Paint(android.graphics.Paint.FILTER_BITMAP_FLAG))
                document.finishPage(page)
                bitmap.recycle()
            }
            out.outputStream().use { document.writeTo(it) }
        } finally { document.close() }
        out
    }

    Page {
        ScreenTitle(if (guided) "تصوير مستند" else "صور إلى PDF")
        if (guided) {
            BodyText("ضع الورقة على سطح داكن ومستوٍ، وأمسك الهاتف فوقها مباشرة على ارتفاع نحو 30 سنتيمترًا، بحيث تملأ الورقة الشاشة. " +
                "بعد كل صورة يخبرك بصير إن كانت مظلمة أو مهتزة.", muted = true)
        }
        PrimaryButton("صوّر صفحة ${pages.size + 1}", Icons.Filled.CameraAlt) { camera.take() }
        SecondaryButton("أضف صورًا من الهاتف", Icons.Filled.Image) { gallery.launch("image/*") }
        if (status.isNotBlank()) Announced(status)
        if (pages.isNotEmpty()) {
            SectionTitle("الصفحات: ${pages.size}")
            pages.forEachIndexed { index, file ->
                Row(Modifier.semantics(mergeDescendants = true) {
                    customActions = listOfNotNull(
                        CustomAccessibilityAction("حذف الصفحة") { pages.removeAt(index); true },
                        if (index > 0) CustomAccessibilityAction("نقلها إلى الأعلى") { pages.add(index - 1, pages.removeAt(index)); true } else null,
                        if (index < pages.lastIndex) CustomAccessibilityAction("نقلها إلى الأسفل") { pages.add(index + 1, pages.removeAt(index)); true } else null,
                    )
                }, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text("الصفحة ${index + 1}", fontSize = 17.sp, modifier = Modifier.weight(1f))
                    TextButton(onClick = { pages.removeAt(index); file.delete(); status = "حُذفت الصفحة ${index + 1}." }) { Text("حذف") }
                }
            }
            PrimaryButton(if (busy) "جارٍ التجهيز…" else "تحويل إلى Word", Icons.Filled.Description) {
                if (busy) return@PrimaryButton
                busy = true
                scope.launch {
                    val result = runCatching {
                        val pdf = buildPdf()
                        val settings = Settings(context)
                        Actions.startFile(context, pdf, pdf.name, TaskOptions(outputMode = settings.outputMode,
                            skipBlankPages = settings.skipBlankPages)).getOrThrow()
                    }
                    busy = false
                    result.onSuccess { id -> pages.forEach { it.delete() }; pages.clear(); nav.navigate("job/$id") }
                        .onFailure { status = friendly(it) }
                }
            }
            SecondaryButton("حفظ ملف PDF ومشاركته", Icons.Filled.PictureAsPdf) {
                if (busy) return@SecondaryButton
                busy = true
                scope.launch {
                    val result = runCatching { buildPdf() }
                    busy = false
                    result.onSuccess { status = "جُهّز الملف ${it.name}."; Actions.shareFile(context, it, "application/pdf") }
                        .onFailure { status = friendly(it) }
                }
            }
        }
    }
}
