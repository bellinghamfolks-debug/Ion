package com.basir.android.currency

import android.content.Context
import android.graphics.Bitmap
import org.tensorflow.lite.Interpreter
import java.io.FileInputStream
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.channels.FileChannel

/** The on-device classifier: the centre square of a frame in, a probability per note (and "none") out. */
class RiyalModel private constructor(private val interpreter: Interpreter, private val labels: List<String>) {
    private val size = 224
    private val input = ByteBuffer.allocateDirect(4 * size * size * 3).order(ByteOrder.nativeOrder())
    private val output = Array(1) { FloatArray(labels.size) }
    private val pixels = IntArray(size * size)

    fun classify(square: Bitmap): Pair<Pair<RiyalNote?, Double>, Map<RiyalNote, Double>> {
        val scaled = Bitmap.createScaledBitmap(square, size, size, true)
        scaled.getPixels(pixels, 0, size, 0, 0, size, size)
        input.rewind()
        for (p in pixels) {
            input.putFloat((p shr 16 and 255).toFloat()); input.putFloat((p shr 8 and 255).toFloat()); input.putFloat((p and 255).toFloat())
        }
        interpreter.run(input, output)
        val probabilities = output[0]
        val best = probabilities.indices.maxBy { probabilities[it] }
        val scores = labels.indices.mapNotNull { i -> RiyalNote.of(labels[i])?.let { it to probabilities[i].toDouble() } }.toMap()
        return (RiyalNote.of(labels[best]) to probabilities[best].toDouble()) to scores
    }

    fun close() = interpreter.close()

    companion object {
        fun load(context: Context): RiyalModel? = runCatching {
            val labels = context.assets.open("currency/labels.txt").bufferedReader().readLines().map { it.trim() }.filter { it.isNotEmpty() }
            val fd = context.assets.openFd("currency/riyal.tflite")
            val buffer = FileInputStream(fd.fileDescriptor).channel.map(FileChannel.MapMode.READ_ONLY, fd.startOffset, fd.declaredLength)
            RiyalModel(Interpreter(buffer, Interpreter.Options().setNumThreads(2)), labels)
        }.getOrNull()
    }
}
