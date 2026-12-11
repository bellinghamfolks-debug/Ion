package com.basir.android.currency

/** Saudi riyal banknotes the currency reader names (same as the iPhone app). */
enum class RiyalNote(val value: Int, val spoken: String) {
    ONE(1, "ريال واحد"), FIVE(5, "خمسة ريالات"), TEN(10, "عشرة ريالات"), TWENTY(20, "عشرون ريالًا"),
    FIFTY(50, "خمسون ريالًا"), HUNDRED(100, "مئة ريال"), TWO_HUNDRED(200, "مئتا ريال"), FIVE_HUNDRED(500, "خمسمئة ريال");

    /** One tap for 1 riyal up to eight for 500, so the value can be felt. */
    val taps get() = ordinal + 1

    companion object {
        fun of(label: String) = label.trim().toIntOrNull()?.let { v -> entries.firstOrNull { it.value == v } }
    }
}

/** "8 ريالات", "70 ريالًا", "100 ريال". */
object RiyalAmount {
    fun arabic(amount: Int): String {
        val lastTwo = amount % 100
        val noun = when (lastTwo) { in 3..10 -> "ريالات"; in 11..99 -> "ريالًا"; else -> "ريال" }
        return "$amount $noun"
    }
}

/**
 * The values printed on a note, from recognised text. Serial numbers are long
 * runs of digits, so only a short number that is exactly a denomination
 * counts, in Western or Arabic-Indic digits, or in words.
 */
object PrintedValue {
    private val words = listOf(
        "خمسمائة" to RiyalNote.FIVE_HUNDRED, "خمسمئة" to RiyalNote.FIVE_HUNDRED, "خمس مائة" to RiyalNote.FIVE_HUNDRED,
        "مائتا" to RiyalNote.TWO_HUNDRED, "مئتا" to RiyalNote.TWO_HUNDRED, "مائتان" to RiyalNote.TWO_HUNDRED, "مئتان" to RiyalNote.TWO_HUNDRED,
        "مائة" to RiyalNote.HUNDRED, "مئة" to RiyalNote.HUNDRED,
        "خمسون" to RiyalNote.FIFTY, "عشرون" to RiyalNote.TWENTY, "عشرة" to RiyalNote.TEN, "خمسة" to RiyalNote.FIVE, "ريال واحد" to RiyalNote.ONE,
        "five hundred" to RiyalNote.FIVE_HUNDRED, "two hundred" to RiyalNote.TWO_HUNDRED, "one hundred" to RiyalNote.HUNDRED,
        "fifty" to RiyalNote.FIFTY, "twenty" to RiyalNote.TWENTY, "ten" to RiyalNote.TEN, "five" to RiyalNote.FIVE, "one riyal" to RiyalNote.ONE,
    )

    fun latinDigits(text: String) = text.map { c ->
        when (c) { in '٠'..'٩' -> '0' + (c - '٠'); in '۰'..'۹' -> '0' + (c - '۰'); else -> c }
    }.joinToString("")

    fun notes(lines: List<String>): Set<RiyalNote> {
        val found = mutableSetOf<RiyalNote>()
        for (line in lines) {
            latinDigits(line).split(Regex("[^0-9]+")).filter { it.isNotEmpty() && it.length <= 3 }.forEach { token ->
                val v = token.toInt()
                if (v != 1) RiyalNote.entries.firstOrNull { it.value == v }?.let { found += it }
            }
            // Longest phrases first, so "خمسمائة" is not also read as "مائة".
            var remaining = line.lowercase()
            for ((phrase, note) in words) if (remaining.contains(phrase)) {
                found += note; remaining = remaining.replace(phrase, " ")
            }
        }
        return found
    }
}

/** One camera frame's evidence. */
data class Observation(
    val note: RiyalNote?, val confidence: Double, val scores: Map<RiyalNote, Double>,
    val printed: Set<RiyalNote>, val time: Double,
)

/**
 * Decides when to speak (a port of the iPhone's CurrencyVoter). A wrong value
 * is worse than none for someone who cannot check it, so a note is named only
 * when the number printed on it, read the same over the last three frames,
 * and the classifier, giving that same note a clear share in every one of
 * those frames, agree.
 */
class Voter {
    sealed class Verdict { data class Note(val note: RiyalNote) : Verdict(); data object Uncertain : Verdict(); data object Nothing : Verdict() }

    var requiredFrames = 3
    var minimumSupport = 0.4
    var noneVeto = 0.6
    var repeatAfter = 4.0
    var reshowGap = 1.0
    private val history = ArrayDeque<Observation>()
    private var lastSpoken: Pair<RiyalNote, Double>? = null
    private var lastNoteSeen = 0.0

    fun add(o: Observation): Verdict? {
        history.addLast(o)
        while (history.size > 8) history.removeFirst()
        if (o.note != null && o.confidence >= 0.5) lastNoteSeen = o.time
        val verdict = decide()
        if (verdict !is Verdict.Note) {
            lastSpoken?.let { (_, time) -> if (o.time - lastNoteSeen > reshowGap && time < lastNoteSeen + 0.001) lastSpoken = null }
            return if (verdict == Verdict.Uncertain) Verdict.Uncertain else null
        }
        lastSpoken?.let { (note, time) -> if (note == verdict.note && o.time - time < repeatAfter) return null }
        lastSpoken = verdict.note to o.time
        return verdict
    }

    fun decide(): Verdict {
        if (history.size < requiredFrames) return Verdict.Nothing
        val recent = history.toList().takeLast(requiredFrames)
        val printed = recent.flatMap { it.printed }.toSet()
        if (printed.size != 1) {
            return if (recent.any { it.note != null } || printed.isNotEmpty()) Verdict.Uncertain else Verdict.Nothing
        }
        val note = printed.first()
        if (recent.any { it.note == null && it.confidence >= noneVeto }) return Verdict.Uncertain
        return if (recent.all { score(note, it) >= minimumSupport }) Verdict.Note(note) else Verdict.Uncertain
    }

    private fun score(note: RiyalNote, o: Observation) = o.scores[note] ?: if (o.note == note) o.confidence else 0.0
}
