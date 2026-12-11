package com.basir.android.media

import android.content.Context
import android.os.Bundle
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import com.basir.android.data.Settings
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File
import java.io.RandomAccessFile
import java.util.Locale
import java.util.UUID

/** One Arabic voice for the whole app: tools, the video describer and audio books. */
object Speech {
    private var engine: TextToSpeech? = null
    private var ready = CompletableDeferred<Boolean>()

    fun init(context: Context) {
        if (engine != null) return
        loadRules(Settings(context).pronunciation)
        ready = CompletableDeferred()
        engine = TextToSpeech(context.applicationContext) { status ->
            val ok = status == TextToSpeech.SUCCESS
            if (ok) {
                engine?.language = Locale("ar")
                engine?.setSpeechRate(Settings(context).readerSpeechRate)
            }
            ready.complete(ok)
        }
    }

    fun setRate(rate: Float) { engine?.setSpeechRate(rate) }

    /** The pronunciation dictionary: "name = how to say it", one per line. Only speech changes. */
    @Volatile private var rules: List<Pair<Regex, String>> = emptyList()
    fun loadRules(text: String) {
        rules = text.lines().mapNotNull { line ->
            val parts = line.split("=", limit = 2).map { it.trim() }
            if (parts.size == 2 && parts[0].isNotEmpty() && parts[1].isNotEmpty())
                Regex("(?<![\\p{L}\\p{N}])" + Regex.escape(parts[0]) + "(?![\\p{L}\\p{N}])") to parts[1] else null
        }
    }
    fun pronounce(text: String): String = rules.fold(text) { acc, (pattern, spoken) -> pattern.replace(acc, Regex.escapeReplacement(spoken)) }

    fun setLanguage(code: String) { engine?.language = Locale(code) }

    /** Says the text now, cutting off what was being said. */
    fun say(context: Context, text: String, flush: Boolean = true, onDone: (() -> Unit)? = null) {
        init(context)
        val tts = engine ?: return
        val id = UUID.randomUUID().toString()
        if (onDone != null) {
            tts.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                override fun onStart(utteranceId: String) {}
                override fun onDone(utteranceId: String) { if (utteranceId == id) onDone() }
                @Deprecated("Deprecated in Java") override fun onError(utteranceId: String) { if (utteranceId == id) onDone() }
            })
        }
        tts.speak(pronounce(text), if (flush) TextToSpeech.QUEUE_FLUSH else TextToSpeech.QUEUE_ADD, null, id)
    }

    fun stop() { engine?.stop() }
    val isSpeaking get() = engine?.isSpeaking == true

    /**
     * An audio book: each passage is spoken into a WAV piece on the phone,
     * then the pieces are joined into one file. Nothing leaves the device.
     */
    suspend fun audioBook(context: Context, passages: List<String>, output: File, progress: (Int, Int) -> Unit) =
        withContext(Dispatchers.IO) {
            init(context)
            check(ready.await()) { "لا يتوفر صوت عربي على هذا الهاتف." }
            val tts = engine!!
            val dir = File(context.cacheDir, "audiobook-${UUID.randomUUID()}").apply { mkdirs() }
            try {
                // Passages of up to ~3000 characters (the engine's limit is about 4000).
                val chunks = mutableListOf<String>()
                val current = StringBuilder()
                for (p in passages.map { it.trim() }.filter { it.isNotEmpty() }) {
                    if (current.length + p.length > 3000 && current.isNotEmpty()) { chunks += current.toString(); current.clear() }
                    if (p.length > 3000) p.chunked(3000).forEach { chunks += it } else current.append(p).append("\n")
                }
                if (current.isNotEmpty()) chunks += current.toString()
                val pieces = mutableListOf<File>()
                chunks.forEachIndexed { index, text ->
                    val piece = File(dir, "%05d.wav".format(index))
                    val done = CompletableDeferred<Boolean>()
                    val id = "book-$index"
                    tts.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                        override fun onStart(utteranceId: String) {}
                        override fun onDone(utteranceId: String) { if (utteranceId == id) done.complete(true) }
                        @Deprecated("Deprecated in Java") override fun onError(utteranceId: String) { if (utteranceId == id) done.complete(false) }
                    })
                    tts.synthesizeToFile(pronounce(text), Bundle(), piece, id)
                    if (done.await() && piece.length() > 44) pieces += piece
                    progress(index + 1, chunks.size)
                }
                check(pieces.isNotEmpty()) { "تعذّر إنشاء الملف الصوتي." }
                joinWav(pieces, output)
            } finally { dir.deleteRecursively() }
        }

    /** Joins WAV files of the same format: one header, all the sound data. */
    private fun joinWav(pieces: List<File>, output: File) {
        val header = ByteArray(44)
        RandomAccessFile(pieces.first(), "r").use { it.readFully(header) }
        var total = 0L
        output.outputStream().buffered().use { out ->
            out.write(header)
            for (piece in pieces) {
                RandomAccessFile(piece, "r").use { raf ->
                    val offset = dataOffset(raf)
                    raf.seek(offset)
                    val buffer = ByteArray(64 * 1024)
                    while (true) {
                        val n = raf.read(buffer); if (n < 0) break
                        out.write(buffer, 0, n); total += n
                    }
                }
            }
        }
        RandomAccessFile(output, "rw").use { raf ->
            raf.seek(4); raf.write(le32(36 + total))
            raf.seek(40); raf.write(le32(total))
        }
    }

    private fun dataOffset(raf: RandomAccessFile): Long {
        var pos = 12L
        val id = ByteArray(4); val size = ByteArray(4)
        while (pos + 8 <= raf.length()) {
            raf.seek(pos); raf.readFully(id); raf.readFully(size)
            val length = (size[0].toLong() and 0xff) or ((size[1].toLong() and 0xff) shl 8) or
                ((size[2].toLong() and 0xff) shl 16) or ((size[3].toLong() and 0xff) shl 24)
            if (String(id) == "data") return pos + 8
            pos += 8 + length
        }
        return 44
    }

    private fun le32(v: Long) = byteArrayOf((v and 0xff).toByte(), ((v shr 8) and 0xff).toByte(),
        ((v shr 16) and 0xff).toByte(), ((v shr 24) and 0xff).toByte())
}
