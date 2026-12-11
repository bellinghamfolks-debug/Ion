package com.basir.android.data

import android.content.Context
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import java.io.File

/** Every task, kept in one small JSON file and observed by the screens. */
object JobStore {
    private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    private lateinit var file: File
    private val state = MutableStateFlow<List<BasirJob>>(emptyList())
    val jobs: StateFlow<List<BasirJob>> = state.asStateFlow()
    /** Told after every change (the home-screen widget listens). */
    @Volatile var onChange: (() -> Unit)? = null

    fun init(context: Context) {
        file = File(context.filesDir, "jobs.json")
        state.value = runCatching {
            json.decodeFromString(ListSerializer(BasirJob.serializer()), file.readText())
        }.getOrDefault(emptyList())
            // A task interrupted by the app being closed resumes from the queue.
            .map { if (it.status.isActive) it.copy(status = JobStatus.QUEUED) else it }
        save()
    }

    fun get(id: String): BasirJob? = state.value.firstOrNull { it.id == id }

    fun add(job: BasirJob) {
        state.update { listOf(job) + it }
        save()
    }

    fun update(id: String, change: (BasirJob) -> BasirJob) {
        state.update { list -> list.map { if (it.id == id) change(it).copy(updatedAt = System.currentTimeMillis()) else it } }
        save()
    }

    fun remove(id: String) {
        state.value.firstOrNull { it.id == id }?.let { job ->
            File(job.sourcePath).takeIf { it.parentFile?.name == "sources" }?.delete()
        }
        state.update { list -> list.filterNot { it.id == id } }
        save()
    }

    @Synchronized
    private fun save() {
        val temp = File(file.parentFile, "jobs.json.tmp")
        temp.writeText(json.encodeToString(ListSerializer(BasirJob.serializer()), state.value))
        temp.renameTo(file)
        runCatching { onChange?.invoke() }
    }
}
