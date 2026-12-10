package com.basir.android.util

import android.content.Context
import java.io.File
import java.time.Instant

/** Line-safe logs: one lock for every write, tolerant reads, bounded size. */
object DiagnosticLog {
    private lateinit var dir: File
    private val lock = Any()
    private const val MAX_BYTES = 6L * 1024 * 1024

    fun init(context: Context) {
        dir = File(context.filesDir, "diagnostics").apply { mkdirs() }
    }

    fun global(event: String) = append(File(dir, "basir-live.log"), event)
    fun job(jobId: String, event: String) {
        append(File(dir, "job-$jobId.log"), event)
        append(File(dir, "basir-live.log"), "job=$jobId $event")
    }

    fun jobFile(jobId: String) = File(dir, "job-$jobId.log")
    fun globalFile() = File(dir, "basir-live.log")

    private fun append(file: File, event: String) {
        val line = "${Instant.now()} ${event.take(6000).replace("\n", " ")}\n"
        synchronized(lock) {
            runCatching {
                file.appendText(line)
                if (file.length() > MAX_BYTES) {
                    val text = file.readText()
                    val tail = text.substring(text.length - (MAX_BYTES / 2).toInt())
                    file.writeText("… [older lines omitted]\n" + tail.substringAfter('\n'))
                }
            }
        }
    }

    fun read(file: File): String = synchronized(lock) {
        runCatching { String(file.readBytes(), Charsets.UTF_8) }.getOrDefault("")
    }
}
