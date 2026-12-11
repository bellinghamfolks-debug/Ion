package com.basir.android.ui

import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Rect
import android.graphics.pdf.PdfDocument
import android.graphics.pdf.PdfRenderer
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.PictureAsPdf
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.sp
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.latin.TextRecognizerOptions
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext
import java.io.File
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/**
 * Hides private details in a PDF on the phone: nothing is sent. Each page is
 * drawn as a picture, text is found on it, and every line holding a phone
 * number, an email, an IBAN, a long account number or a phrase you list is
 * covered in black. The result is pictures only, so nothing hidden remains
 * underneath.
 */
object Redactor {
    private val pattern = Regex("""(?i)([A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}|\bSA\s*(?:\d\s*){22}\b|(?:\+?\d[\s().-]*){9,})""")

    fun isSensitive(text: String, phrases: List<String>): Boolean {
        if (phrases.any { it.isNotBlank() && text.contains(it, ignoreCase = true) }) return true
        val western = text.map { c -> if (c in '٠'..'٩') '0' + (c - '٠') else if (c in '۰'..'۹') '0' + (c - '۰') else c }
            .joinToString("")
        return pattern.containsMatchIn(western)
    }

    private suspend fun recognize(bitmap: Bitmap) = suspendCancellableCoroutine { continuation ->
        TextRecognition.getClient(TextRecognizerOptions.DEFAULT_OPTIONS).process(InputImage.fromBitmap(bitmap, 0))
            .addOnSuccessListener { continuation.resume(it) }
            .addOnFailureListener { continuation.resumeWithException(it) }
    }

    suspend fun redact(context: android.content.Context, uri: Uri, phrases: List<String>, output: File,
                       progress: (Int, Int, Int) -> Unit): List<Pair<Int, String>> = withContext(Dispatchers.Default) {
        val found = mutableListOf<Pair<Int, String>>()
        var hidden = 0
        val document = PdfDocument()
        try {
            context.contentResolver.openFileDescriptor(uri, "r")!!.use { fd ->
                PdfRenderer(fd).use { renderer ->
                    for (index in 0 until renderer.pageCount) {
                        val bitmap = renderer.openPage(index).use { page ->
                            val scale = minOf(2f, 2000f / maxOf(page.width, page.height))
                            Bitmap.createBitmap((page.width * scale).toInt(), (page.height * scale).toInt(), Bitmap.Config.ARGB_8888).also {
                                it.eraseColor(android.graphics.Color.WHITE)
                                page.render(it, null, null, PdfRenderer.Page.RENDER_MODE_FOR_PRINT)
                            }
                        }
                        val canvas = Canvas(bitmap)
                        val black = Paint().apply { color = android.graphics.Color.BLACK }
                        val text = recognize(bitmap)
                        for (block in text.textBlocks) for (line in block.lines) {
                            if (isSensitive(line.text, phrases)) {
                                line.boundingBox?.let { box -> canvas.drawRect(Rect(box.left - 6, box.top - 6, box.right + 6, box.bottom + 6), black); hidden++; found += (index + 1) to line.text }
                            }
                        }
                        val info = PdfDocument.PageInfo.Builder(bitmap.width, bitmap.height, index + 1).create()
                        val page = document.startPage(info)
                        page.canvas.drawBitmap(bitmap, 0f, 0f, null)
                        document.finishPage(page)
                        bitmap.recycle()
                        withContext(Dispatchers.Main) { progress(index + 1, renderer.pageCount, hidden) }
                    }
                }
            }
            output.outputStream().use { document.writeTo(it) }
        } finally { document.close() }
        found
    }
}

@Composable
fun RedactScreen() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var phrases by remember { mutableStateOf("") }
    var status by remember { mutableStateOf("") }
    var busy by remember { mutableStateOf(false) }
    var findings by remember { mutableStateOf<List<Pair<Int, String>>>(emptyList()) }
    var output by remember { mutableStateOf<File?>(null) }
    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        uri ?: return@rememberLauncherForActivityResult
        val name = Actions.displayName(context.contentResolver, uri).substringBeforeLast('.')
        val out = File(File(context.filesDir, "made").apply { mkdirs() }, "$name (محجوب).pdf")
        busy = true; status = "جارٍ الفحص على هاتفك…"
        scope.launch {
            val list = phrases.split('\n', '،', ',').map { it.trim() }.filter { it.isNotEmpty() }
            val result = runCatching { Redactor.redact(context, uri, list, out) { done, total, _ -> status = "فُحصت $done من $total صفحات" } }
            busy = false
            result.onSuccess { list ->
                findings = list; output = out
                status = if (list.isEmpty()) "لم يُعثر على معلومات خاصة. راجع الملف قبل مشاركته." else "حُجب ${list.size} سطرًا. راجع القائمة ثم شارك الملف."
            }.onFailure { status = friendly(it) }
        }
    }
    Page {
        ScreenTitle("حجب المعلومات الخاصة")
        BodyText("يعمل على هاتفك فقط ولا يرسل الملف. يحجب أرقام الهواتف والبريد الإلكتروني وأرقام الحسابات البنكية (الآيبان) والأرقام الطويلة. " +
            "أضف كلمات أخرى تريد إخفاءها، مثل اسم أو رقم هوية. يتعرف الهاتف على الحروف اللاتينية والأرقام؛ الكلمات العربية قد لا تُكتشف.", muted = true)
        OutlinedTextField(phrases, { phrases = it }, label = { Text("كلمات إضافية للحجب، كل واحدة في سطر") }, minLines = 3,
            modifier = Modifier.fillMaxWidth())
        PrimaryButton(if (busy) "جارٍ العمل…" else "اختر ملف PDF", Icons.Filled.PictureAsPdf) { if (!busy) picker.launch(arrayOf("application/pdf")) }
        if (status.isNotBlank()) Announced(status)
        if (findings.isNotEmpty()) {
            SectionTitle("ما حُجب")
            findings.forEach { (page, text) -> Text("الصفحة $page: $text", fontSize = 16.sp) }
        }
        output?.let { file ->
            PrimaryButton("مشاركة الملف المحجوب", Icons.Filled.PictureAsPdf) { Actions.shareFile(context, file, "application/pdf") }
        }
    }
}
